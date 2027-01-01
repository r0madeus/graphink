use anyhow::{bail, Context, Result};
use rand::RngCore;
use std::collections::HashMap;
use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock};

use crate::mcp::model::*;
use crate::vault::fs_atomic::{atomic_write, now_ms};
use crate::vault::paths::normalize_rel_path;
use crate::vault::store::{get_vault, sha256_hex};

static WRITE_LOCK: OnceLock<Mutex<()>> = OnceLock::new();

fn write_lock() -> &'static Mutex<()> {
    WRITE_LOCK.get_or_init(|| Mutex::new(()))
}

pub fn random_hex(bytes: usize) -> String {
    let mut buf = vec![0u8; bytes];
    rand::thread_rng().fill_bytes(&mut buf);
    hex::encode(buf)
}

pub fn new_id(prefix: &str) -> String {
    format!("{prefix}_{}", random_hex(6))
}

pub fn generate_token() -> String {
    format!("locus_{}", random_hex(32))
}

pub fn hash_token(token: &str) -> String {
    sha256_hex(token.as_bytes())
}

fn restrict_path(path: &Path, is_dir: bool) {
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let mode = if is_dir { 0o700 } else { 0o600 };
        let _ = fs::set_permissions(path, fs::Permissions::from_mode(mode));
    }
    #[cfg(not(unix))]
    {
        let _ = (path, is_dir);
    }
}

fn copy_dir_recursive(source: &Path, target: &Path) -> Result<()> {
    fs::create_dir_all(target)?;
    for entry in fs::read_dir(source)?.flatten() {
        let from = entry.path();
        let to = target.join(entry.file_name());
        if entry.file_type()?.is_dir() {
            copy_dir_recursive(&from, &to)?;
        } else if entry.file_type()?.is_file() {
            fs::copy(&from, &to)?;
        }
    }
    Ok(())
}

/// MCP runtime state lives in the per-user app-data directory, never inside the
/// vault, so vault sync/backups never carry client permissions, audit logs or
/// proposal contents. Older builds stored it in `<vault>/.locus/ai/`; that
/// directory is migrated once and removed from the vault.
fn migrate_legacy_ai_dir(vault_id: &str, new_dir: &Path) {
    let Ok(vault) = get_vault(vault_id) else {
        return;
    };
    let old_dir = vault.root.join(".locus").join("ai");
    if !old_dir.is_dir() || new_dir.exists() {
        return;
    }
    if let Some(parent) = new_dir.parent() {
        let _ = fs::create_dir_all(parent);
    }
    if copy_dir_recursive(&old_dir, new_dir).is_ok() {
        let _ = fs::remove_dir_all(&old_dir);
    }
}

pub fn ai_dir(vault_id: &str) -> Result<PathBuf> {
    let base = crate::vault::core_state::app_data_dir_or_temp()
        .join("mcp")
        .join("vaults")
        .join(vault_id);
    migrate_legacy_ai_dir(vault_id, &base);
    if !base.exists() {
        fs::create_dir_all(&base)?;
    }
    restrict_path(&base, true);
    Ok(base)
}

fn config_path(vault_id: &str) -> Result<PathBuf> {
    Ok(ai_dir(vault_id)?.join("config.json"))
}

pub fn load_config(vault_id: &str) -> Result<McpConfig> {
    let path = config_path(vault_id)?;
    if !path.exists() {
        return Ok(McpConfig::default());
    }
    let raw = fs::read_to_string(&path)
        .with_context(|| format!("Failed to read MCP config: {}", path.display()))?;
    let config: McpConfig = serde_json::from_str(&raw)
        .with_context(|| format!("MCP config is not valid JSON: {}", path.display()))?;
    Ok(config)
}

pub fn save_config(vault_id: &str, config: &McpConfig) -> Result<()> {
    let _guard = write_lock().lock().unwrap();
    let path = config_path(vault_id)?;
    let serialized = serde_json::to_vec_pretty(config)?;
    atomic_write(&path, &serialized)?;
    restrict_path(&path, false);
    Ok(())
}

pub fn normalize_scope(vault_id: &str, folders: &[String]) -> Result<Vec<String>> {
    let _ = vault_id;
    let mut out: Vec<String> = Vec::new();
    for raw in folders {
        let trimmed = raw.trim();
        if trimmed.is_empty() || trimmed == "/" || trimmed == "." {
            continue;
        }
        let normalized = normalize_rel_path(trimmed, false)?;
        if !out.contains(&normalized) {
            out.push(normalized);
        }
    }
    out.sort();
    Ok(out)
}

pub fn path_in_scope(scope: &[String], rel: &str) -> bool {
    if scope.is_empty() {
        return true;
    }
    scope
        .iter()
        .any(|folder| rel == folder || rel.starts_with(&format!("{folder}/")))
}

pub fn add_client(
    vault_id: &str,
    name: &str,
    mode: McpMode,
    write_scope: &[String],
) -> Result<(McpClient, String)> {
    let name = name.trim();
    if name.is_empty() {
        bail!("Client name must not be empty");
    }
    let scope = normalize_scope(vault_id, write_scope)?;
    let token = generate_token();
    let client = McpClient {
        id: new_id("c"),
        name: name.to_string(),
        token_hash: hash_token(&token),
        mode,
        write_scope: scope,
        created_at_ms: now_ms(),
        last_used_at_ms: None,
        revoked: false,
    };
    let mut config = load_config(vault_id)?;
    config.clients.push(client.clone());
    save_config(vault_id, &config)?;
    Ok((client, token))
}

pub fn update_client(
    vault_id: &str,
    client_id: &str,
    mode: McpMode,
    write_scope: &[String],
) -> Result<McpClient> {
    let scope = normalize_scope(vault_id, write_scope)?;
    let mut config = load_config(vault_id)?;
    let client = config
        .clients
        .iter_mut()
        .find(|c| c.id == client_id)
        .with_context(|| format!("MCP client not found: {client_id}"))?;
    client.mode = mode;
    client.write_scope = scope;
    let out = client.clone();
    save_config(vault_id, &config)?;
    Ok(out)
}

pub fn set_client_revoked(vault_id: &str, client_id: &str, revoked: bool) -> Result<McpClient> {
    let mut config = load_config(vault_id)?;
    let client = config
        .clients
        .iter_mut()
        .find(|c| c.id == client_id)
        .with_context(|| format!("MCP client not found: {client_id}"))?;
    client.revoked = revoked;
    let out = client.clone();
    save_config(vault_id, &config)?;
    Ok(out)
}

pub fn remove_client(vault_id: &str, client_id: &str) -> Result<()> {
    let mut config = load_config(vault_id)?;
    let before = config.clients.len();
    config.clients.retain(|c| c.id != client_id);
    if config.clients.len() == before {
        bail!("MCP client not found: {client_id}");
    }
    save_config(vault_id, &config)
}

fn constant_time_eq(a: &[u8], b: &[u8]) -> bool {
    if a.len() != b.len() {
        return false;
    }
    let mut diff = 0u8;
    for (left, right) in a.iter().zip(b.iter()) {
        diff |= left ^ right;
    }
    diff == 0
}

pub fn find_client_by_token(vault_id: &str, token: &str) -> Result<Option<McpClient>> {
    let hash = hash_token(token);
    let config = load_config(vault_id)?;
    Ok(config.clients.into_iter().find(|client| {
        !client.revoked && constant_time_eq(client.token_hash.as_bytes(), hash.as_bytes())
    }))
}

pub fn mark_client_used(vault_id: &str, client_id: &str) {
    let Ok(mut config) = load_config(vault_id) else {
        return;
    };
    if let Some(client) = config.clients.iter_mut().find(|c| c.id == client_id) {
        client.last_used_at_ms = Some(now_ms());
        let _ = save_config(vault_id, &config);
    }
}

// ---------------------------------------------------------------------------
// Proposals
// ---------------------------------------------------------------------------

fn proposals_dir(vault_id: &str) -> Result<PathBuf> {
    Ok(ai_dir(vault_id)?.join("proposals"))
}

fn proposal_path(vault_id: &str, proposal_id: &str) -> Result<PathBuf> {
    validate_id(proposal_id)?;
    Ok(proposals_dir(vault_id)?.join(format!("{proposal_id}.json")))
}

fn validate_id(id: &str) -> Result<()> {
    if id.is_empty()
        || id.len() > 80
        || !id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-')
    {
        bail!("Invalid MCP record id: {id}");
    }
    Ok(())
}

pub fn save_proposal(vault_id: &str, proposal: &McpProposal) -> Result<()> {
    let _guard = write_lock().lock().unwrap();
    let path = proposal_path(vault_id, &proposal.id)?;
    let data = serde_json::to_vec_pretty(proposal)?;
    atomic_write(&path, &data)?;
    restrict_path(&path, false);
    Ok(())
}

pub fn load_proposal(vault_id: &str, proposal_id: &str) -> Result<McpProposal> {
    let path = proposal_path(vault_id, proposal_id)?;
    let raw =
        fs::read_to_string(&path).with_context(|| format!("Proposal not found: {proposal_id}"))?;
    Ok(serde_json::from_str(&raw)?)
}

pub fn list_proposals(vault_id: &str, status_filter: Option<&str>) -> Result<Vec<McpProposal>> {
    let dir = proposals_dir(vault_id)?;
    if !dir.exists() {
        return Ok(Vec::new());
    }
    let mut out = Vec::new();
    for entry in fs::read_dir(&dir)?.flatten() {
        let path = entry.path();
        if path.extension().and_then(|e| e.to_str()) != Some("json") {
            continue;
        }
        let Ok(raw) = fs::read_to_string(&path) else {
            continue;
        };
        let Ok(proposal) = serde_json::from_str::<McpProposal>(&raw) else {
            continue;
        };
        if let Some(filter) = status_filter {
            if !filter.trim().is_empty() && proposal.status.as_str() != filter.trim() {
                continue;
            }
        }
        out.push(proposal);
    }
    out.sort_by_key(|p| std::cmp::Reverse(p.created_at_ms));
    out.truncate(200);
    Ok(out)
}

pub fn count_pending_proposals(vault_id: &str) -> i32 {
    list_proposals(vault_id, Some("pending"))
        .map(|list| list.len() as i32)
        .unwrap_or(0)
}

// ---------------------------------------------------------------------------
// Audit + undo
// ---------------------------------------------------------------------------

fn audit_path(vault_id: &str) -> Result<PathBuf> {
    Ok(ai_dir(vault_id)?.join("audit.jsonl"))
}

pub fn append_audit(vault_id: &str, entry: &McpAuditEntry) -> Result<()> {
    let _guard = write_lock().lock().unwrap();
    let path = audit_path(vault_id)?;
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let mut file = OpenOptions::new().create(true).append(true).open(&path)?;
    restrict_path(&path, false);
    let line = serde_json::to_string(entry)?;
    writeln!(file, "{line}")?;
    file.flush()?;
    Ok(())
}

pub fn list_audit(vault_id: &str, limit: i32) -> Result<Vec<McpAuditEntry>> {
    let path = audit_path(vault_id)?;
    if !path.exists() {
        return Ok(Vec::new());
    }
    let raw = fs::read_to_string(&path)?;
    let mut out: Vec<McpAuditEntry> = raw
        .lines()
        .filter(|line| !line.trim().is_empty())
        .filter_map(|line| serde_json::from_str::<McpAuditEntry>(line).ok())
        .collect();
    out.reverse();
    let limit = if limit <= 0 { 100 } else { limit.min(1000) } as usize;
    out.truncate(limit);
    Ok(out)
}

fn undo_dir(vault_id: &str) -> Result<PathBuf> {
    Ok(ai_dir(vault_id)?.join("undo"))
}

fn undo_path(vault_id: &str, audit_id: &str) -> Result<PathBuf> {
    validate_id(audit_id)?;
    Ok(undo_dir(vault_id)?.join(format!("{audit_id}.json")))
}

pub fn save_undo(vault_id: &str, audit_id: &str, undo: &McpUndo) -> Result<()> {
    let _guard = write_lock().lock().unwrap();
    let path = undo_path(vault_id, audit_id)?;
    let data = serde_json::to_vec_pretty(undo)?;
    atomic_write(&path, &data)?;
    restrict_path(&path, false);
    Ok(())
}

pub fn load_undo(vault_id: &str, audit_id: &str) -> Result<Option<McpUndo>> {
    let path = undo_path(vault_id, audit_id)?;
    if !path.exists() {
        return Ok(None);
    }
    let raw = fs::read_to_string(&path)?;
    Ok(Some(serde_json::from_str(&raw)?))
}

pub fn delete_undo(vault_id: &str, audit_id: &str) -> Result<()> {
    let _guard = write_lock().lock().unwrap();
    let path = undo_path(vault_id, audit_id)?;
    if path.exists() {
        fs::remove_file(path)?;
    }
    Ok(())
}

pub fn has_undo(vault_id: &str, audit_id: &str) -> bool {
    undo_path(vault_id, audit_id)
        .map(|p| p.exists())
        .unwrap_or(false)
}

pub struct ClientsByName(pub HashMap<String, McpClient>);
