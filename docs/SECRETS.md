# Local secret store

`LocalSecretStore` (`lib/core/local_secret_store.dart`) provides encrypted,
per-vault storage for plugin and RSS secrets (API tokens, feed credentials).
The Dart class is a thin facade; encryption, key handling and atomic file I/O
run in the Rust core (`rust/src/security/secret_store.rs`, RustCrypto
`aes-gcm` crate).

- Secrets are stored in `<vault>/.locus/secrets.enc` as AES-256-GCM ciphertext
  (random 12-byte nonce per write). The existing version-1 envelope format is
  unchanged, so files written by earlier versions stay readable.
- The random 256-bit key is stored in `<vault>/.locus/secrets.key` with file
  mode `600` on POSIX systems. Keep the `.locus/` folder out of sync/shared
  folders if you treat secrets as sensitive.
- API: `read(key)`, `write(key, value)`, `delete(key)`, `keys()`, `clear()`.
- This is the local-first fallback described in the backlog; a native OS
  keyring (libsecret/Keychain/Credential Manager) can replace the key file
  later without changing callers.

# Per-note lock

Per-note password locks (`NoteLockService`, `rust/src/security/note_lock.rs`)
use PBKDF2-HMAC-SHA256 (60,000 iterations by default, 1,000–500,000 accepted on
unlock) + AES-256-GCM in the Rust core. PBKDF2 runs on the Rust worker pool so
the Flutter UI isolate never derives keys. The `.md` envelope (`locus_locked`,
`locus_lock_iterations`, `locus_lock_salt`, `locus_lock_nonce`, Base64 payload)
is byte-compatible with earlier Dart/pointycastle locks.
