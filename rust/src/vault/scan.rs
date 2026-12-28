use anyhow::{Context, Result};
use std::collections::HashMap;
use std::fs;
use std::path::Path;
use unicode_normalization::UnicodeNormalization;

use crate::api::vault_api::{FileEntry, FileKind};
use crate::vault::filters::IgnoreFilters;
use crate::vault::fs_atomic::system_time_to_ms;
use crate::vault::paths::is_ignored_system_name;

pub struct ScanResult {
    pub entries: Vec<FileEntry>,
    pub realpaths: HashMap<String, String>,
}

/// Scans a vault directory, skipping hidden dot entries, `node_modules` and
/// Obsidian `userIgnoreFilters`. Real on-disk names are preserved in a
/// normalized-path -> real-relative-path map (NFC/NFD safety).
pub fn scan_tree(root: &Path, filters: &IgnoreFilters) -> Result<ScanResult> {
    let mut entries = Vec::new();
    let mut realpaths = HashMap::new();
    let root_meta = fs::metadata(root)
        .with_context(|| format!("Vault directory does not exist: {}", root.display()))?;
    if !root_meta.is_dir() {
        anyhow::bail!("Vault path is not a directory: {}", root.display());
    }
    let canonical_root = fs::canonicalize(root).unwrap_or_else(|_| root.to_path_buf());
    walk(
        root,
        &canonical_root,
        "",
        filters,
        &mut entries,
        &mut realpaths,
    );
    entries.sort_by(|a, b| a.path.cmp(&b.path));
    Ok(ScanResult { entries, realpaths })
}

fn walk(
    root: &Path,
    canonical_root: &Path,
    rel_dir: &str,
    filters: &IgnoreFilters,
    entries: &mut Vec<FileEntry>,
    realpaths: &mut HashMap<String, String>,
) {
    let dir = if rel_dir.is_empty() {
        root.to_path_buf()
    } else {
        root.join(
            realpaths
                .get(rel_dir)
                .cloned()
                .unwrap_or_else(|| rel_dir.to_string()),
        )
    };
    let Ok(read_dir) = fs::read_dir(&dir) else {
        return;
    };
    let mut items: Vec<_> = read_dir.flatten().collect();
    items.sort_by_key(|entry| entry.file_name());
    for entry in items {
        let raw_name = entry.file_name().to_string_lossy().into_owned();
        if is_ignored_system_name(&raw_name) {
            continue;
        }
        let nfc_name: String = raw_name.as_str().nfc().collect();
        let rel = if rel_dir.is_empty() {
            nfc_name.clone()
        } else {
            format!("{rel_dir}/{nfc_name}")
        };
        let real_rel = if rel_dir.is_empty() {
            raw_name.clone()
        } else {
            let real_parent = realpaths
                .get(rel_dir)
                .cloned()
                .unwrap_or_else(|| rel_dir.to_string());
            format!("{real_parent}/{raw_name}")
        };
        let Ok(file_type) = entry.file_type() else {
            continue;
        };
        if file_type.is_symlink() {
            // Follow file symlinks only when they resolve inside this vault;
            // skip directory symlinks to avoid cycles and symlink escapes.
            let Ok(meta) = fs::metadata(entry.path()) else {
                continue;
            };
            if meta.is_dir() || !meta.is_file() {
                continue;
            }
            let Ok(target) = fs::canonicalize(entry.path()) else {
                continue;
            };
            if !target.starts_with(canonical_root) {
                continue;
            }
            if filters.matches_file(&rel) {
                continue;
            }
            entries.push(FileEntry {
                path: rel.clone(),
                kind: FileKind::File,
                size: meta.len() as i64,
                mtime_ms: system_time_to_ms(meta.modified()),
            });
            realpaths.insert(rel, real_rel);
            continue;
        }
        if file_type.is_dir() {
            if filters.matches_dir(&rel) {
                continue;
            }
            let meta = entry.metadata().ok();
            entries.push(FileEntry {
                path: rel.clone(),
                kind: FileKind::Folder,
                size: 0,
                mtime_ms: meta.map(|m| system_time_to_ms(m.modified())).unwrap_or(0),
            });
            realpaths.insert(rel.clone(), real_rel);
            walk(root, canonical_root, &rel, filters, entries, realpaths);
        } else if file_type.is_file() {
            if filters.matches_file(&rel) {
                continue;
            }
            let meta = entry.metadata().ok();
            let Some(meta) = meta else { continue };
            entries.push(FileEntry {
                path: rel.clone(),
                kind: FileKind::File,
                size: meta.len() as i64,
                mtime_ms: system_time_to_ms(meta.modified()),
            });
            realpaths.insert(rel.clone(), real_rel);
        }
    }
}
