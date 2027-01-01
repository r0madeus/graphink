use std::sync::OnceLock;

use aes_gcm::aead::{Aead, KeyInit};
use aes_gcm::{Aes256Gcm, Nonce};
use anyhow::{bail, Result};
use base64::{engine::general_purpose::STANDARD as BASE64, Engine as _};
use pbkdf2::pbkdf2_hmac;
use rand::rngs::OsRng;
use rand::RngCore;
use regex::Regex;
use sha2::Sha256;

pub const LOCKED_FLAG: &str = "locus_locked";
pub const DEFAULT_ITERATIONS: u32 = 60_000;
const VERSION: u32 = 1;
const MIN_ITERATIONS: u32 = 1_000;
const MAX_ITERATIONS: u32 = 500_000;

fn frontmatter_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(?s)^---\r?\n([\s\S]*?)\r?\n(?:---|\.\.\.)(?:\r?\n|$)").unwrap())
}

/// Returns the frontmatter block and the byte offset where the body starts.
pub fn frontmatter_parts(raw_content: &str) -> Option<(&str, usize)> {
    let caps = frontmatter_regex().captures(raw_content)?;
    let fm = caps.get(1).map(|m| m.as_str()).unwrap_or("");
    let end = caps.get(0).map(|m| m.end()).unwrap_or(0);
    Some((fm, end))
}

/// Mirrors Dart's `NoteLockService.isLocked` frontmatter flag check.
pub fn is_locked(raw_content: &str) -> bool {
    let Some((fm, _)) = frontmatter_parts(raw_content) else {
        return false;
    };
    for line in fm.lines() {
        let Some((key, value)) = line.split_once(':') else {
            continue;
        };
        if key.trim().eq_ignore_ascii_case(LOCKED_FLAG) && value.trim().eq_ignore_ascii_case("true")
        {
            return true;
        }
    }
    false
}

fn frontmatter_value(raw_content: &str, key: &str) -> Option<String> {
    let (fm, _) = frontmatter_parts(raw_content)?;
    for line in fm.lines() {
        let Some((line_key, value)) = line.split_once(':') else {
            continue;
        };
        if line_key.trim().eq_ignore_ascii_case(key) {
            return Some(value.trim().to_string());
        }
    }
    None
}

fn extract_payload(raw_content: &str) -> String {
    let body = match frontmatter_parts(raw_content) {
        Some((_, end)) => &raw_content[end..],
        None => raw_content,
    };
    let mut out = String::new();
    for line in body.split('\n') {
        let trimmed = line.trim();
        if trimmed.is_empty() || trimmed.starts_with("<!--") {
            continue;
        }
        out.push_str(trimmed);
    }
    out
}

fn derive_key(password: &str, salt: &[u8], iterations: u32) -> [u8; 32] {
    let mut key = [0u8; 32];
    pbkdf2_hmac::<Sha256>(password.as_bytes(), salt, iterations, &mut key);
    key
}

pub fn lock_note(raw_content: &str, password: &str, iterations: Option<u32>) -> Result<String> {
    if password.is_empty() {
        bail!("empty_password");
    }
    if is_locked(raw_content) {
        return Ok(raw_content.to_string());
    }
    let iterations = iterations.unwrap_or(DEFAULT_ITERATIONS);
    let mut salt = [0u8; 16];
    let mut nonce = [0u8; 12];
    OsRng.fill_bytes(&mut salt);
    OsRng.fill_bytes(&mut nonce);
    let key = derive_key(password, &salt, iterations);
    let cipher = Aes256Gcm::new_from_slice(&key).map_err(|_| anyhow::anyhow!("corrupt"))?;
    let ciphertext = cipher
        .encrypt(Nonce::from_slice(&nonce), raw_content.as_bytes())
        .map_err(|_| anyhow::anyhow!("corrupt"))?;
    Ok(format!(
        "---\n{LOCKED_FLAG}: true\nlocus_lock_version: {VERSION}\nlocus_lock_kdf: pbkdf2-sha256\nlocus_lock_iterations: {iterations}\nlocus_lock_salt: {salt_b64}\nlocus_lock_nonce: {nonce_b64}\n---\n<!-- locus-locked: encrypted note payload -->\n{payload}\n",
        salt_b64 = BASE64.encode(salt),
        nonce_b64 = BASE64.encode(nonce),
        payload = BASE64.encode(ciphertext),
    ))
}

pub fn unlock_note(locked_content: &str, password: &str) -> Result<String> {
    if !is_locked(locked_content) {
        bail!("not_locked");
    }
    let iterations = frontmatter_value(locked_content, "locus_lock_iterations")
        .and_then(|v| v.parse::<u32>().ok());
    let Some(iterations) = iterations else {
        bail!("corrupt");
    };
    if !(MIN_ITERATIONS..=MAX_ITERATIONS).contains(&iterations) {
        bail!("corrupt");
    }
    let Some(salt_b64) = frontmatter_value(locked_content, "locus_lock_salt") else {
        bail!("corrupt");
    };
    let Some(nonce_b64) = frontmatter_value(locked_content, "locus_lock_nonce") else {
        bail!("corrupt");
    };
    let payload_b64 = extract_payload(locked_content);
    let salt = BASE64
        .decode(salt_b64)
        .map_err(|_| anyhow::anyhow!("corrupt"))?;
    let nonce = BASE64
        .decode(nonce_b64)
        .map_err(|_| anyhow::anyhow!("corrupt"))?;
    let ciphertext = BASE64
        .decode(payload_b64)
        .map_err(|_| anyhow::anyhow!("corrupt"))?;
    if salt.len() < 8 || nonce.len() != 12 || ciphertext.len() < 16 {
        bail!("corrupt");
    }
    let key = derive_key(password, &salt, iterations);
    let cipher = Aes256Gcm::new_from_slice(&key).map_err(|_| anyhow::anyhow!("corrupt"))?;
    let plain = cipher
        .decrypt(Nonce::from_slice(&nonce), ciphertext.as_ref())
        .map_err(|_| anyhow::anyhow!("wrong_password"))?;
    String::from_utf8(plain).map_err(|_| anyhow::anyhow!("wrong_password"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn round_trips_envelope_and_rejects_wrong_password() {
        let original = "---\ntitle: Özel Günlük\n---\n# Gizli\n\nTürkçe içerik: ğüşıöç.\n";
        let locked = lock_note(original, "çok-gizli", Some(2000)).unwrap();
        assert!(is_locked(&locked));
        assert!(locked.contains("locus_locked: true"));
        assert!(!locked.contains("Gizli"));
        assert_eq!(unlock_note(&locked, "çok-gizli").unwrap(), original);
        assert_eq!(
            unlock_note(&locked, "yanlis").unwrap_err().to_string(),
            "wrong_password"
        );
        assert_eq!(
            lock_note("x", "", None).unwrap_err().to_string(),
            "empty_password"
        );
        assert_eq!(lock_note(&locked, "x", None).unwrap(), locked);
    }

    #[test]
    fn rejects_corrupt_envelopes() {
        let bad = "---\nlocus_locked: true\nlocus_lock_iterations: 999999999\nlocus_lock_salt: AAAAAAAAAAAAAAAAAAAAAA==\nlocus_lock_nonce: AAAAAAAAAAAAAAAA\n---\nAAAA\n";
        assert_eq!(unlock_note(bad, "pw").unwrap_err().to_string(), "corrupt");
        assert_eq!(
            unlock_note("plain", "pw").unwrap_err().to_string(),
            "not_locked"
        );
    }
}
