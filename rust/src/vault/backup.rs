use std::fs::{self, File, OpenOptions};
use std::io::{Seek, Write};
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use anyhow::{bail, Context, Result};
use zip::write::SimpleFileOptions;
use zip::{CompressionMethod, ZipArchive, ZipWriter};

use crate::api::vault_api::{BackupInfo, RestoreInfo};
use crate::archive::zip_safe::{read_zip_entry, strict_relative_path};
use crate::vault::store::get_vault;

const MAX_BACKUP_ENTRIES: usize = 100_000;
const MAX_RESTORE_ENTRIES: usize = 100_000;
const MAX_SINGLE_FILE: u64 = 1024 * 1024 * 1024; // 1 GiB
const MAX_TOTAL_UNCOMPRESSED: u64 = 2 * 1024 * 1024 * 1024; // 2 GiB

struct BackupStats {
    files: i32,
    bytes: i64,
    skipped_symlinks: i32,
    entries: usize,
}

fn nonce() -> u128 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0)
}

fn is_skipped_dir(name: &str) -> bool {
    matches!(name, ".trash" | ".git" | "node_modules")
}

fn add_directory_contents<W: Write + Seek>(
    zip: &mut ZipWriter<W>,
    current: &Path,
    rel_prefix: &str,
    options: SimpleFileOptions,
    stats: &mut BackupStats,
) -> Result<()> {
    let mut items: Vec<_> = fs::read_dir(current)
        .with_context(|| format!("Failed to read directory: {}", current.display()))?
        .flatten()
        .collect();
    items.sort_by_key(|entry| entry.file_name());
    for entry in items {
        let file_name = entry.file_name();
        let name = file_name.to_string_lossy();
        let rel = if rel_prefix.is_empty() {
            name.to_string()
        } else {
            format!("{rel_prefix}/{name}")
        };
        stats.entries += 1;
        if stats.entries > MAX_BACKUP_ENTRIES {
            bail!("Vault has too many entries to back up");
        }
        let ft = entry
            .file_type()
            .with_context(|| format!("Failed to inspect: {}", entry.path().display()))?;
        if ft.is_symlink() {
            stats.skipped_symlinks += 1;
            continue;
        }
        if ft.is_dir() {
            if name.starts_with(".locus-tmp") || is_skipped_dir(&name) {
                continue;
            }
            zip.add_directory(format!("{rel}/"), options)?;
            add_directory_contents(zip, &entry.path(), &rel, options, stats)?;
        } else if ft.is_file() {
            if name.contains(".locus-tmp-") {
                continue;
            }
            let meta = entry
                .metadata()
                .with_context(|| format!("Failed to stat: {}", entry.path().display()))?;
            if meta.len() > MAX_SINGLE_FILE {
                bail!("File is too large to back up: {rel}");
            }
            if (stats.bytes as u64).saturating_add(meta.len()) > MAX_TOTAL_UNCOMPRESSED {
                bail!("Vault exceeds maximum backup size");
            }
            zip.start_file(rel.clone(), options)?;
            let mut source = File::open(entry.path())
                .with_context(|| format!("Failed to open for backup: {rel}"))?;
            let copied = std::io::copy(&mut source, zip)?;
            stats.files += 1;
            stats.bytes = stats.bytes.saturating_add(copied as i64);
        }
    }
    Ok(())
}

/// Creates a portable `.zip` backup of the vault (notes, attachments and
/// app/obsidian sidecar state), skipping `.trash`, `.git`, `node_modules` and
/// symlinks. The archive is written atomically through a sibling temp file.
pub fn backup_vault(vault_id: &str, dest_zip: &str) -> Result<BackupInfo> {
    let vault = get_vault(vault_id)?;
    let _guard = vault.io_lock.lock().unwrap();
    let root = fs::canonicalize(&vault.root)
        .with_context(|| format!("Vault directory missing: {}", vault.root.display()))?;
    let requested = PathBuf::from(dest_zip);
    let file_name = requested
        .file_name()
        .context("Backup destination must end with a file name")?
        .to_os_string();
    let parent = requested.parent().filter(|p| !p.as_os_str().is_empty());
    let parent = match parent {
        Some(p) => p.to_path_buf(),
        None => PathBuf::from("."),
    };
    fs::create_dir_all(&parent)
        .with_context(|| format!("Failed to create backup folder: {}", parent.display()))?;
    let parent = fs::canonicalize(&parent)?;
    let dest = parent.join(&file_name);
    if dest.starts_with(&root) {
        bail!("Backup destination must be outside the vault folder");
    }
    if dest.exists() {
        bail!("Backup destination already exists: {}", dest.display());
    }

    let temp = parent.join(format!(
        ".{}.part-{}-{}",
        file_name.to_string_lossy(),
        std::process::id(),
        nonce()
    ));
    let result = (|| -> Result<BackupInfo> {
        let file = OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&temp)
            .with_context(|| format!("Failed to create backup file: {}", temp.display()))?;
        let mut zip = ZipWriter::new(file);
        let options = SimpleFileOptions::default().compression_method(CompressionMethod::Deflated);
        let mut stats = BackupStats {
            files: 0,
            bytes: 0,
            skipped_symlinks: 0,
            entries: 0,
        };
        add_directory_contents(&mut zip, &root, "", options, &mut stats)?;
        let mut file = zip.finish()?;
        file.flush()?;
        file.sync_all()?;
        drop(file);
        if dest.exists() {
            bail!("Backup destination already exists: {}", dest.display());
        }
        fs::rename(&temp, &dest)
            .with_context(|| format!("Failed to finalize backup: {}", dest.display()))?;
        Ok(BackupInfo {
            path: dest.to_string_lossy().into_owned(),
            file_count: stats.files,
            total_bytes: stats.bytes,
            skipped_symlinks: stats.skipped_symlinks,
        })
    })();
    if result.is_err() {
        let _ = fs::remove_file(&temp);
    }
    result
}

/// Restores a backup archive into a brand-new folder (never overwrites an
/// existing folder). Rejects zip-slip paths, symlink entries, encrypted
/// entries and oversized archives.
pub fn restore_backup_zip(zip_path: &str, target_dir: &str) -> Result<RestoreInfo> {
    let source =
        File::open(zip_path).with_context(|| format!("Backup archive not found: {zip_path}"))?;
    let target = PathBuf::from(target_dir);
    if target.exists() {
        bail!("Restore target already exists: {}", target.display());
    }
    let file_name = target
        .file_name()
        .context("Restore target must have a folder name")?
        .to_os_string();
    let parent = target
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("."));
    fs::create_dir_all(&parent)
        .with_context(|| format!("Failed to create restore folder: {}", parent.display()))?;
    let parent = fs::canonicalize(&parent)?;
    let target = parent.join(&file_name);

    let staging = parent.join(format!(".locus-restore-{}-{}", std::process::id(), nonce()));
    fs::create_dir(&staging)
        .with_context(|| format!("Failed to create restore staging: {}", staging.display()))?;

    let result = (|| -> Result<RestoreInfo> {
        let mut archive = ZipArchive::new(source).context("Backup is not a valid ZIP archive")?;
        if archive.len() > MAX_RESTORE_ENTRIES {
            bail!("Backup contains too many entries");
        }
        let mut file_count = 0i32;
        let mut total_bytes = 0u64;
        for index in 0..archive.len() {
            let mut entry = archive.by_index_raw(index)?;
            if entry.encrypted() {
                bail!("Encrypted backup entries are not supported");
            }
            let entry_name = entry
                .name()
                .map(|n| n.into_owned())
                .map_err(|err| anyhow::anyhow!("Invalid backup entry name: {err}"))?;
            if entry.is_symlink() {
                bail!("Backup contains a symbolic link: {entry_name}");
            }
            let Some(enclosed) = strict_relative_path(&entry_name) else {
                bail!("Backup contains an unsafe path: {entry_name}");
            };
            let out_path = staging.join(&enclosed);
            if entry.is_dir() {
                fs::create_dir_all(&out_path)?;
                continue;
            }
            let remaining = MAX_TOTAL_UNCOMPRESSED.saturating_sub(total_bytes);
            if entry.size() > MAX_SINGLE_FILE || entry.size() > remaining {
                bail!("Backup exceeds maximum restore size limits");
            }
            let data = read_zip_entry(&mut entry, MAX_SINGLE_FILE.min(remaining))?;
            if data.len() as u64 > MAX_SINGLE_FILE
                || total_bytes.saturating_add(data.len() as u64) > MAX_TOTAL_UNCOMPRESSED
            {
                bail!("Backup exceeds maximum restore size limits");
            }
            if let Some(parent) = out_path.parent() {
                fs::create_dir_all(parent)?;
            }
            let mut out = OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(&out_path)
                .with_context(|| {
                    format!("Failed to write restored file: {}", enclosed.display())
                })?;
            out.write_all(&data)?;
            total_bytes = total_bytes.saturating_add(data.len() as u64);
            file_count += 1;
        }
        if target.exists() {
            bail!("Restore target already exists: {}", target.display());
        }
        fs::rename(&staging, &target)
            .with_context(|| format!("Failed to place restored vault: {}", target.display()))?;
        Ok(RestoreInfo {
            path: target.to_string_lossy().into_owned(),
            file_count,
            total_bytes: total_bytes as i64,
        })
    })();
    if result.is_err() {
        let _ = fs::remove_dir_all(&staging);
    }
    result
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Cursor;

    fn write_zip(path: &Path, add: impl FnOnce(&mut ZipWriter<Cursor<Vec<u8>>>)) {
        let cursor = Cursor::new(Vec::new());
        let mut writer = ZipWriter::new(cursor);
        add(&mut writer);
        let cursor = writer.finish().unwrap();
        fs::write(path, cursor.into_inner()).unwrap();
    }

    #[test]
    fn restore_rejects_zip_slip_and_symlink_entries() {
        let dir = tempfile::tempdir().unwrap();
        let traversal = dir.path().join("traversal.zip");
        write_zip(&traversal, |writer| {
            let options =
                SimpleFileOptions::default().compression_method(CompressionMethod::Deflated);
            writer.start_file("../evil.md", options).unwrap();
            writer.write_all(b"evil").unwrap();
        });
        let target = dir.path().join("restored-bad");
        let err =
            restore_backup_zip(traversal.to_str().unwrap(), target.to_str().unwrap()).unwrap_err();
        assert!(err.to_string().contains("unsafe path"));
        assert!(!target.exists());
        assert!(!dir.path().join("evil.md").exists());

        let symlink_zip = dir.path().join("symlink.zip");
        write_zip(&symlink_zip, |writer| {
            writer
                .add_symlink(
                    "link.md",
                    "/etc/passwd",
                    SimpleFileOptions::default().unix_permissions(0o777),
                )
                .unwrap();
        });
        let target = dir.path().join("restored-symlink");
        let err = restore_backup_zip(symlink_zip.to_str().unwrap(), target.to_str().unwrap())
            .unwrap_err();
        assert!(err.to_string().contains("symbolic link"));
        assert!(!target.exists());
    }
}
