# Data safety and backups

Locus keeps the vault as plain Markdown files on disk. This document describes
the built-in safety net and the security boundaries enforced by the core.

## Backups

- **Manage vaults → Back up vault** creates a ZIP archive next to the vault
  (`<vault-name>-backup-YYYYMMDD-HHmmss.zip`). If that parent folder is not
  writable, the app falls back to `Documents/Locus Backups/` (desktop) or the
  app documents directory (Android).
- Backups include notes, attachments, `.locus/` sidecars (workspace, layout,
  themes, plugins, RSS cache, `pdf-annotations.json`), and `.obsidian/`
  compatibility files.
- `.trash/`, `.git/`, `node_modules/`, temporary `*.locus-tmp-*` files and
  symbolic links are skipped (the UI reports how many symlinks were skipped).
- Archives are written atomically (sibling temp file + rename), so an
  interrupted backup never leaves a corrupt `.zip`.

## Restore

- **Restore from backup…** asks for a ZIP archive and always extracts into a
  **brand-new vault folder** (`<backup-name>-restored-YYYYMMDD-HHmmss`), then
  opens it. The currently open vault is never overwritten.
- Extraction is staged in a hidden sibling folder and renamed into place only
  after every entry succeeds; on any error the staging folder is removed.
- Rejected: absolute or `..` paths, backslash paths, symbolic-link entries,
  encrypted entries, unsupported/oversized entries (limits: 100k entries,
  1 GiB single file, 2 GiB total).

## Vault health

**Manage vaults → Check vault health** scans the open vault for:

- broken wiki/Markdown links,
- missing embedded files/images,
- orphan notes (no incoming links),
- empty notes.

Code fences and inline code are ignored when looking for embeds/images.

## Automatic recovery and trash

- Overwriting or deleting a Markdown note saves a recovery snapshot (up to 20
  per path) under the app data directory; restore from the editor's History
  dialog.
- Deleting inside Locus moves files to `<vault>/.trash/` by default (unless
  the user chooses permanent deletion or OS trash in Settings).

## Update security

- Release checksums are Minisign-signed and verified against a compiled-in
  public key before any asset is downloaded; see `docs/UPDATE-SIGNING.md`.
- Only `https://github.com/r0madeus/locus/releases/download/` URLs are
  accepted for update downloads.

## Known boundaries

- Backups are **not encrypted**; store them in an encrypted location if the
  vault contains sensitive material (Bitwarden attachment, encrypted disk,
  etc.).
- Locus does not implement cloud sync or accounts; use Syncthing/Git for
  multi-device sync and make regular backups before large bulk operations.
