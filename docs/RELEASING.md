# Releasing Locus

Locus follows strict SemVer (`vMAJOR.MINOR.PATCH` + monotonically increasing `+BUILD` in `pubspec.yaml`).

## Checklist

1. **Bump version in one command:**
   ```bash
   python3 tool/bump_version.py <MAJOR.MINOR.PATCH>
   ```
   This updates `pubspec.yaml`, `rust/Cargo.toml`, `rust/Cargo.lock`, `.github/ISSUE_TEMPLATE/bug_report.yml`, `linux/packaging/flatpak/io.github.r0madeus.Locus.metainfo.xml`, `linux/packaging/flatpak/flatpak-flutter.yml`, and prepends a `CHANGELOG.md` stub.
2. **Write concise English release notes** in `CHANGELOG.md` under the new `## <version>+<build>` heading. The Release workflow extracts this section automatically for GitHub Releases.
3. **Refresh Flatpak offline sources** if `rust/Cargo.lock` or `pubspec.lock` changed (see [`FLATPAK.md`](FLATPAK.md)).
4. **Verify locally:**
   ```bash
   dart run tool/check_l10n.dart
   python3 tool/check_repo_hygiene.py
   (cd rust && cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test)
   flutter analyze --no-fatal-infos
   ```
5. **Push `main` and wait for `Flutter CI` to pass 5/5** (Linux, Windows, Android 16 KB + `lintRelease`, Rust Windows, Flutter Checks).
6. **Create an annotated tag and push:**
   ```bash
   git tag -a v<MAJOR.MINOR.PATCH> -m "Locus v<MAJOR.MINOR.PATCH>"
   git push origin v<MAJOR.MINOR.PATCH>
   ```
   **Never force-push a published tag.** If a release job fails after tagging, fix on `main` and cut a new `PATCH` version.

## Required GitHub Actions Secrets
- `MINISIGN_SECRET_KEY` — signs `SHA256SUMS.txt` (fails closed if missing; see [`UPDATE-SIGNING.md`](UPDATE-SIGNING.md)).
- `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` — permanent Android signing (fails closed if missing; see [`ANDROID_SIGNING.md`](ANDROID_SIGNING.md)).
- Windows builds (`setup.exe` + portable `.zip`) are currently unsigned (no Authenticode certificate) and verified via `SHA256SUMS.txt` + Minisign.
- Build provenance is attested automatically via `actions/attest-build-provenance`.
