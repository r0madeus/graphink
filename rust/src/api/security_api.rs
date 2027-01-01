use anyhow::Result;

use crate::security::{note_lock, secret_store};

async fn blocking<T, F>(f: F) -> Result<T>
where
    T: Send + 'static,
    F: FnOnce() -> Result<T> + Send + 'static,
{
    flutter_rust_bridge::spawn_blocking_with(f, || unreachable!())
        .await
        .map_err(|err| anyhow::anyhow!("Rust task failed: {err}"))?
}

/// Returns true when the note content carries the locked frontmatter flag.
#[flutter_rust_bridge::frb(sync)]
pub fn is_note_locked(raw_content: String) -> bool {
    note_lock::is_locked(&raw_content)
}

/// Encrypts a note into Locus's per-note lock envelope. PBKDF2 runs on the
/// Rust worker pool so the UI isolate never derives keys.
pub async fn lock_note(
    raw_content: String,
    password: String,
    iterations: Option<u32>,
) -> Result<String> {
    blocking(move || note_lock::lock_note(&raw_content, &password, iterations)).await
}

/// Decrypts a locked note envelope, reporting stable error codes
/// (`not_locked`, `corrupt`, `wrong_password`).
pub async fn unlock_note(locked_content: String, password: String) -> Result<String> {
    blocking(move || note_lock::unlock_note(&locked_content, &password)).await
}

/// Secret files are small (AES-GCM over a token map); sync FFI keeps callers
/// simple without a worker-pool round trip.
#[flutter_rust_bridge::frb(sync)]
pub fn secret_store_read(vault_root: String, key: String) -> Result<Option<String>> {
    secret_store::read(&vault_root, &key)
}

#[flutter_rust_bridge::frb(sync)]
pub fn secret_store_write(vault_root: String, key: String, value: String) -> Result<()> {
    secret_store::write(&vault_root, &key, &value)
}

#[flutter_rust_bridge::frb(sync)]
pub fn secret_store_delete(vault_root: String, key: String) -> Result<()> {
    secret_store::delete(&vault_root, &key)
}

#[flutter_rust_bridge::frb(sync)]
pub fn secret_store_keys(vault_root: String) -> Result<Vec<String>> {
    secret_store::keys(&vault_root)
}

#[flutter_rust_bridge::frb(sync)]
pub fn secret_store_clear(vault_root: String) -> Result<()> {
    secret_store::clear(&vault_root)
}
