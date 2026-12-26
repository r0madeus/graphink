use anyhow::{bail, Context, Result};
use unicode_normalization::UnicodeNormalization;

/// Normalizes a vault-relative path to POSIX form:
/// - backslashes become slashes, NBSP/narrow NBSP become regular spaces
/// - leading/trailing slashes and duplicate slashes are removed
/// - Unicode NFC normalization is applied
/// - absolute paths, drive letters and `.`/`..` segments are rejected
/// - hidden dot segments are rejected unless `allow_hidden` is true
pub fn normalize_rel_path(input: &str, allow_hidden: bool) -> Result<String> {
    if input.contains('\0') {
        bail!("Vault path contains a NUL character");
    }
    let replaced = input
        .replace('\\', "/")
        .replace(['\u{00A0}', '\u{202F}'], " ");
    if replaced.starts_with('/') || looks_like_drive_path(&replaced) {
        bail!("Absolute paths are not allowed: {input}");
    }
    let trimmed = replaced.trim_matches('/');
    if trimmed.is_empty() {
        bail!("Vault path is empty");
    }
    let mut parts: Vec<String> = Vec::new();
    for raw_segment in trimmed.split('/') {
        if raw_segment.is_empty() {
            continue;
        }
        if raw_segment == "." || raw_segment == ".." {
            bail!("Invalid path segment in: {input}");
        }
        if raw_segment.starts_with('.') && !allow_hidden {
            bail!("Hidden paths are not allowed: {input}");
        }
        let normalized: String = raw_segment.nfc().collect();
        if normalized.is_empty() {
            continue;
        }
        parts.push(normalized);
    }
    if parts.is_empty() {
        bail!("Vault path is empty");
    }
    Ok(parts.join("/"))
}

fn looks_like_drive_path(path: &str) -> bool {
    let bytes = path.as_bytes();
    bytes.len() >= 2 && bytes[0].is_ascii_alphabetic() && bytes[1] == b':'
}

/// Validates a path for creating a new file/folder or renaming to it.
/// Applies cross-platform name hygiene so notes stay portable across
/// Linux, Windows and Android vaults.
pub fn validate_new_path(input: &str) -> Result<String> {
    let rel = normalize_rel_path(input, false)?;
    for segment in rel.split('/') {
        validate_segment(segment).with_context(|| format!("Invalid path: {rel}"))?;
    }
    Ok(rel)
}

fn validate_segment(segment: &str) -> Result<()> {
    if segment.is_empty() {
        bail!("Empty path segment");
    }
    if segment.chars().any(|c| {
        (c as u32) < 0x20 || matches!(c, '<' | '>' | ':' | '"' | '|' | '?' | '*' | '/' | '\\')
    }) {
        bail!("Path segment contains a forbidden character: {segment}");
    }
    if segment.ends_with('.') || segment.ends_with(' ') {
        bail!("Path segment must not end with a dot or space: {segment}");
    }
    let stem = segment
        .split('.')
        .next()
        .unwrap_or(segment)
        .trim()
        .to_ascii_uppercase();
    let reserved = matches!(stem.as_str(), "CON" | "PRN" | "AUX" | "NUL")
        || is_reserved_numbered_device(&stem);
    if reserved {
        bail!("Path segment uses a reserved device name: {segment}");
    }
    Ok(())
}

fn is_reserved_numbered_device(stem: &str) -> bool {
    if stem.len() == 4 && (stem.starts_with("COM") || stem.starts_with("LPT")) {
        let digit = stem.as_bytes()[3];
        return (b'1'..=b'9').contains(&digit);
    }
    false
}

pub fn is_hidden_rel(rel: &str) -> bool {
    rel.split('/').any(|segment| segment.starts_with('.'))
}

/// Returns true for directory names that should never enter the vault tree.
pub fn is_ignored_system_name(name: &str) -> bool {
    name.starts_with('.') || name == "node_modules"
}

pub fn is_markdown_path(rel: &str) -> bool {
    rel.to_ascii_lowercase().ends_with(".md")
}

/// Normalizes a name or link target for case-insensitive comparison,
/// matching Obsidian/Graphink's Turkish-aware lowercasing.
pub fn normalize_key(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return String::new();
    }
    let replaced = trimmed.replace(['İ', '\u{0130}'], "i");
    let lowered = replaced.to_lowercase();
    lowered.split_whitespace().collect::<Vec<_>>().join(" ")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalizes_slashes_and_unicode() {
        assert_eq!(
            normalize_rel_path("notes\\\\Sub//Note.md", false).unwrap(),
            "notes/Sub/Note.md"
        );
        assert_eq!(
            normalize_rel_path("/notes/Note.md/", true)
                .unwrap_err()
                .to_string(),
            "Absolute paths are not allowed: /notes/Note.md/"
        );
        assert_eq!(
            normalize_rel_path("notes/NBSP\u{00A0}Note.md", false).unwrap(),
            "notes/NBSP Note.md"
        );
    }

    #[test]
    fn rejects_traversal_and_hidden_paths() {
        assert!(normalize_rel_path("../evil.md", false).is_err());
        assert!(normalize_rel_path("notes/../../evil.md", false).is_err());
        assert!(normalize_rel_path(".obsidian/app.json", false).is_err());
        assert_eq!(
            normalize_rel_path(".obsidian/app.json", true).unwrap(),
            ".obsidian/app.json"
        );
        assert!(normalize_rel_path("C:/Windows/evil.md", false).is_err());
    }

    #[test]
    fn validates_new_paths() {
        assert_eq!(
            validate_new_path("Hukuk/Anayasa Hukuku.md").unwrap(),
            "Hukuk/Anayasa Hukuku.md"
        );
        assert!(validate_new_path("Hukuk/a:b.md").is_err());
        assert!(validate_new_path("Hukuk/a?.md").is_err());
        assert!(validate_new_path("Hukuk/.hidden.md").is_err());
        assert!(validate_new_path("Hukuk/CON.md").is_err());
        assert!(validate_new_path("Hukuk/trailing.").is_err());
        assert_eq!(
            validate_new_path("Hukuk/İstisna Notu.md").unwrap(),
            "Hukuk/İstisna Notu.md"
        );
    }
}
