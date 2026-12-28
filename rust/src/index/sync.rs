use anyhow::{bail, Result};
use std::collections::{HashMap, HashSet};
use std::fs;
use std::sync::Arc;
use std::time::Instant;

use crate::api::note_api::{IndexSyncSummary, ParsedNote};
use crate::doc::parser;
use crate::index::store::IndexStore;
use crate::vault::filters::IgnoreFilters;
use crate::vault::fs_atomic::strip_bom;
use crate::vault::paths::is_markdown_path;
use crate::vault::scan::scan_tree;
use crate::vault::store::{ensure_contained_path, full_path, get_vault, sha256_hex, Vault};

fn ensure_index_locked(vault: &Arc<Vault>) -> Result<()> {
    let mut guard = vault.index.lock().unwrap();
    if guard.is_none() {
        *guard = Some(IndexStore::open(&vault.id)?);
    }
    Ok(())
}

/// Synchronizes the SQLite metadata/FTS index with the vault on disk.
/// Caller must hold `vault.io_lock`.
pub fn sync_vault_locked(vault: &Arc<Vault>) -> Result<IndexSyncSummary> {
    let started = Instant::now();
    ensure_index_locked(vault)?;
    let filters = IgnoreFilters::load(&vault.root);
    let scan = scan_tree(&vault.root, &filters)?;
    let current: HashMap<String, crate::api::vault_api::FileEntry> = scan
        .entries
        .into_iter()
        .filter(|e| e.kind == crate::api::vault_api::FileKind::File && is_markdown_path(&e.path))
        .map(|e| (e.path.clone(), e))
        .collect();

    let mut indexed = 0i32;
    let mut removed = 0i32;
    let mut index_guard = vault.index.lock().unwrap();
    let index = index_guard.as_mut().unwrap();
    let existing = index.find_existing_paths()?;

    let current_paths: HashSet<&String> = current.keys().collect();
    for old_path in existing.keys() {
        if !current_paths.contains(old_path) {
            index.remove_path(old_path)?;
            removed += 1;
        }
    }

    let mut ordered_paths: Vec<&String> = current.keys().collect();
    ordered_paths.sort();
    for path in ordered_paths {
        let entry = &current[path];
        let previous = existing.get(path);
        if let Some(prev) = previous {
            if prev.size == entry.size && prev.mtime_ms == entry.mtime_ms {
                continue;
            }
        }
        let full = full_path(vault, path);
        let Ok(raw) = fs::read(&full) else { continue };
        let hash = sha256_hex(&raw);
        if let Some(prev) = previous {
            if prev.content_hash == hash {
                index.update_file_stat(path, entry.size, entry.mtime_ms)?;
                continue;
            }
        }
        let stripped = strip_bom(&raw);
        let Ok(content) = String::from_utf8(stripped.to_vec()) else {
            continue;
        };
        let Ok(mut note) = parser::parse_content(path, &content) else {
            continue;
        };
        note.modified_at_ms = entry.mtime_ms;
        index.upsert_note(&note, &hash)?;
        index.update_file_stat(path, entry.size, entry.mtime_ms)?;
        indexed += 1;
    }
    let total = index.note_count()? as i32;
    Ok(IndexSyncSummary {
        indexed,
        removed,
        total,
        took_ms: started.elapsed().as_secs_f64() * 1000.0,
    })
}

pub fn sync_vault(vault_id: &str) -> Result<IndexSyncSummary> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    sync_vault_locked(&vault)
}

pub fn sync_vault_notes(vault_id: &str) -> Result<Vec<ParsedNote>> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    sync_vault_locked(&vault)?;
    let guard = vault.index.lock().unwrap();
    let Some(index) = guard.as_ref() else {
        bail!("Index is unavailable for vault {vault_id}");
    };
    index.load_all_notes()
}

pub fn list_notes(vault_id: &str) -> Result<Vec<ParsedNote>> {
    let vault = get_vault(vault_id)?;
    ensure_index_locked(&vault)?;
    let guard = vault.index.lock().unwrap();
    let index = guard.as_ref().unwrap();
    index.load_all_notes()
}

/// Re-reads one note from disk, updates its index rows and returns the parsed
/// note (or `None` when the note disappeared / is ignored / not Markdown).
pub fn refresh_note(vault_id: &str, path: &str) -> Result<Option<ParsedNote>> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    ensure_index_locked(&vault)?;
    let rel = crate::vault::paths::normalize_rel_path(path, false)?;
    if !is_markdown_path(&rel) {
        return Ok(None);
    }
    let filters = IgnoreFilters::load(&vault.root);
    if filters.matches_file(&rel) {
        let mut guard = vault.index.lock().unwrap();
        if let Some(index) = guard.as_mut() {
            index.remove_path(&rel)?;
        }
        return Ok(None);
    }
    let full = full_path(&vault, &rel);
    if ensure_contained_path(&vault, &full).is_err() {
        return Ok(None);
    }
    let Ok(meta) = fs::metadata(&full) else {
        let mut guard = vault.index.lock().unwrap();
        if let Some(index) = guard.as_mut() {
            index.remove_path(&rel)?;
        }
        return Ok(None);
    };
    if !meta.is_file() {
        return Ok(None);
    }
    let raw = fs::read(&full)?;
    let stripped = strip_bom(&raw);
    let Ok(content) = String::from_utf8(stripped.to_vec()) else {
        return Ok(None);
    };
    let mut note = parser::parse_content(&rel, &content)?;
    note.modified_at_ms = crate::vault::fs_atomic::system_time_to_ms(meta.modified());
    let hash = sha256_hex(&raw);
    let mut guard = vault.index.lock().unwrap();
    if let Some(index) = guard.as_mut() {
        index.upsert_note(&note, &hash)?;
        index.update_file_stat(&rel, meta.len() as i64, note.modified_at_ms)?;
    }
    Ok(Some(note))
}
