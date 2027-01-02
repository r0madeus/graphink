use std::fs::{self, OpenOptions};
use std::io::{Cursor, Read, Write};
use std::path::{Path, PathBuf};

use anyhow::{bail, Context, Result};
use flate2::read::DeflateDecoder;
use zip::read::ZipFile;
use zip::{CompressionMethod, ZipArchive};

#[derive(Clone, Copy, Debug)]
pub struct ZipLimits {
    pub max_entries: usize,
    pub max_archive_bytes: usize,
    pub max_total_bytes: u64,
}

pub const PLUGIN_ZIP_LIMITS: ZipLimits = ZipLimits {
    max_entries: 512,
    max_archive_bytes: 32 * 1024 * 1024,
    max_total_bytes: 16 * 1024 * 1024,
};

fn is_symlink_mode(mode: Option<u32>) -> bool {
    matches!(mode, Some(value) if (value & 0o170000) == 0o120000)
}

/// Reads one entry with explicit size bounds and stored/deflate-only
/// decompression. CRC is verified when the archive provides a non-zero value
/// (some minimal hand-built plugin archives leave it unset).
/// Strict relative path validation for backup restore: rejects backslashes,
/// absolute paths, traversal and platform prefixes; returns `None` if unsafe.
pub fn strict_relative_path(name: &str) -> Option<PathBuf> {
    if name.is_empty() || name.contains('\\') {
        return None;
    }
    let path = Path::new(name);
    if path.is_absolute() {
        return None;
    }
    let mut out = PathBuf::new();
    for component in path.components() {
        match component {
            std::path::Component::Normal(part) => out.push(part),
            std::path::Component::CurDir => {}
            _ => return None,
        }
    }
    if out.as_os_str().is_empty() {
        None
    } else {
        Some(out)
    }
}

pub fn read_zip_entry<R: Read>(entry: &mut ZipFile<'_, R>, max_bytes: u64) -> Result<Vec<u8>> {
    if entry.encrypted() {
        bail!("Encrypted ZIP entries are not supported");
    }
    let name = entry
        .name()
        .map(|n| n.into_owned())
        .map_err(|err| anyhow::anyhow!("Invalid ZIP entry name: {err}"))?;
    if entry.size() > max_bytes {
        bail!("ZIP archive exceeds maximum size limit");
    }
    let method = entry.compression();
    let declared_crc = entry.crc32();
    let mut raw = Vec::new();
    entry
        .read_to_end(&mut raw)
        .map_err(|err| anyhow::anyhow!("Invalid ZIP archive: {err}"))?;
    let data = match method {
        CompressionMethod::Stored => raw,
        CompressionMethod::Deflated => {
            let mut out = Vec::new();
            DeflateDecoder::new(&raw[..])
                .take(max_bytes.saturating_add(1))
                .read_to_end(&mut out)
                .map_err(|err| anyhow::anyhow!("Invalid ZIP archive: {err}"))?;
            out
        }
        other => bail!("Unsupported ZIP compression method ({other:?}) for {name}"),
    };
    if data.len() as u64 > max_bytes {
        bail!("ZIP archive exceeds maximum size limit");
    }
    if declared_crc != 0 && crc32fast::hash(&data) != declared_crc {
        bail!("Invalid checksum for ZIP entry: {name}");
    }
    Ok(data)
}

/// Extracts a ZIP archive into [target_dir] with shared safeguards used by
/// every Locus archive consumer: entry-count/size limits, stored/deflate-only
/// decompression (zip crate feature set), zip-slip rejection, symlink and
/// encrypted-entry rejection, and bounded streaming reads.
pub fn extract_zip_bytes(bytes: &[u8], target_dir: &Path, limits: ZipLimits) -> Result<()> {
    if bytes.is_empty() {
        bail!("Invalid ZIP archive: empty file");
    }
    if bytes.len() > limits.max_archive_bytes {
        bail!("ZIP archive exceeds maximum archive size");
    }
    let mut archive = ZipArchive::new(Cursor::new(bytes))
        .map_err(|err| anyhow::anyhow!("Invalid ZIP archive: {err}"))?;
    if archive.len() > limits.max_entries {
        bail!("ZIP archive contains too many entries");
    }
    fs::create_dir_all(target_dir).with_context(|| {
        format!(
            "Failed to create extraction directory: {}",
            target_dir.display()
        )
    })?;
    let root = fs::canonicalize(target_dir)?;
    let mut total_written = 0u64;

    for index in 0..archive.len() {
        let mut entry = archive
            .by_index_raw(index)
            .map_err(|err| anyhow::anyhow!("Invalid ZIP archive: {err}"))?;
        if entry.encrypted() {
            bail!("Encrypted ZIP entries are not supported");
        }
        let entry_name = entry
            .name()
            .map(|n| n.into_owned())
            .map_err(|err| anyhow::anyhow!("Invalid ZIP entry name: {err}"))?;
        if entry.is_symlink() || is_symlink_mode(entry.unix_mode()) {
            bail!("ZIP archive contains a symbolic link: {entry_name}");
        }
        let name = entry_name.replace('\\', "/");
        if name.is_empty() || name.starts_with('/') || name.starts_with("__MACOSX/") {
            continue;
        }
        let segments: Vec<&str> = name
            .split('/')
            .filter(|segment| !segment.is_empty())
            .collect();
        if segments
            .iter()
            .any(|segment| *segment == ".." || *segment == ".")
        {
            bail!("Unsafe path in ZIP archive: {name}");
        }
        if segments.is_empty() {
            continue;
        }

        let mut out_path: PathBuf = root.clone();
        for segment in &segments {
            out_path.push(segment);
        }
        if !out_path.starts_with(&root) {
            bail!("ZIP entry escapes target directory: {name}");
        }

        if entry.is_dir() || name.ends_with('/') {
            fs::create_dir_all(&out_path)?;
            continue;
        }

        let remaining = limits.max_total_bytes.saturating_sub(total_written);
        if entry.size() > remaining || entry.size() > limits.max_total_bytes {
            bail!("ZIP archive exceeds maximum size limit");
        }
        if let Some(parent) = out_path.parent() {
            fs::create_dir_all(parent)?;
        }
        let content = read_zip_entry(&mut entry, remaining)?;
        total_written = total_written.saturating_add(content.len() as u64);
        if total_written > limits.max_total_bytes {
            bail!("ZIP archive exceeds maximum size limit");
        }
        let mut file = OpenOptions::new()
            .write(true)
            .create(true)
            .truncate(true)
            .open(&out_path)
            .with_context(|| format!("Failed to write extracted file: {}", out_path.display()))?;
        file.write_all(&content)?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn stored_zip(entries: &[(&str, &[u8])]) -> Vec<u8> {
        let mut out = Cursor::new(Vec::new());
        {
            let mut writer = zip::ZipWriter::new(&mut out);
            let options = zip::write::SimpleFileOptions::default()
                .compression_method(zip::CompressionMethod::Stored);
            for (name, data) in entries {
                writer.start_file(*name, options).unwrap();
                writer.write_all(data).unwrap();
            }
            writer.finish().unwrap();
        }
        out.into_inner()
    }

    #[test]
    fn extracts_safe_entries_and_rejects_traversal() {
        let dir = tempfile::tempdir().unwrap();
        let bytes = stored_zip(&[
            ("plugin/locus-plugin.json", b"{}"),
            ("plugin/main.js", b"locus.log('hi')"),
        ]);
        extract_zip_bytes(&bytes, dir.path(), PLUGIN_ZIP_LIMITS).unwrap();
        assert!(dir.path().join("plugin/locus-plugin.json").is_file());

        let bad = stored_zip(&[("../escape.txt", b"evil")]);
        let err = extract_zip_bytes(&bad, dir.path(), PLUGIN_ZIP_LIMITS).unwrap_err();
        assert!(err.to_string().contains("Unsafe path"));
        assert!(!dir.path().parent().unwrap().join("escape.txt").exists());
    }

    #[test]
    fn enforces_entry_and_byte_limits() {
        let dir = tempfile::tempdir().unwrap();
        let bytes = stored_zip(&[("a.txt", b"1234567890")]);
        let limits = ZipLimits {
            max_entries: 1,
            max_archive_bytes: 1024,
            max_total_bytes: 4,
        };
        let err = extract_zip_bytes(&bytes, dir.path(), limits).unwrap_err();
        assert!(err.to_string().contains("size limit"));
    }
}
