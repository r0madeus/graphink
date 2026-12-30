use anyhow::{bail, Context, Result};
use std::collections::HashMap;
use std::fs;
use std::path::Path;
use std::sync::Arc;

use crate::api::vault_api::*;
use crate::doc::parser;
use crate::index::sync::sync_vault_locked;
use crate::index::IndexStore;
use crate::vault::filters::IgnoreFilters;
use crate::vault::fs_atomic::{atomic_write, read_text_file, system_time_to_ms};
use crate::vault::links::rewrite_links_after_rename;
use crate::vault::paths::{is_markdown_path, normalize_rel_path, validate_new_path};
use crate::vault::recovery;
use crate::vault::scan::scan_tree;
use crate::vault::store::{
    ensure_contained_path, ensure_parent_contained, full_path, get_vault, set_realpath, sha256_hex,
    Vault,
};

fn entry_for_path(path: &str, full: &Path) -> Result<FileEntry> {
    let meta = fs::metadata(full)?;
    let kind = if meta.is_dir() {
        FileKind::Folder
    } else {
        FileKind::File
    };
    let is_folder = kind == FileKind::Folder;
    Ok(FileEntry {
        path: path.to_string(),
        kind,
        size: if is_folder { 0 } else { meta.len() as i64 },
        mtime_ms: system_time_to_ms(meta.modified()),
    })
}

fn update_index_for_content(vault: &Arc<Vault>, rel: &str, content: &str, entry: &FileEntry) {
    if !is_markdown_path(rel) {
        return;
    }
    let Ok(mut note) = parser::parse_content(rel, content) else {
        return;
    };
    note.modified_at_ms = entry.mtime_ms;
    let hash = sha256_hex(content.as_bytes());
    let mut guard = vault.index.lock().unwrap();
    if guard.is_none() {
        *guard = IndexStore::open(&vault.id).ok();
    }
    if let Some(index) = guard.as_mut() {
        let _ = index.upsert_note(&note, &hash);
        let _ = index.update_file_stat(rel, entry.size, entry.mtime_ms);
    }
}

fn record_known(vault: &Arc<Vault>, entry: &FileEntry) {
    if entry.kind == FileKind::File && is_markdown_path(&entry.path) {
        vault
            .known
            .lock()
            .unwrap()
            .insert(entry.path.clone(), entry.clone());
    }
}

fn remove_known_prefix(vault: &Arc<Vault>, rel_prefix: &str) {
    let mut known = vault.known.lock().unwrap();
    known.retain(|key, _| key != rel_prefix && !key.starts_with(&format!("{rel_prefix}/")));
}

fn remove_realpath_prefix(vault: &Arc<Vault>, rel_prefix: &str) {
    let mut realpaths = vault.realpaths.lock().unwrap();
    realpaths.retain(|key, _| key != rel_prefix && !key.starts_with(&format!("{rel_prefix}/")));
}

fn rename_prefix_map(map: &mut HashMap<String, String>, old_prefix: &str, new_prefix: &str) {
    let keys: Vec<String> = map
        .keys()
        .filter(|k| *k == old_prefix || k.starts_with(&format!("{old_prefix}/")))
        .cloned()
        .collect();
    for key in keys {
        let value = map.remove(&key).unwrap();
        let new_key = if key == old_prefix {
            new_prefix.to_string()
        } else {
            format!("{new_prefix}{}", &key[old_prefix.len()..])
        };
        let new_value = if value == old_prefix {
            new_prefix.to_string()
        } else if let Some(suffix) = value.strip_prefix(&format!("{old_prefix}/")) {
            format!("{new_prefix}/{suffix}")
        } else if let Some(suffix) = value.strip_prefix(old_prefix) {
            format!("{new_prefix}{suffix}")
        } else {
            value
        };
        map.insert(new_key, new_value);
    }
}

pub fn list_tree(vault_id: &str) -> Result<Vec<FileEntry>> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    let filters = IgnoreFilters::load(&vault.root);
    let scan = scan_tree(&vault.root, &filters)?;
    {
        let mut known = vault.known.lock().unwrap();
        known.clear();
        for entry in &scan.entries {
            if entry.kind == FileKind::File && is_markdown_path(&entry.path) {
                known.insert(entry.path.clone(), entry.clone());
            }
        }
    }
    *vault.realpaths.lock().unwrap() = scan.realpaths;
    Ok(scan.entries)
}

/// Lists all non-ignored Markdown files and returns their UTF-8 content in one
/// FFI call so initial vault scans never issue one bridge call per note.
pub fn read_markdown_files(vault_id: &str) -> Result<Vec<MarkdownFileData>> {
    let vault = get_vault(vault_id)?;
    let filters = IgnoreFilters::load(&vault.root);
    let scan = scan_tree(&vault.root, &filters)?;
    let mut out = Vec::new();
    for entry in scan.entries {
        if entry.kind != FileKind::File || !is_markdown_path(&entry.path) {
            continue;
        }
        let full = full_path(&vault, &entry.path);
        let Ok(raw) = fs::read(&full) else { continue };
        let stripped = crate::vault::fs_atomic::strip_bom(&raw);
        let Ok(content) = String::from_utf8(stripped.to_vec()) else {
            continue;
        };
        out.push(MarkdownFileData {
            path: entry.path,
            content,
            sha256: sha256_hex(&raw),
            size: raw.len() as i64,
            mtime_ms: entry.mtime_ms,
        });
    }
    Ok(out)
}

pub fn read_text(vault_id: &str, path: &str) -> Result<ReadTextResult> {
    let vault = get_vault(vault_id)?;
    let rel = normalize_rel_path(path, true)?;
    let full = full_path(&vault, &rel);
    ensure_contained_path(&vault, &full)?;
    let (content, raw, meta) =
        read_text_file(&full).with_context(|| format!("Failed to read vault note: {rel}"))?;
    Ok(ReadTextResult {
        content,
        sha256: sha256_hex(&raw),
        size: meta.len() as i64,
        mtime_ms: system_time_to_ms(meta.modified()),
    })
}

fn write_note_locked(
    vault: &Arc<Vault>,
    rel: &str,
    content: &str,
    expected_sha256: Option<&str>,
) -> Result<WriteResult> {
    let full = full_path(vault, rel);
    ensure_contained_path(vault, &full)?;
    let existing = fs::read(&full).ok();
    if let Some(expected) = expected_sha256.map(str::trim).filter(|s| !s.is_empty()) {
        let expected = expected.to_ascii_lowercase();
        match &existing {
            Some(bytes) if sha256_hex(bytes) == expected => {}
            Some(bytes) => {
                let entry = entry_for_path(rel, &full)?;
                return Ok(WriteResult {
                    status: WriteStatus::Conflict,
                    entry,
                    sha256: Some(sha256_hex(bytes)),
                });
            }
            None => {
                return Ok(WriteResult {
                    status: WriteStatus::Conflict,
                    entry: FileEntry {
                        path: rel.to_string(),
                        kind: FileKind::File,
                        size: 0,
                        mtime_ms: 0,
                    },
                    sha256: None,
                });
            }
        }
    }
    if let Some(bytes) = &existing {
        if bytes.as_slice() == content.as_bytes() {
            let entry = entry_for_path(rel, &full)?;
            record_known(vault, &entry);
            return Ok(WriteResult {
                status: WriteStatus::Unchanged,
                entry,
                sha256: Some(sha256_hex(bytes)),
            });
        }
        if is_markdown_path(rel) {
            let _ = recovery::save_snapshot(&vault.id, rel, bytes);
        }
    }
    atomic_write(&full, content.as_bytes())
        .with_context(|| format!("Failed to write note: {rel}"))?;
    if existing.is_none() {
        set_realpath(vault, rel, rel);
    }
    let entry = entry_for_path(rel, &full)?;
    record_known(vault, &entry);
    update_index_for_content(vault, rel, content, &entry);
    Ok(WriteResult {
        status: WriteStatus::Written,
        entry,
        sha256: Some(sha256_hex(content.as_bytes())),
    })
}

pub fn write_note(
    vault_id: &str,
    path: &str,
    content: &str,
    expected_sha256: Option<String>,
) -> Result<WriteResult> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    let rel = normalize_rel_path(path, false)?;
    write_note_locked(&vault, &rel, content, expected_sha256.as_deref())
}

pub fn create_note(vault_id: &str, path: &str, content: &str) -> Result<FileEntry> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    let rel = validate_new_path(path)?;
    let full = full_path(&vault, &rel);
    ensure_contained_path(&vault, &full)?;
    if full.exists() {
        bail!("AlreadyExists: {rel}");
    }
    atomic_write(&full, content.as_bytes())
        .with_context(|| format!("Failed to create note: {rel}"))?;
    set_realpath(&vault, &rel, &rel);
    let entry = entry_for_path(&rel, &full)?;
    record_known(&vault, &entry);
    update_index_for_content(&vault, &rel, content, &entry);
    Ok(entry)
}

pub fn create_folder(vault_id: &str, path: &str) -> Result<FileEntry> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    let rel = validate_new_path(path)?;
    let full = full_path(&vault, &rel);
    ensure_contained_path(&vault, &full)?;
    if full.exists() {
        bail!("AlreadyExists: {rel}");
    }
    fs::create_dir_all(&full).with_context(|| format!("Failed to create folder: {rel}"))?;
    set_realpath(&vault, &rel, &rel);
    entry_for_path(&rel, &full)
}

pub fn rename_entry(
    vault_id: &str,
    old_path: &str,
    new_path: &str,
    update_links: bool,
) -> Result<RenameResult> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    let old_rel = normalize_rel_path(old_path, false)?;
    let new_rel = validate_new_path(new_path)?;
    if old_rel == new_rel {
        let full = full_path(&vault, &old_rel);
        let entry = entry_for_path(&old_rel, &full)?;
        return Ok(RenameResult {
            entry,
            updated_links: 0,
        });
    }
    let old_full = full_path(&vault, &old_rel);
    ensure_parent_contained(&vault, &old_full)?;
    if !old_full.exists() {
        bail!("NotFound: {old_rel}");
    }
    let new_full = full_path(&vault, &new_rel);
    ensure_contained_path(&vault, &new_full)?;
    if new_full.exists() {
        bail!("AlreadyExists: {new_rel}");
    }
    let old_meta = fs::metadata(&old_full)?;
    let was_dir = old_meta.is_dir();
    if let Some(parent) = new_full.parent() {
        fs::create_dir_all(parent)?;
    }
    fs::rename(&old_full, &new_full)
        .with_context(|| format!("Failed to rename {old_rel} -> {new_rel}"))?;

    // Update realpaths and known maps.
    {
        let mut realpaths = vault.realpaths.lock().unwrap();
        rename_prefix_map(&mut realpaths, &old_rel, &new_rel);
        realpaths.insert(new_rel.clone(), new_rel.clone());
    }
    {
        let mut known = vault.known.lock().unwrap();
        let old_keys: Vec<String> = known
            .keys()
            .filter(|k| *k == &old_rel || k.starts_with(&format!("{old_rel}/")))
            .cloned()
            .collect();
        for key in old_keys {
            let entry = known.remove(&key).unwrap();
            let new_key = if key == old_rel {
                new_rel.clone()
            } else {
                format!("{new_rel}{}", &key[old_rel.len()..])
            };
            let new_full_entry = full_path(&vault, &new_key);
            if let Ok(mut updated) = entry_for_path(&new_key, &new_full_entry) {
                updated.kind = entry.kind;
                known.insert(new_key, updated);
            }
        }
        if !was_dir && is_markdown_path(&new_rel) && !known.contains_key(&new_rel) {
            if let Ok(entry) = entry_for_path(&new_rel, &new_full) {
                known.insert(new_rel.clone(), entry);
            }
        }
    }

    let mut updated_links = 0u32;
    if update_links {
        updated_links = rewrite_links_after_rename(&vault, &old_rel, &new_rel)?;
    }
    let _ = sync_vault_locked(&vault);
    let entry = entry_for_path(&new_rel, &new_full)?;
    Ok(RenameResult {
        entry,
        updated_links: updated_links as i32,
    })
}

fn unique_trash_path(vault: &Arc<Vault>, rel: &str, is_dir: bool) -> String {
    let base = format!(".trash/{rel}");
    if !vault.root.join(&base).exists() {
        return base;
    }
    let (dir_part, name_part) = match rel.rsplit_once('/') {
        Some((dir, name)) => (format!("{dir}/"), name.to_string()),
        None => (String::new(), rel.to_string()),
    };
    let (stem, ext) = if !is_dir {
        match name_part.rsplit_once('.') {
            Some((stem, ext)) if !stem.is_empty() => (stem.to_string(), format!(".{ext}")),
            _ => (name_part.clone(), String::new()),
        }
    } else {
        (name_part.clone(), String::new())
    };
    let mut counter = 2;
    loop {
        let candidate = format!(".trash/{dir_part}{stem} {counter}{ext}");
        if !vault.root.join(&candidate).exists() {
            return candidate;
        }
        counter += 1;
    }
}

pub fn move_to_trash(vault_id: &str, path: &str) -> Result<TrashResult> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    let rel = normalize_rel_path(path, false)?;
    let full = full_path(&vault, &rel);
    ensure_parent_contained(&vault, &full)?;
    if !full.exists() {
        bail!("NotFound: {rel}");
    }
    let is_dir = fs::metadata(&full)?.is_dir();
    let trash_rel = unique_trash_path(&vault, &rel, is_dir);
    let trash_full = vault.root.join(&trash_rel);
    if let Some(parent) = trash_full.parent() {
        fs::create_dir_all(parent)?;
    }
    fs::rename(&full, &trash_full).with_context(|| format!("Failed to move to trash: {rel}"))?;
    remove_known_prefix(&vault, &rel);
    remove_realpath_prefix(&vault, &rel);
    let _ = sync_vault_locked(&vault);
    Ok(TrashResult {
        trash_path: trash_rel,
    })
}

fn snapshot_markdown_tree(vault_id: &str, vault_root: &Path, dir: &Path) {
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    for entry in entries.flatten() {
        let path = entry.path();
        let Ok(ft) = entry.file_type() else { continue };
        if ft.is_symlink() {
            continue;
        }
        if ft.is_dir() {
            snapshot_markdown_tree(vault_id, vault_root, &path);
        } else if ft.is_file() {
            if let Ok(rel) = path.strip_prefix(vault_root) {
                let rel_str = rel.to_string_lossy().replace('\\', "/");
                if is_markdown_path(&rel_str) {
                    if let Ok(bytes) = fs::read(&path) {
                        let _ = recovery::save_snapshot(vault_id, &rel_str, &bytes);
                    }
                }
            }
        }
    }
}

pub fn delete_permanently(vault_id: &str, path: &str) -> Result<()> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    let rel = normalize_rel_path(path, false)?;
    let full = full_path(&vault, &rel);
    ensure_parent_contained(&vault, &full)?;
    let meta = match fs::symlink_metadata(&full) {
        Ok(m) => m,
        Err(_) => bail!("NotFound: {rel}"),
    };
    if meta.file_type().is_symlink() {
        fs::remove_file(&full)
            .with_context(|| format!("Failed to delete symlink permanently: {rel}"))?;
    } else if meta.is_dir() {
        snapshot_markdown_tree(&vault.id, &vault.root, &full);
        fs::remove_dir_all(&full)
            .with_context(|| format!("Failed to delete folder permanently: {rel}"))?;
    } else {
        if is_markdown_path(&rel) {
            if let Ok(bytes) = fs::read(&full) {
                let _ = recovery::save_snapshot(&vault.id, &rel, &bytes);
            }
        }
        fs::remove_file(&full)
            .with_context(|| format!("Failed to delete file permanently: {rel}"))?;
    }
    remove_known_prefix(&vault, &rel);
    remove_realpath_prefix(&vault, &rel);
    let _ = sync_vault_locked(&vault);
    Ok(())
}

pub fn restore_from_trash(
    vault_id: &str,
    trash_path: &str,
    target_path: Option<String>,
) -> Result<FileEntry> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    let trash_rel = normalize_rel_path(trash_path, true)?;
    let Some(stripped) = trash_rel.strip_prefix(".trash/") else {
        bail!("Not a trash path: {trash_rel}");
    };
    let target_input = target_path.unwrap_or_else(|| stripped.to_string());
    let target_rel = validate_new_path(&target_input)?;
    ensure_contained_path(&vault, &vault.root.join(&trash_rel))?;
    let trash_full = vault.root.join(&trash_rel);
    if !trash_full.exists() {
        bail!("NotFound: {trash_rel}");
    }
    let target_full = full_path(&vault, &target_rel);
    ensure_contained_path(&vault, &target_full)?;
    if target_full.exists() {
        bail!("AlreadyExists: {target_rel}");
    }
    if let Some(parent) = target_full.parent() {
        fs::create_dir_all(parent)?;
    }
    fs::rename(&trash_full, &target_full)?;
    set_realpath(&vault, &target_rel, &target_rel);
    let entry = entry_for_path(&target_rel, &target_full)?;
    record_known(&vault, &entry);
    let _ = sync_vault_locked(&vault);
    Ok(entry)
}

pub fn list_recovery(vault_id: &str, path: &str) -> Result<Vec<RecoveryEntry>> {
    let _vault = get_vault(vault_id)?;
    let rel = normalize_rel_path(path, false)?;
    recovery::list_snapshots(vault_id, &rel)
}

pub fn read_recovery(vault_id: &str, path: &str, snapshot_id: &str) -> Result<String> {
    let _vault = get_vault(vault_id)?;
    let rel = normalize_rel_path(path, false)?;
    let bytes = recovery::read_snapshot(vault_id, &rel, snapshot_id)?;
    let stripped = crate::vault::fs_atomic::strip_bom(&bytes);
    String::from_utf8(stripped.to_vec())
        .with_context(|| format!("Recovery snapshot is not valid UTF-8: {snapshot_id}"))
}

pub fn restore_recovery(vault_id: &str, path: &str, snapshot_id: &str) -> Result<WriteResult> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    let rel = normalize_rel_path(path, false)?;
    let bytes = recovery::read_snapshot(vault_id, &rel, snapshot_id)?;
    let stripped = crate::vault::fs_atomic::strip_bom(&bytes);
    let content = String::from_utf8(stripped.to_vec())
        .with_context(|| format!("Recovery snapshot is not valid UTF-8: {snapshot_id}"))?;
    write_note_locked(&vault, &rel, &content, None)
}

/// Lists trashed files recursively (paths relative to the vault root, starting
/// with `.trash/`). Folders are represented by their contained files.
pub fn list_trash(vault_id: &str) -> Result<Vec<String>> {
    let vault = get_vault(vault_id)?;
    let trash_root = vault.root.join(".trash");
    if !trash_root.is_dir() {
        return Ok(Vec::new());
    }
    fn walk(base: &Path, current: &Path, out: &mut Vec<String>) {
        let Ok(entries) = fs::read_dir(current) else {
            return;
        };
        for entry in entries.flatten() {
            let path = entry.path();
            let Ok(ft) = entry.file_type() else { continue };
            if ft.is_dir() {
                if entry.file_name().to_string_lossy().starts_with('.') {
                    continue;
                }
                walk(base, &path, out);
            } else if ft.is_file() {
                if let Ok(rel) = path.strip_prefix(base) {
                    out.push(format!(
                        ".trash/{}",
                        rel.to_string_lossy().replace('\\', "/")
                    ));
                }
            }
        }
    }
    let mut out = Vec::new();
    walk(&trash_root, &trash_root, &mut out);
    out.sort();
    Ok(out)
}
