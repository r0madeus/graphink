use anyhow::Result;

/// Verifies the detached Minisign signature of `SHA256SUMS.txt` against the
/// compiled-in update public key. Throws when the signature is missing or
/// invalid so no unverified update can be installed.
#[flutter_rust_bridge::frb(sync)]
pub fn verify_update_checksums(checksums: String, signature: String) -> Result<()> {
    crate::update::verify_checksum_list(checksums.as_bytes(), &signature)?;
    Ok(())
}
