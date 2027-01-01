use anyhow::{bail, Context, Result};
use sha2::{Digest, Sha256};
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, OnceLock};

use crate::api::vault_api::{FileEntry, FileKind, VaultInfo};
use crate::index::IndexStore;
use crate::vault::filters::IgnoreFilters;
use crate::vault::paths::is_markdown_path;
use crate::vault::scan::scan_tree;

pub struct Vault {
    pub id: String,
    pub root: PathBuf,
    pub root_display: String,
    /// Last known markdown file entries, used for change detection and echo suppression.
    pub known: Mutex<HashMap<String, FileEntry>>,
    /// Normalized vault-relative path -> actual on-disk relative path (NFC vs NFD, casing).
    pub realpaths: Mutex<HashMap<String, String>>,
    /// Serializes mutating operations on this vault (one writer at a time).
    pub io_lock: Mutex<()>,
    /// Derived metadata/full-text index (SQLite cache outside the vault).
    pub index: Mutex<Option<IndexStore>>,
    pub closed: AtomicBool,
}

static REGISTRY: OnceLock<Mutex<HashMap<String, Arc<Vault>>>> = OnceLock::new();

pub fn registry() -> &'static Mutex<HashMap<String, Arc<Vault>>> {
    REGISTRY.get_or_init(|| Mutex::new(HashMap::new()))
}

pub fn sha256_hex(bytes: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(bytes);
    hex::encode(hasher.finalize())
}

pub fn vault_id_for(root: &Path) -> String {
    sha256_hex(root.to_string_lossy().as_bytes())[..16].to_string()
}

pub fn get_vault(vault_id: &str) -> Result<Arc<Vault>> {
    let guard = registry().lock().unwrap();
    match guard.get(vault_id) {
        Some(vault) => Ok(vault.clone()),
        None => bail!("Vault is not open: {vault_id}"),
    }
}

pub fn open_vault(root: &str) -> Result<VaultInfo> {
    let root_path = fs::canonicalize(root)
        .with_context(|| format!("Vault directory does not exist: {root}"))?;
    if !root_path.is_dir() {
        bail!("Vault path is not a directory: {root}");
    }
    let id = vault_id_for(&root_path);
    let filters = IgnoreFilters::load(&root_path);
    let scan = scan_tree(&root_path, &filters)?;
    let known: HashMap<String, FileEntry> = scan
        .entries
        .iter()
        .filter(|entry| entry.kind == FileKind::File && is_markdown_path(&entry.path))
        .map(|entry| (entry.path.clone(), entry.clone()))
        .collect();
    let vault = Arc::new(Vault {
        id: id.clone(),
        root: root_path.clone(),
        root_display: root_path.to_string_lossy().into_owned(),
        known: Mutex::new(known),
        realpaths: Mutex::new(scan.realpaths),
        io_lock: Mutex::new(()),
        index: Mutex::new(IndexStore::open(&id).ok()),
        closed: AtomicBool::new(false),
    });
    {
        let mut guard = registry().lock().unwrap();
        if let Some(previous) = guard.get(&id) {
            previous.closed.store(true, Ordering::SeqCst);
        }
        guard.insert(id.clone(), vault.clone());
    }
    Ok(VaultInfo {
        vault_id: id,
        root: vault.root_display.clone(),
        tree: scan.entries,
    })
}

pub fn close_vault(vault_id: &str) -> Result<()> {
    {
        let mut guard = registry().lock().unwrap();
        if let Some(vault) = guard.remove(vault_id) {
            vault.closed.store(true, Ordering::SeqCst);
        }
    }
    crate::mcp::runtime::remove_state(vault_id);
    Ok(())
}

/// Resolves a normalized vault-relative path to the real on-disk relative
/// path, resolving the parent directory through the real-path map when the
/// entry itself is new.
pub fn resolve_real_rel(vault: &Vault, rel: &str) -> String {
    let realpaths = vault.realpaths.lock().unwrap();
    if let Some(real) = realpaths.get(rel) {
        return real.clone();
    }
    match rel.rsplit_once('/') {
        Some((parent, name)) => match realpaths.get(parent) {
            Some(real_parent) => format!("{real_parent}/{name}"),
            None => rel.to_string(),
        },
        None => rel.to_string(),
    }
}

pub fn full_path(vault: &Vault, rel: &str) -> PathBuf {
    let real = resolve_real_rel(vault, rel);
    vault.root.join(real)
}

/// Verifies every existing component of [full] (including the final entry)
/// resolves inside the vault root. Rejects symlink escapes (e.g. a vault
/// symlink pointing at an arbitrary file outside the vault).
pub fn ensure_contained_path(vault: &Vault, full: &Path) -> Result<()> {
    ensure_path_components(vault, full, true)
}

/// Like [ensure_contained_path] but only validates ancestor directories; used
/// when moving/deleting a symlink itself (the link target may be outside).
pub fn ensure_parent_contained(vault: &Vault, full: &Path) -> Result<()> {
    ensure_path_components(vault, full, false)
}

fn ensure_path_components(vault: &Vault, full: &Path, check_final: bool) -> Result<()> {
    let root = fs::canonicalize(&vault.root).unwrap_or_else(|_| vault.root.clone());
    let rel = full
        .strip_prefix(&vault.root)
        .with_context(|| format!("Path escapes vault root: {}", full.display()))?;
    let components: Vec<_> = rel.components().collect();
    let mut current = vault.root.clone();
    for (index, component) in components.iter().enumerate() {
        current.push(component);
        let is_final = index + 1 == components.len();
        let meta = match fs::symlink_metadata(&current) {
            Ok(meta) => meta,
            Err(err) if err.kind() == std::io::ErrorKind::NotFound => break,
            Err(err) => {
                return Err(err)
                    .with_context(|| format!("Path check failed: {}", current.display()))
            }
        };
        if meta.file_type().is_symlink() {
            if !check_final && is_final {
                continue;
            }
            let target = fs::canonicalize(&current)
                .with_context(|| format!("Unresolvable symlink in vault: {}", current.display()))?;
            if !target.starts_with(&root) {
                bail!(
                    "Refusing path through symlink outside vault: {}",
                    rel.to_string_lossy()
                );
            }
        }
    }
    if check_final && full.exists() {
        let canon = fs::canonicalize(full)
            .with_context(|| format!("Failed to resolve path: {}", full.display()))?;
        if !canon.starts_with(&root) {
            bail!("Refusing path outside vault: {}", rel.to_string_lossy());
        }
    }
    Ok(())
}

pub fn refresh_realpaths_for_dir(vault: &Vault, rel_dir: &str) {
    let mut realpaths = vault.realpaths.lock().unwrap();
    let base = vault.root.join(rel_dir);
    let Ok(entries) = fs::read_dir(&base) else {
        return;
    };
    for entry in entries.flatten() {
        let Some(name) = entry.file_name().to_str().map(|s| s.to_string()) else {
            continue;
        };
        let as_nfc: String =
            unicode_normalization::UnicodeNormalization::nfc(name.as_str()).collect();
        let key = if rel_dir.is_empty() {
            as_nfc
        } else {
            format!("{rel_dir}/{as_nfc}")
        };
        let real = if rel_dir.is_empty() {
            name.clone()
        } else {
            format!("{rel_dir}/{name}")
        };
        realpaths.insert(key, real);
    }
}

pub fn set_realpath(vault: &Vault, rel: &str, real: &str) {
    vault
        .realpaths
        .lock()
        .unwrap()
        .insert(rel.to_string(), real.to_string());
}

pub fn remove_realpath_prefix(vault: &Vault, rel_prefix: &str) {
    let mut realpaths = vault.realpaths.lock().unwrap();
    realpaths.retain(|key, _| key != rel_prefix && !key.starts_with(&format!("{rel_prefix}/")));
}
