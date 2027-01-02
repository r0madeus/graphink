use std::fs::{self, File, OpenOptions};
use std::io::{BufReader, Write};
use std::path::{Path, PathBuf};
use std::sync::OnceLock;

use anyhow::{bail, Context, Result};
use regex::Regex;
use zip::ZipArchive;

use crate::api::archive_api::NotionImportResult;
use crate::archive::zip_safe::read_zip_entry;

const MAX_ENTRIES: usize = 5000;
const MAX_TOTAL_BYTES: u64 = 300 * 1024 * 1024;
const MAX_ZIP_BYTES: u64 = 350 * 1024 * 1024;

fn uuid_suffix_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(?:[ -]|%20)?[0-9a-fA-F]{32}").unwrap())
}

fn uuid_name_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(?:[ -]|%20)[0-9a-fA-F]{32}$").unwrap())
}

fn md_link_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(\[[^\]]*\]\()([^)\r\n]+)(\))").unwrap())
}

fn wikilink_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(\[\[)([^\[\]\r\n]+)(\]\])").unwrap())
}

fn clean_name(name: &str) -> String {
    let mut cleaned = name.trim().to_string();
    if let Some(dot) = cleaned.rfind('.') {
        if dot > 0 {
            let stem_source = &cleaned[..dot];
            let stem = uuid_name_regex()
                .replace_all(stem_source, "")
                .trim()
                .to_string();
            let ext = &cleaned[dot..];
            cleaned = format!("{stem}{ext}");
        }
    }
    cleaned = uuid_name_regex()
        .replace_all(&cleaned, "")
        .trim()
        .to_string();
    cleaned = cleaned
        .chars()
        .map(|c| {
            if matches!(c, '\\' | ':' | '*' | '?' | '"' | '<' | '>' | '|') {
                '-'
            } else {
                c
            }
        })
        .collect();
    if cleaned.is_empty() {
        "Untitled".to_string()
    } else {
        cleaned
    }
}

fn safe_entry_path(raw_name: &str) -> Option<String> {
    let normalized = raw_name.replace('\\', "/");
    if normalized.starts_with('/') {
        return None;
    }
    let mut parts = Vec::new();
    for segment in normalized.split('/') {
        if segment.is_empty() || segment == "." {
            continue;
        }
        if segment == ".." {
            return None;
        }
        if segment == "__MACOSX" || segment.starts_with('.') {
            continue;
        }
        parts.push(clean_name(segment));
    }
    if parts.is_empty() {
        None
    } else {
        Some(parts.join("/"))
    }
}

fn clean_markdown_links(content: &str) -> String {
    let after_md = md_link_regex().replace_all(content, |caps: &regex::Captures| {
        let prefix = caps.get(1).map(|m| m.as_str()).unwrap_or("");
        let target = caps.get(2).map(|m| m.as_str()).unwrap_or("");
        let suffix = caps.get(3).map(|m| m.as_str()).unwrap_or("");
        let lower = target.trim().to_lowercase();
        if lower.starts_with("http://")
            || lower.starts_with("https://")
            || lower.starts_with("mailto:")
        {
            return caps.get(0).map(|m| m.as_str()).unwrap_or("").to_string();
        }
        let cleaned = uuid_suffix_regex().replace_all(target, "");
        format!("{prefix}{cleaned}{suffix}")
    });
    wikilink_regex()
        .replace_all(&after_md, |caps: &regex::Captures| {
            let prefix = caps.get(1).map(|m| m.as_str()).unwrap_or("");
            let inner = caps.get(2).map(|m| m.as_str()).unwrap_or("");
            let suffix = caps.get(3).map(|m| m.as_str()).unwrap_or("");
            let cleaned = uuid_suffix_regex().replace_all(inner, "");
            format!("{prefix}{cleaned}{suffix}")
        })
        .into_owned()
}

fn extension_lower(path: &str) -> String {
    let base = path.rsplit('/').next().unwrap_or(path);
    match base.rfind('.') {
        Some(index) if index > 0 => base[index..].to_lowercase(),
        _ => String::new(),
    }
}

fn is_allowed_extension(ext: &str) -> bool {
    matches!(
        ext,
        ".md" | ".csv" | ".png" | ".jpg" | ".jpeg" | ".gif" | ".webp" | ".svg" | ".pdf"
    )
}

pub fn import_notion_zip(
    zip_path: &str,
    parent_dir: &str,
    folder_name: Option<&str>,
) -> Result<NotionImportResult> {
    let source = Path::new(zip_path);
    if !source.is_file() {
        bail!("ZIP file not found");
    }
    let size = fs::metadata(source)?.len();
    if size == 0 || size > MAX_ZIP_BYTES {
        bail!("ZIP file is empty or too large");
    }
    let file = File::open(source).context("ZIP file not found")?;
    let mut archive = ZipArchive::new(BufReader::new(file))
        .map_err(|err| anyhow::anyhow!("Invalid ZIP archive: {err}"))?;
    if archive.len() > MAX_ENTRIES {
        bail!("ZIP archive has too many entries");
    }

    let parent = PathBuf::from(parent_dir);
    fs::create_dir_all(&parent)?;
    let base_name = match folder_name.map(str::trim).filter(|name| !name.is_empty()) {
        Some(name) => clean_name(name),
        None => clean_name("Notion Import"),
    };
    let mut target = parent.join(&base_name);
    let mut counter = 2;
    while target.exists() {
        target = parent.join(format!("{base_name} {counter}"));
        counter += 1;
    }
    fs::create_dir(&target)
        .with_context(|| format!("Failed to create import folder: {}", target.display()))?;

    let result = (|| -> Result<(i32, i32)> {
        let mut total_bytes = 0u64;
        let mut file_count = 0i32;
        let mut note_count = 0i32;
        for index in 0..archive.len() {
            let mut entry = archive
                .by_index_raw(index)
                .map_err(|err| anyhow::anyhow!("Invalid ZIP archive: {err}"))?;
            if entry.is_dir() || entry.is_symlink() || entry.encrypted() {
                continue;
            }
            let Ok(entry_name) = entry.name() else {
                continue;
            };
            let Some(safe) = safe_entry_path(entry_name.as_ref()) else {
                continue;
            };
            let ext = extension_lower(&safe);
            if !is_allowed_extension(&ext) {
                continue;
            }
            let remaining = MAX_TOTAL_BYTES.saturating_sub(total_bytes);
            if entry.size() > remaining || entry.size() > MAX_TOTAL_BYTES {
                bail!("ZIP contents exceed size limit");
            }
            let data = read_zip_entry(&mut entry, remaining)?;
            total_bytes = total_bytes.saturating_add(data.len() as u64);
            if total_bytes > MAX_TOTAL_BYTES {
                bail!("ZIP contents exceed size limit");
            }

            let output = if ext == ".md" || ext == ".csv" {
                let text = String::from_utf8_lossy(&data);
                let cleaned = if ext == ".md" {
                    clean_markdown_links(&text)
                } else {
                    text.into_owned()
                };
                if ext == ".md" {
                    note_count += 1;
                }
                cleaned.into_bytes()
            } else {
                data
            };
            let mut dest = target.clone();
            for segment in safe.split('/') {
                dest.push(segment);
            }
            if let Some(parent) = dest.parent() {
                fs::create_dir_all(parent)?;
            }
            let mut out = OpenOptions::new()
                .write(true)
                .create(true)
                .truncate(true)
                .open(&dest)
                .with_context(|| format!("Failed to write imported file: {}", dest.display()))?;
            out.write_all(&output)?;
            file_count += 1;
        }
        Ok((file_count, note_count))
    })();

    match result {
        Ok((0, _)) => {
            let _ = fs::remove_dir_all(&target);
            bail!("No supported Markdown/CSV/image files found");
        }
        Ok((file_count, note_count)) => Ok(NotionImportResult {
            vault_path: target.to_string_lossy().into_owned(),
            file_count,
            note_count,
        }),
        Err(err) => {
            let _ = fs::remove_dir_all(&target);
            Err(err)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Cursor;

    fn zip_bytes(entries: &[(&str, &str)]) -> Vec<u8> {
        let mut out = Cursor::new(Vec::new());
        {
            let mut writer = zip::ZipWriter::new(&mut out);
            let options = zip::write::SimpleFileOptions::default()
                .compression_method(zip::CompressionMethod::Stored);
            for (name, content) in entries {
                writer.start_file(*name, options).unwrap();
                writer.write_all(content.as_bytes()).unwrap();
            }
            writer.finish().unwrap();
        }
        out.into_inner()
    }

    #[test]
    fn imports_strips_uuids_and_keeps_allowed_files_only() {
        let dir = tempfile::tempdir().unwrap();
        let archive = zip_bytes(&[
            (
                "Notlar/Osmanli Tarihi 0123456789abcdef0123456789abcdef.md",
                "[[Anayasa 0123456789abcdef0123456789abcdef]]",
            ),
            ("Notlar/.DS_Store", "x"),
            ("../evil.md", "# evil"),
            ("Notlar/data.csv", "a,b\n1,2\n"),
        ]);
        let zip_path = dir.path().join("export.zip");
        fs::write(&zip_path, &archive).unwrap();
        let result = import_notion_zip(
            zip_path.to_str().unwrap(),
            dir.path().to_str().unwrap(),
            Some("Notion Kasa"),
        )
        .unwrap();
        let imported = PathBuf::from(&result.vault_path);
        assert_eq!(result.note_count, 1);
        assert_eq!(result.file_count, 2);
        let md = fs::read_to_string(imported.join("Notlar/Osmanli Tarihi.md")).unwrap();
        assert!(md.contains("[[Anayasa]]"));
        assert!(!md.contains("0123456789abcdef"));
        assert!(!imported.join("Notlar/.DS_Store").exists());
        assert!(!dir.path().join("evil.md").exists());
    }

    #[test]
    fn strips_links_but_keeps_hashes_and_external_urls() {
        let md5 = "d41d8cd98f00b204e9800998ecf8427e";
        let input = format!(
            "# Page\n\nChecksum: `{md5}`\nSee [Other](Other%201234567890abcdef1234567890abcdef.md) and [Web](https://example.com/{md5})\n"
        );
        let out = clean_markdown_links(&input);
        assert!(out.contains(md5));
        assert!(out.contains("(Other.md)"));
        assert!(out.contains("https://example.com/"));
    }
}
