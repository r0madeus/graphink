# Update signing

Every Locus release publishes `SHA256SUMS.txt` together with its detached
Minisign signature `SHA256SUMS.txt.minisig`. The in-app updater verifies that
signature against the public key compiled into `rust/src/update.rs`
(`UPDATE_PUBLIC_KEY`) before it trusts any checksum or downloads an installer.
A compromised GitHub account alone therefore cannot ship an update this app
would install.

The signing algorithm is Ed25519 in Minisign's pre-hashed mode (the default of
`minisign -S` with an Ed25519 key). Legacy (unhashed) signatures are rejected.

## Keys

- **Public key** (also the `-P` value in `.github/workflows/release.yml` and
  the `UPDATE_PUBLIC_KEY` constant in `rust/src/update.rs`):

  ```
  RWSSQ1EXc/zeZEI22d1sh0XbgPelGAfYDNwMNRu9YlKHNHEzPTzsgV/D
  ```

- **Secret key**: `MINISIGN_SECRET_KEY` repository secret in
  `r0madeus/locus` (the full text of `locus-update.key`, including its comment
  line). It was generated once, offline, with Minisign 2.0.1:

  ```sh
  minisign -G -E -W -p locus-update.pub -s locus-update.key
  ```

  Keep a copy somewhere safe outside GitHub (Bitwarden) together with the
  Android release keystore and passwords. Do not commit the `.key` file, paste
  it into issues or store it in the vault. If it is lost, rotate (below).

The release workflow fails when the secret is missing; an unsigned release is
never published.

## Manual verification

```sh
# Minisign 2.0.1 (the release workflow uses this exact version)
minisign -Vm SHA256SUMS.txt -P 'RWSSQ1EXc/zeZEI22d1sh0XbgPelGAfYDNwMNRu9YlKHNHEzPTzsgV/D'
sha256sum -c SHA256SUMS.txt
```

## How the in-app updater uses it

- Only assets under `https://github.com/r0madeus/locus/releases/download/`
  are accepted.
- `SHA256SUMS.txt` and `SHA256SUMS.txt.minisig` are fetched first; the
  signature is verified against the compiled-in key before the asset is
  downloaded.
- The downloaded asset must match the SHA-256 entry in the signed list, then:
  - **Windows:** `Locus-*-windows-x64-setup.exe` is launched and the app exits.
  - **Android:** the release-signed APK is handed to the system installer.
  - **Linux AppImage:** releases ship a `Locus-*-linux-x64.AppImage`; the
    in-app updater selects it, verifies the signed `SHA256SUMS.txt`, stages the
    new image next to the running file and atomically swaps it on relaunch.
  - **Linux Flatpak:** releases also ship a `Locus-*-linux-x64.flatpak` bundle.
    Inside Flatpak (`FLATPAK_ID` or `/.flatpak-info`) update checks, downloads
    and installation are disabled explicitly and the update dialog points to
    Flathub. Flatpak installs are updated by Flathub (or by reinstalling a
    newer `.flatpak` bundle).

## Rotating the key

1. Generate a new pair with the command above.
2. Replace `UPDATE_PUBLIC_KEY` in `rust/src/update.rs` and the `-P` value in
   `.github/workflows/release.yml` with the new public key.
3. Update `MINISIGN_SECRET_KEY` in the repository secrets.
4. Ship a release; copies still carrying the old public key will not install
   releases signed with the new key, so users update to this version first.
   Update `docs/UPDATE-SIGNING.md` with the new public key.
