use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

use aes_gcm::aead::{Aead, KeyInit};
use aes_gcm::{Aes256Gcm, Nonce};
use anyhow::{bail, Context, Result};
use base64::{engine::general_purpose::STANDARD as BASE64, Engine as _};
use rand::rngs::OsRng;
use rand::RngCore;
use serde::Serialize;

use crate::vault::fs_atomic::atomic_write;

#[derive(Serialize)]
struct Envelope<'a> {
    version: i32,
    payload: &'a str,
}

fn ensure_root(root: &str) -> Result<PathBuf> {
    if root.trim().is_empty() {
        bail!("No vault is open");
    }
    Ok(PathBuf::from(root))
}

fn key_path(root: &Path) -> PathBuf {
    root.join(".locus").join("secrets.key")
}

fn data_path(root: &Path) -> PathBuf {
    root.join(".locus").join("secrets.enc")
}

fn random_bytes<const N: usize>() -> [u8; N] {
    let mut out = [0u8; N];
    OsRng.fill_bytes(&mut out);
    out
}

fn load_or_create_key(root: &Path) -> Result<[u8; 32]> {
    let path = key_path(root);
    if path.is_file() {
        if let Ok(raw) = fs::read_to_string(&path) {
            if let Ok(decoded) = BASE64.decode(raw.trim()) {
                if decoded.len() == 32 {
                    let mut key = [0u8; 32];
                    key.copy_from_slice(&decoded);
                    return Ok(key);
                }
            }
        }
    }
    let key = random_bytes::<32>();
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let encoded = BASE64.encode(key);
    atomic_write(&path, encoded.as_bytes())?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = fs::set_permissions(&path, fs::Permissions::from_mode(0o600));
    }
    Ok(key)
}

fn encrypt(plaintext: &str, key: &[u8; 32]) -> Result<String> {
    let nonce = random_bytes::<12>();
    let cipher = Aes256Gcm::new_from_slice(key).map_err(|_| anyhow::anyhow!("invalid key"))?;
    let ciphertext = cipher
        .encrypt(Nonce::from_slice(&nonce), plaintext.as_bytes())
        .map_err(|_| anyhow::anyhow!("encryption failed"))?;
    let mut payload = Vec::with_capacity(nonce.len() + ciphertext.len());
    payload.extend_from_slice(&nonce);
    payload.extend_from_slice(&ciphertext);
    Ok(BASE64.encode(payload))
}

fn decrypt(encoded: &str, key: &[u8; 32]) -> Result<String> {
    let raw = BASE64.decode(encoded).context("invalid base64")?;
    if raw.len() < 12 + 16 {
        bail!("Invalid encrypted secret payload");
    }
    let (nonce, ciphertext) = raw.split_at(12);
    let cipher = Aes256Gcm::new_from_slice(key).map_err(|_| anyhow::anyhow!("invalid key"))?;
    let plain = cipher
        .decrypt(Nonce::from_slice(nonce), ciphertext)
        .map_err(|_| anyhow::anyhow!("decryption failed"))?;
    String::from_utf8(plain).context("invalid utf-8")
}

fn read_map(root: &Path) -> BTreeMap<String, String> {
    let path = data_path(root);
    if !path.is_file() {
        return BTreeMap::new();
    }
    let inner = || -> Result<BTreeMap<String, String>> {
        let key = load_or_create_key(root)?;
        let raw = fs::read_to_string(&path)?;
        let envelope: serde_json::Value = serde_json::from_str(&raw)?;
        let Some(object) = envelope.as_object() else {
            return Ok(BTreeMap::new());
        };
        if object.get("version").and_then(|v| v.as_i64()) != Some(1) {
            return Ok(BTreeMap::new());
        }
        let Some(payload) = object.get("payload").and_then(|v| v.as_str()) else {
            return Ok(BTreeMap::new());
        };
        let decoded = decrypt(payload, &key)?;
        let data: serde_json::Value = serde_json::from_str(&decoded)?;
        let Some(data_obj) = data.as_object() else {
            return Ok(BTreeMap::new());
        };
        let mut out = BTreeMap::new();
        for (k, v) in data_obj {
            if let Some(value) = v.as_str() {
                out.insert(k.clone(), value.to_string());
            }
        }
        Ok(out)
    };
    inner().unwrap_or_default()
}

fn write_map(root: &Path, values: &BTreeMap<String, String>) -> Result<()> {
    let key = load_or_create_key(root)?;
    let json = serde_json::to_string(values)?;
    let encoded = encrypt(&json, &key)?;
    let envelope = serde_json::to_string_pretty(&Envelope {
        version: 1,
        payload: &encoded,
    })?;
    atomic_write(&data_path(root), format!("{envelope}\n").as_bytes())
}

pub fn read(root: &str, key: &str) -> Result<Option<String>> {
    let root = ensure_root(root)?;
    Ok(read_map(&root).get(key).cloned())
}

pub fn write(root: &str, key: &str, value: &str) -> Result<()> {
    let root = ensure_root(root)?;
    let mut map = read_map(&root);
    map.insert(key.to_string(), value.to_string());
    write_map(&root, &map)
}

pub fn delete(root: &str, key: &str) -> Result<()> {
    let root = ensure_root(root)?;
    let mut map = read_map(&root);
    if map.remove(key).is_none() {
        return Ok(());
    }
    write_map(&root, &map)
}

pub fn keys(root: &str) -> Result<Vec<String>> {
    let root = ensure_root(root)?;
    Ok(read_map(&root).into_keys().collect())
}

pub fn clear(root: &str) -> Result<()> {
    let root = ensure_root(root)?;
    let path = data_path(&root);
    match fs::remove_file(path) {
        Ok(()) => Ok(()),
        Err(err) if err.kind() == std::io::ErrorKind::NotFound => Ok(()),
        Err(err) => Err(err.into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn encrypts_updates_and_deletes_secrets() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().to_string_lossy().to_string();
        assert_eq!(read(&root, "rss.token").unwrap(), None);
        assert!(keys(&root).unwrap().is_empty());

        write(&root, "rss.token", "super-secret-token-123").unwrap();
        write(&root, "calibre.key", "another-secret").unwrap();
        assert_eq!(
            read(&root, "rss.token").unwrap().as_deref(),
            Some("super-secret-token-123")
        );
        assert_eq!(
            read(&root, "calibre.key").unwrap().as_deref(),
            Some("another-secret")
        );
        assert_eq!(
            keys(&root).unwrap(),
            vec!["calibre.key".to_string(), "rss.token".to_string()]
        );

        let raw = fs::read_to_string(data_path(dir.path())).unwrap();
        assert!(!raw.contains("super-secret-token-123"));
        assert!(!raw.contains("another-secret"));
        assert!(key_path(dir.path()).is_file());
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let mode = fs::metadata(key_path(dir.path()))
                .unwrap()
                .permissions()
                .mode();
            assert_eq!(mode & 0o777, 0o600);
        }

        delete(&root, "calibre.key").unwrap();
        assert_eq!(read(&root, "calibre.key").unwrap(), None);
        assert_eq!(
            read(&root, "rss.token").unwrap().as_deref(),
            Some("super-secret-token-123")
        );
        clear(&root).unwrap();
        assert!(keys(&root).unwrap().is_empty());
    }
}
