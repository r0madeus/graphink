use std::fs;
use std::path::{Path, PathBuf};

fn hex_value(byte: u8) -> Option<u8> {
    match byte {
        b'0'..=b'9' => Some(byte - b'0'),
        b'a'..=b'f' => Some(byte - b'a' + 10),
        b'A'..=b'F' => Some(byte - b'A' + 10),
        _ => None,
    }
}

fn percent_decode(input: &str) -> Option<String> {
    let bytes = input.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut index = 0;
    while index < bytes.len() {
        if bytes[index] == b'%' {
            if index + 2 >= bytes.len() {
                return None;
            }
            let high = hex_value(bytes[index + 1])?;
            let low = hex_value(bytes[index + 2])?;
            out.push((high << 4) | low);
            index += 3;
        } else {
            out.push(bytes[index]);
            index += 1;
        }
    }
    String::from_utf8(out).ok()
}

fn resolve_candidate(candidate: &Path, canonical_root: &Path) -> Option<String> {
    if !candidate.is_file() {
        return None;
    }
    let canonical = fs::canonicalize(candidate).ok()?;
    if canonical.starts_with(canonical_root) {
        Some(canonical.to_string_lossy().into_owned())
    } else {
        None
    }
}

/// Resolves a wikilink/Markdown embed target to a real file inside the vault,
/// reusing the same containment rule (symlink-aware) for HTML and PDF exports.
pub fn resolve_vault_export_file(vault_root: &str, raw_target: &str) -> Option<String> {
    let mut target = raw_target.trim().to_string();
    target = target
        .split('|')
        .next()
        .unwrap_or(target.as_str())
        .trim()
        .to_string();
    target = target
        .split('#')
        .next()
        .unwrap_or(target.as_str())
        .trim()
        .to_string();
    if target.is_empty() {
        return None;
    }
    if target.starts_with('<') && target.ends_with('>') && target.len() >= 2 {
        target = target[1..target.len() - 1].trim().to_string();
    }
    let cleaned = percent_decode(&target).unwrap_or(target);
    let root_trimmed = vault_root.trim();
    if root_trimmed.is_empty() {
        return None;
    }
    let canonical_root = fs::canonicalize(root_trimmed).ok()?;
    let cleaned_path = Path::new(&cleaned);
    if cleaned_path.is_absolute() {
        return resolve_candidate(cleaned_path, &canonical_root);
    }
    let direct: PathBuf = Path::new(root_trimmed).join(cleaned_path);
    if let Some(found) = resolve_candidate(&direct, &canonical_root) {
        return Some(found);
    }
    let base = cleaned_path.file_name()?;
    let attachment = Path::new(root_trimmed).join("attachments").join(base);
    resolve_candidate(&attachment, &canonical_root)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn resolves_inside_vault_and_blocks_symlink_escape() {
        let dir = tempfile::tempdir().unwrap();
        let vault = dir.path().join("vault");
        fs::create_dir_all(&vault).unwrap();
        fs::write(vault.join("img.png"), b"png").unwrap();
        fs::write(dir.path().join("secret.png"), b"secret").unwrap();
        assert_eq!(
            resolve_vault_export_file(vault.to_str().unwrap(), "img.png").as_deref(),
            Some(
                fs::canonicalize(vault.join("img.png"))
                    .unwrap()
                    .to_str()
                    .unwrap()
            )
        );
        #[cfg(unix)]
        {
            std::os::unix::fs::symlink(dir.path().join("secret.png"), vault.join("link.png"))
                .unwrap();
            assert_eq!(
                resolve_vault_export_file(vault.to_str().unwrap(), "link.png"),
                None
            );
        }
        assert_eq!(
            resolve_vault_export_file(vault.to_str().unwrap(), "../secret.png"),
            None
        );
        assert_eq!(
            resolve_vault_export_file(vault.to_str().unwrap(), "img%2Epng").as_deref(),
            Some(
                fs::canonicalize(vault.join("img.png"))
                    .unwrap()
                    .to_str()
                    .unwrap()
            )
        );
    }
}
