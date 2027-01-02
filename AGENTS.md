# AGENTS.md — Contributor & AI Agent Guide for Locus

Locus is a local-first, Obsidian-compatible Markdown knowledge workspace (`GPL-3.0-only`).

## Non-Negotiable Invariants
- **Local-first & offline core:** no account, no cloud requirement, no telemetry, no nag popups.
- **Plain Markdown vault:** never silently reformat user notes; all metadata lives under `<vault>/.locus/`.
- **English code & git:** all code, comments, docs, commit messages (Conventional Commits), and release notes are in English. UI strings must live in both `lib/l10n/app_en.arb` and `lib/l10n/app_tr.arb` (zero hardcoded UI text).
- **No personal identity leaks:** public git identity is `r0madeus <r0mad3us@gmail.com>`.

## Repository Map
- `rust/src/` — native Rust core (`vault/`, `index/`, `doc/`, `graph/`, `archive/`, `security/`, `sidecar/`, `spellcheck/`, `feeds/`, `plugin/`, `mcp/`) exposed via `flutter_rust_bridge` (`rust/src/api/`). Do not hand-edit `rust/src/frb_generated.rs` or `lib/core/bridge/generated/`.
- `lib/ui/` — Calm Paper UI (`workspace_shell*.dart`, `note_drawer*.dart`, `settings_*.dart`, `workspace/`, `home/`). Prefer semantic `AppTokens` and `CapsuleSurface` (`docs/CAPSULE.md`); keep 44px touch targets and `reducedMotion` support.
- `lib/state/` — `WorkspaceController` (with selective `ValueListenable` slices) and `WorkspaceSession`.
- `packages/livemd_flutter/` — local MIT fork powering Live Preview.
- `linux/packaging/flatpak/` — offline Flatpak manifest and generated Cargo/pub sources.

## Verification Commands
```bash
dart run tool/check_l10n.dart
python3 tool/check_repo_hygiene.py
(cd rust && cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test)
tool/build_core.sh
flutter analyze --no-fatal-infos
flutter test test/<targeted_test>.dart
```
- **Memory note:** on memory-constrained Linux machines, run targeted `flutter test <file>` suites instead of spawning overlapping full-suite processes.
- **FFI changes:** regenerate bindings with `flutter_rust_bridge_codegen generate` (v2.13.0).
- **Security:** enforce path/symlink containment, atomic writes, ZIP/DOCX size limits, and explicit plugin permissions. Never commit secrets, keystores, or personal vault data.
- **Releases:** use `python3 tool/bump_version.py <X.Y.Z>` and follow `docs/RELEASING.md`. Never force-push a published tag.
