# Locus Documentation Index

All public technical documentation lives in `docs/` and is validated in CI (`python3 tool/check_repo_hygiene.py`).

## Architecture & Design
- [`ARCHITECTURE.md`](ARCHITECTURE.md) — system layers, Rust/Dart FFI boundary, and subsystems
- [`CAPSULE.md`](CAPSULE.md) — semantic `CapsuleSurface` geometry and adoption rules
- [`UX-PARITY.md`](UX-PARITY.md) — Obsidian UX parity tracker
- [`benchmarks.md`](benchmarks.md) — performance and memory benchmarks

## Features & Subsystems
- [`CALENDAR.md`](CALENDAR.md) — unified Month/Week/Agenda calendar and `.ics` subscriptions
- [`MCP.md`](MCP.md) — local Model Context Protocol bridge, AI access modes, and 27 tools
- [`MERMAID.md`](MERMAID.md) — native Mermaid diagram rendering and export
- [`PLUGIN_API.md`](PLUGIN_API.md) — QuickJS plugin API v2, permissions, and lifecycle
- [`RSS-ICS.md`](RSS-ICS.md) — Rust-backed RSS/Atom/JSON Feed, ICS, and Readability parsing
- [`SPELLCHECK.md`](SPELLCHECK.md) — offline Rust Hunspell (`ferrolex`) spellcheck engine

## Security, Privacy & Data Safety
- [`DATA-SAFETY.md`](DATA-SAFETY.md) — atomic writes, trash, backups, and recovery boundaries
- [`SECRETS.md`](SECRETS.md) — AES-256-GCM per-vault local secret store
- [`../PRIVACY.md`](../PRIVACY.md) — zero-telemetry policy and outbound network table
- [`../SECURITY.md`](../SECURITY.md) — vulnerability reporting and security scope

## Packaging, Signing & Releases
- [`RELEASING.md`](RELEASING.md) — SemVer bump, hygiene gate, tagging, and release checklist
- [`FLATPAK.md`](FLATPAK.md) — offline Flatpak manifest generation, lint, and Flathub notes
- [`UPDATE-SIGNING.md`](UPDATE-SIGNING.md) — Minisign Ed25519 update verification and key rotation
- [`ANDROID_SIGNING.md`](ANDROID_SIGNING.md) — Android keystore setup, 16 KB alignment, and sideload permissions
