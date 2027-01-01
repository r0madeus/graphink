# Local secret store

`LocalSecretStore` (`lib/core/local_secret_store.dart`) provides encrypted,
per-vault storage for plugin and RSS secrets (API tokens, feed credentials).

- Secrets are stored in `<vault>/.locus/secrets.enc` as AES-256-GCM ciphertext
  (random 12-byte nonce per write).
- The random 256-bit key is stored in `<vault>/.locus/secrets.key` with file
  mode `600` on POSIX systems. Keep the `.locus/` folder out of sync/shared
  folders if you treat secrets as sensitive.
- API: `read(key)`, `write(key, value)`, `delete(key)`, `keys()`, `clear()`.
- This is the local-first fallback described in the backlog; a native OS
  keyring (libsecret/Keychain/Credential Manager) can replace the key file
  later without changing callers.
