use crate::frb_generated::StreamSink;
use anyhow::{Context, Result};
use notify::{recommended_watcher, Event, RecommendedWatcher, RecursiveMode, Watcher};
use std::collections::HashSet;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::Ordering;
use std::sync::{mpsc, Arc};
use std::time::{Duration, Instant};
use unicode_normalization::UnicodeNormalization;

use crate::api::vault_api::{FileEntry, FileKind, VaultEvent, VaultEventKind};
use crate::vault::filters::IgnoreFilters;
use crate::vault::fs_atomic::system_time_to_ms;
use crate::vault::paths::{is_hidden_rel, is_markdown_path};
use crate::vault::store::{full_path, get_vault, Vault};

pub fn watch_vault(vault_id: &str, sink: StreamSink<VaultEvent>) -> Result<()> {
    let vault = get_vault(vault_id)?;
    std::thread::Builder::new()
        .name("graphink-vault-watch".to_string())
        .spawn(move || {
            let _ = watch_loop(vault, sink);
        })
        .context("Failed to spawn vault watcher thread")?;
    Ok(())
}

fn watch_loop(vault: Arc<Vault>, sink: StreamSink<VaultEvent>) -> Result<()> {
    let (tx, rx) = mpsc::channel::<notify::Result<Event>>();
    let mut watcher: RecommendedWatcher = recommended_watcher(move |res| {
        let _ = tx.send(res);
    })?;
    watcher.watch(&vault.root, RecursiveMode::Recursive)?;
    while !vault.closed.load(Ordering::SeqCst) {
        let mut paths: Vec<PathBuf> = Vec::new();
        match rx.recv_timeout(Duration::from_millis(200)) {
            Ok(Ok(event)) => paths.extend(event.paths),
            Ok(Err(err)) => {
                let _ = sink.add(VaultEvent {
                    kind: VaultEventKind::Error,
                    path: String::new(),
                    old_path: None,
                    message: Some(err.to_string()),
                });
                continue;
            }
            Err(mpsc::RecvTimeoutError::Timeout) => continue,
            Err(mpsc::RecvTimeoutError::Disconnected) => break,
        }
        let deadline = Instant::now() + Duration::from_millis(60);
        loop {
            let now = Instant::now();
            if now >= deadline {
                break;
            }
            match rx.recv_timeout(deadline - now) {
                Ok(Ok(event)) => paths.extend(event.paths),
                Ok(Err(_)) => {}
                Err(_) => break,
            }
        }
        if paths.is_empty() {
            continue;
        }
        let events = reconcile_paths(&vault, paths);
        for event in events {
            if sink.add(event).is_err() {
                return Ok(());
            }
        }
        if vault.closed.load(Ordering::SeqCst) {
            break;
        }
    }
    drop(watcher);
    Ok(())
}

fn path_to_rel(vault: &Vault, path: &Path) -> Option<String> {
    let rel = path.strip_prefix(&vault.root).ok()?;
    let mut parts: Vec<String> = Vec::new();
    for component in rel.components() {
        let raw = component.as_os_str().to_string_lossy().into_owned();
        if raw.is_empty() {
            continue;
        }
        parts.push(raw.nfc().collect());
    }
    if parts.is_empty() {
        None
    } else {
        Some(parts.join("/"))
    }
}

fn is_skipped_rel(rel: &str) -> bool {
    if is_hidden_rel(rel) {
        return true;
    }
    rel.split('/').any(|segment| segment == "node_modules")
}

fn collect_markdown_files(vault: &Vault, rel_dir: &str, out: &mut Vec<String>) {
    let base = full_path(vault, rel_dir);
    let Ok(read_dir) = fs::read_dir(&base) else {
        return;
    };
    for entry in read_dir.flatten() {
        let raw_name = entry.file_name().to_string_lossy().into_owned();
        if raw_name.starts_with('.') || raw_name == "node_modules" {
            continue;
        }
        let nfc_name: String = raw_name.nfc().collect();
        let rel = format!("{rel_dir}/{nfc_name}");
        let Ok(file_type) = entry.file_type() else {
            continue;
        };
        if file_type.is_dir() {
            collect_markdown_files(vault, &rel, out);
        } else if file_type.is_file() && is_markdown_path(&rel) {
            out.push(rel);
        }
    }
}

fn handle_file(vault: &Vault, rel: &str, filters: &IgnoreFilters, events: &mut Vec<VaultEvent>) {
    if !is_markdown_path(rel) || filters.matches_file(rel) {
        return;
    }
    let full = full_path(vault, rel);
    let Ok(meta) = fs::metadata(&full) else {
        return;
    };
    if !meta.is_file() {
        return;
    }
    let entry = FileEntry {
        path: rel.to_string(),
        kind: FileKind::File,
        size: meta.len() as i64,
        mtime_ms: system_time_to_ms(meta.modified()),
    };
    let mut known = vault.known.lock().unwrap();
    let previous = known.get(rel);
    if let Some(prev) = previous {
        if prev.size == entry.size && prev.mtime_ms == entry.mtime_ms {
            return;
        }
        known.insert(rel.to_string(), entry);
        events.push(VaultEvent {
            kind: VaultEventKind::FileModified,
            path: rel.to_string(),
            old_path: None,
            message: None,
        });
    } else {
        known.insert(rel.to_string(), entry);
        events.push(VaultEvent {
            kind: VaultEventKind::FileCreated,
            path: rel.to_string(),
            old_path: None,
            message: None,
        });
    }
}

fn process_existing(
    vault: &Vault,
    rel: &str,
    filters: &IgnoreFilters,
    events: &mut Vec<VaultEvent>,
) {
    let full = full_path(vault, rel);
    let Ok(meta) = fs::metadata(&full) else {
        return;
    };
    if meta.is_dir() {
        let mut files = Vec::new();
        collect_markdown_files(vault, rel, &mut files);
        for file_rel in files {
            if !is_skipped_rel(&file_rel) {
                handle_file(vault, &file_rel, filters, events);
            }
        }
    } else if meta.is_file() {
        handle_file(vault, rel, filters, events);
    }
}

fn reconcile_paths(vault: &Arc<Vault>, raw_paths: Vec<PathBuf>) -> Vec<VaultEvent> {
    let filters = IgnoreFilters::load(&vault.root);
    let mut events = Vec::new();
    let mut candidates: Vec<String> = Vec::new();
    let mut seen: HashSet<String> = HashSet::new();
    for path in raw_paths {
        if let Some(rel) = path_to_rel(vault, &path) {
            if seen.insert(rel.clone()) {
                candidates.push(rel);
            }
        }
    }
    let mut maybe_deleted: Vec<String> = Vec::new();
    for rel in candidates.clone() {
        if is_skipped_rel(&rel) {
            continue;
        }
        let full = full_path(vault, &rel);
        match fs::metadata(&full) {
            Ok(_) => process_existing(vault, &rel, &filters, &mut events),
            Err(_) => maybe_deleted.push(rel),
        }
    }
    if !maybe_deleted.is_empty() {
        std::thread::sleep(Duration::from_millis(100));
        for rel in maybe_deleted {
            let full = full_path(vault, &rel);
            match fs::metadata(&full) {
                Ok(_) => process_existing(vault, &rel, &filters, &mut events),
                Err(_) => {
                    let mut known = vault.known.lock().unwrap();
                    let prefix = format!("{rel}/");
                    let removed: Vec<String> = known
                        .keys()
                        .filter(|key| *key == &rel || key.starts_with(&prefix))
                        .cloned()
                        .collect();
                    for key in removed {
                        known.remove(&key);
                        events.push(VaultEvent {
                            kind: VaultEventKind::FileDeleted,
                            path: key,
                            old_path: None,
                            message: None,
                        });
                    }
                }
            }
        }
    }
    events
}
