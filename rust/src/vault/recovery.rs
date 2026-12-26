use anyhow::{bail, Result};
use std::fs;
use std::path::PathBuf;

use crate::api::vault_api::RecoveryEntry;
use crate::vault::core_state;
use crate::vault::fs_atomic::now_ms;
use crate::vault::store::sha256_hex;

const MAX_SNAPSHOTS_PER_PATH: usize = 20;

fn snapshots_dir(vault_id: &str, rel: &str) -> Result<PathBuf> {
    let path_hash = &sha256_hex(rel.as_bytes())[..16];
    Ok(core_state::app_data_dir_or_temp()
        .join("recovery")
        .join(vault_id)
        .join(path_hash))
}

/// Saves a recovery snapshot of `bytes` for `rel`, keeping the newest 20.
pub fn save_snapshot(vault_id: &str, rel: &str, bytes: &[u8]) -> Result<()> {
    if bytes.is_empty() {
        return Ok(());
    }
    let dir = snapshots_dir(vault_id, rel)?;
    fs::create_dir_all(&dir)?;
    let mut stamp = now_ms();
    while dir.join(format!("{stamp:013}.snap")).exists() {
        stamp += 1;
    }
    let snapshot_path = dir.join(format!("{stamp:013}.snap"));
    fs::write(&snapshot_path, bytes)?;
    prune(&dir)?;
    Ok(())
}

fn prune(dir: &PathBuf) -> Result<()> {
    let mut files: Vec<PathBuf> = fs::read_dir(dir)?
        .flatten()
        .map(|entry| entry.path())
        .filter(|path| path.extension().and_then(|e| e.to_str()) == Some("snap"))
        .collect();
    files.sort();
    if files.len() > MAX_SNAPSHOTS_PER_PATH {
        let remove_count = files.len() - MAX_SNAPSHOTS_PER_PATH;
        for old in files.into_iter().take(remove_count) {
            let _ = fs::remove_file(old);
        }
    }
    Ok(())
}

pub fn list_snapshots(vault_id: &str, rel: &str) -> Result<Vec<RecoveryEntry>> {
    let dir = snapshots_dir(vault_id, rel)?;
    if !dir.exists() {
        return Ok(Vec::new());
    }
    let mut entries = Vec::new();
    for item in fs::read_dir(&dir)?.flatten() {
        let name = item.file_name().to_string_lossy().into_owned();
        if !name.ends_with(".snap") {
            continue;
        }
        let stamp_str = name.trim_end_matches(".snap");
        let Ok(stamp) = stamp_str.parse::<i64>() else {
            continue;
        };
        let size = item.metadata().map(|m| m.len() as i64).unwrap_or(0);
        entries.push(RecoveryEntry {
            id: name,
            path: rel.to_string(),
            created_at_ms: stamp,
            size,
        });
    }
    entries.sort_by_key(|entry| std::cmp::Reverse(entry.created_at_ms));
    Ok(entries)
}

pub fn read_snapshot(vault_id: &str, rel: &str, snapshot_id: &str) -> Result<Vec<u8>> {
    if snapshot_id.is_empty()
        || !snapshot_id.ends_with(".snap")
        || !snapshot_id
            .trim_end_matches(".snap")
            .chars()
            .all(|c| c.is_ascii_digit())
    {
        bail!("Invalid recovery snapshot id: {snapshot_id}");
    }
    let dir = snapshots_dir(vault_id, rel)?;
    let path = dir.join(snapshot_id);
    if !path.exists() {
        bail!("Recovery snapshot not found: {snapshot_id}");
    }
    Ok(fs::read(path)?)
}
