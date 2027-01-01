# Security policy

## Supported versions

Only the latest release of Locus receives security fixes. Older releases are
not patched.

## Reporting a vulnerability

Please do not open a public issue, PR or discussion for a security problem.

Report it privately through GitHub's security advisory form:

https://github.com/r0madeus/locus/security/advisories/new

Include, when possible:

- Affected version and platform (Linux or Android)
- A description of the issue and its impact
- Steps to reproduce or a proof of concept
- Any suggested fix

You can expect an acknowledgement within a few days. If the report is valid,
a fix is prepared and a new release is published before the advisory is
disclosed. Credit is given in the advisory unless you prefer otherwise.

## Scope

In scope:

- Vault file handling: path traversal, symlink escapes, attachment and sidecar writes
- Import, backup and restore paths (Notion/ZIP import, vault backup/restore, plugin ZIPs)
- QuickJS plugin sandbox and permission enforcement
- Deep links (`locus://`) and Android intents
- Release artifacts, Minisign update verification and CI workflows
- Markdown/PDF/media parsing and rendering of untrusted vault content

Out of scope:

- Issues that require a compromised device or local attacker with the same user privileges
- Vulnerabilities in Obsidian itself or in third-party plugins the user installed from other sources
- Missing hardening features with no concrete attack path

## What the project already does

- Releases are signed: `SHA256SUMS.txt` is verified against the Minisign public key before an update is installed (`docs/UPDATE-SIGNING.md`).
- Vault paths and symlinks escaping the vault are rejected for reads, writes and plugins.
- Backup restore rejects zip-slip, symlink, encrypted and oversized archive entries.
- Plugins run in a QuickJS sandbox with explicit permission approval, memory limits and per-vault state; plugin HTTP rejects control characters and header injection.
- CI runs format, analyze, lint, localization parity and test checks on every change.
