# Contributing to Locus

Thanks for your interest. Locus is a local-first Markdown knowledge workspace
built with Flutter/Dart and a Rust core.

All participation in this project is covered by the
[Code of Conduct](CODE_OF_CONDUCT.md). Accessibility barriers are treated as
bugs; see [ACCESSIBILITY.md](ACCESSIBILITY.md) for the current status and how to
report one.

## Reporting bugs

Open an issue using the bug report form. Include:

- Version (shown in Settings → About) and platform (Linux distro/session type, Android version and device)
- Exact steps to reproduce, expected behavior and actual behavior
- Screenshots or logs if relevant
- Whether the bug happens in a fresh sample vault or only in your own vault

For security issues, do not open a public issue — follow [SECURITY.md](SECURITY.md).

## Proposing features

Locus keeps a local-first, Obsidian-compatible scope: plain Markdown files,
no account, no cloud dependency and no telemetry. Open a feature request and
describe the problem before writing code; larger features and plugin API
changes need the maintainer's decision first.

## Pull requests

1. Keep each PR focused and use English for code, comments, commit messages and
   the PR description.
2. Follow the existing architecture: Rust owns vault storage, watching,
   parsing and search; Dart/Flutter renders UI and calls the Rust core through
   `flutter_rust_bridge`; plugins run in the QuickJS sandbox with explicit
   permissions.
3. Add or update tests for behavior changes. UI-heavy changes should include
   a widget or golden test where practical.
4. Regenerate bindings with `flutter_rust_bridge_codegen generate` (2.13.0) when
   changing the Rust FFI surface in `rust/src/api/`.
5. Run the checks before pushing:

```bash
tool/build_core.sh
dart run tool/check_l10n.dart
flutter analyze --no-fatal-infos
flutter test
(cd rust && cargo test && cargo clippy --all-targets -- -D warnings)
```

6. Keep follow-up commits on the same branch/PR while review is open instead
   of opening a new PR for every change. Wait for the maintainer's review
   before merging.

## Licensing

By contributing, you agree that your contributions are licensed under
GPL-3.0-only (the repository's license). Only submit code and assets you have
the right to contribute; third-party assets must have a compatible free
license and their source, author and license must be recorded.
