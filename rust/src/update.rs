//! Release-update signature verification.
//!
//! `SHA256SUMS.txt` is signed by the release workflow with a Minisign Ed25519
//! key. The public key is compiled into the app, so a compromised download or
//! unsigned checksum list is rejected before any update is installed.
//! See `docs/UPDATE-SIGNING.md` for key management and rotation.

use anyhow::{anyhow, Result};

/// Minisign public key used to verify `SHA256SUMS.txt.minisig`.
pub const UPDATE_PUBLIC_KEY: &str = "RWSSQ1EXc/zeZEI22d1sh0XbgPelGAfYDNwMNRu9YlKHNHEzPTzsgV/D";

/// Verifies the detached Minisign signature of [list] against [public_key] and
/// returns the verified checksum list text. Only pre-hashed Ed25519
/// signatures are accepted (`allow_legacy = false`).
pub fn verify_checksum_list_with_key(
    list: &[u8],
    signature: &str,
    public_key: &str,
) -> Result<String> {
    let key = minisign_verify::PublicKey::from_base64(public_key.trim())
        .map_err(|_| anyhow!("The built-in update public key is invalid."))?;
    let sig = minisign_verify::Signature::decode(signature)
        .map_err(|_| anyhow!("The update signature could not be decoded."))?;
    key.verify(list, &sig, false)
        .map_err(|_| anyhow!("The update signature is invalid. Refusing the update."))?;
    String::from_utf8(list.to_vec())
        .map_err(|_| anyhow!("The update signature is invalid. Refusing the update."))
}

/// Verifies a `SHA256SUMS.txt` payload against the compiled-in Locus update key.
pub fn verify_checksum_list(list: &[u8], signature: &str) -> Result<String> {
    verify_checksum_list_with_key(list, signature, UPDATE_PUBLIC_KEY)
}

/// Returns the SHA-256 listed for [name] in a `sha256sum`-style list.
pub fn checksum_for(list: &str, name: &str) -> Option<String> {
    list.lines().find_map(|line| {
        let mut parts = line.split_whitespace();
        let hash = parts.next()?;
        let file = parts.next()?.trim_start_matches('*');
        (file == name && hash.len() == 64 && hash.bytes().all(|b| b.is_ascii_hexdigit()))
            .then(|| hash.to_ascii_lowercase())
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    const SAMPLE_SUMS: &str = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef  Locus-0.12.0-linux-x64.tar.gz\n";
    const SAMPLE_SIGNATURE: &str = "untrusted comment: signature from minisign secret key\nRUSSQ1EXc/zeZFeWQFg43ODnowbbMbYz3xuAI4BTIpb6giY33NmHlDVF+tL5LnbA7ak5cyKiRVfmIVy+sMJSGm7/Zu6JpXsDUwE=\ntrusted comment: timestamp:1798480454\tfile:test_sums.txt\thashed\nJjj0ZsUND4TFjp9eEh1qew1BsjWyFrX1iDc45ZpC0eYRasSSFD9Ehbxa5jqcZ3+RBV5G9xc04CnICpUX/119AA==\n";

    #[test]
    fn verifies_valid_minisign_signature() {
        let verified = verify_checksum_list(SAMPLE_SUMS.as_bytes(), SAMPLE_SIGNATURE).unwrap();
        assert_eq!(verified, SAMPLE_SUMS);
        assert_eq!(
            checksum_for(&verified, "Locus-0.12.0-linux-x64.tar.gz").as_deref(),
            Some("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef")
        );
        assert!(checksum_for(&verified, "missing.tar.gz").is_none());
    }

    #[test]
    fn rejects_tampered_or_malformed_signature_inputs() {
        let tampered = SAMPLE_SUMS.replace("0123456789abcdef", "fedcba9876543210");
        assert!(verify_checksum_list(tampered.as_bytes(), SAMPLE_SIGNATURE).is_err());
        assert!(verify_checksum_list(SAMPLE_SUMS.as_bytes(), "not a signature").is_err());
        assert!(verify_checksum_list(SAMPLE_SUMS.as_bytes(), "").is_err());
        assert!(
            verify_checksum_list_with_key(SAMPLE_SUMS.as_bytes(), SAMPLE_SIGNATURE, "invalid")
                .is_err()
        );
    }
}
