pub mod insights;

use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{bail, Result};

use crate::vault::fs_atomic::atomic_write;

fn validate_root(vault_root: &str) -> Result<PathBuf> {
    if vault_root.trim().is_empty() {
        bail!("Vault root is empty");
    }
    Ok(PathBuf::from(vault_root))
}

fn validate_file_name(file_name: &str) -> Result<()> {
    if file_name.is_empty()
        || file_name.starts_with('.')
        || file_name.contains('/')
        || file_name.contains('\\')
        || !file_name
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-'))
    {
        bail!("Invalid sidecar file name: {file_name}");
    }
    Ok(())
}

fn sidecar_path(root: &Path, file_name: &str) -> PathBuf {
    root.join(".locus").join(file_name)
}

pub fn read(vault_root: &str, file_name: &str) -> Result<Option<String>> {
    let root = validate_root(vault_root)?;
    validate_file_name(file_name)?;
    let path = sidecar_path(&root, file_name);
    if !path.is_file() {
        return Ok(None);
    }
    Ok(Some(fs::read_to_string(path)?))
}

pub fn write(vault_root: &str, file_name: &str, content: &str) -> Result<()> {
    let root = validate_root(vault_root)?;
    validate_file_name(file_name)?;
    atomic_write(&sidecar_path(&root, file_name), content.as_bytes())
}

/// Moves `<vault>/.graphink` to `<vault>/.locus` once, leaving both alone if
/// `.locus` already exists.
pub fn migrate_legacy_dir(vault_root: &str) -> Result<bool> {
    if vault_root.trim().is_empty() {
        return Ok(false);
    }
    let root = Path::new(vault_root);
    let legacy = root.join(".graphink");
    let current = root.join(".locus");
    if legacy.is_dir() && !current.exists() {
        fs::rename(&legacy, &current)?;
        return Ok(true);
    }
    Ok(false)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn writes_reads_and_validates_sidecars() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().to_string_lossy().to_string();
        assert_eq!(read(&root, "settings.json").unwrap(), None);
        write(&root, "settings.json", "{\"a\":1}\n").unwrap();
        assert_eq!(
            read(&root, "settings.json").unwrap().as_deref(),
            Some("{\"a\":1}\n")
        );
        write(&root, "settings.json", "{\"a\":2}\n").unwrap();
        assert_eq!(
            read(&root, "settings.json").unwrap().as_deref(),
            Some("{\"a\":2}\n")
        );
        assert!(read(&root, "../escape.json").is_err());
        assert!(read(&root, ".hidden").is_err());
    }

    #[test]
    fn migrates_legacy_sidecar_directory_once() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().to_string_lossy().to_string();
        fs::create_dir_all(dir.path().join(".graphink/themes")).unwrap();
        fs::write(dir.path().join(".graphink/workspace-v2.json"), "{}").unwrap();
        assert!(migrate_legacy_dir(&root).unwrap());
        assert!(dir.path().join(".locus/workspace-v2.json").is_file());
        assert!(!dir.path().join(".graphink").exists());
        fs::create_dir_all(dir.path().join(".graphink")).unwrap();
        fs::write(dir.path().join(".graphink/workspace-v2.json"), "old").unwrap();
        assert!(!migrate_legacy_dir(&root).unwrap());
        assert_eq!(
            fs::read_to_string(dir.path().join(".locus/workspace-v2.json")).unwrap(),
            "{}"
        );
    }
}
