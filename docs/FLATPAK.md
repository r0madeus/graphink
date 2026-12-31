# Flatpak packaging

Locus is packaged as `io.github.r0madeus.Locus`. The Flatpak metadata lives in
[`linux/packaging/flatpak/`](../linux/packaging/flatpak/):

- `flatpak-flutter.yml` — source manifest template (hand-edited when metadata,
  permissions or build commands change).
- `foreign.json` — native dependency sources not covered by `pubspec.lock`:
  the Rust core (`cargo_locks`, Cargokit build tool), the two PDFium downloads
  (`pdfium_dart` build hook and `printing` 6.x) and the Cargokit offline patch.
- `generated/` — outputs of `flatpak-flutter` (Flutter SDK module, Rustup
  module, pub/cargo offline sources, patches).
- `io.github.r0madeus.Locus.yml` — generated offline manifest used by release
  automation and Flathub.
- `io.github.r0madeus.Locus.desktop`, `.metainfo.xml`, `.png` — desktop entry,
  AppStream metadata and icon installed into the app.
- `flathub.json` — limits Flathub builds to x86_64 for now.

## Regenerating the manifest

The generated files are committed. Regenerate after changing `pubspec.lock`,
`rust/Cargo.lock`, the Flutter version in `rust-toolchain.toml` /
`pubspec.yaml`, or the app's Flatpak permissions:

```bash
# One-time: flatpak-flutter (requirements: packaging, PyYAML, tomlkit)
python3 -m venv /tmp/flatpak-flutter-venv
/tmp/flatpak-flutter-venv/bin/pip install packaging==25.0 PyYAML==6.0.3 tomlkit==0.13.3
git clone --depth 1 https://github.com/TheAppgineer/flatpak-flutter /tmp/flatpak-flutter

cd linux/packaging/flatpak
/tmp/flatpak-flutter-venv/bin/python /tmp/flatpak-flutter/flatpak-flutter.py flatpak-flutter.yml
```

Set the upstream `tag:` in `flatpak-flutter.yml` to the release tag (or the
commit being worked on) before regenerating. The generator rewrites the app
source with both `tag` and `commit`; keep the pinned `commit` and remove the
`tag` line in `io.github.r0madeus.Locus.yml` if the linter complains.

When `pdfium_dart` or `printing` is upgraded in `pubspec.lock`, update the
matching `chromium%2F<release>` archive URLs and SHA-256 digests in
`foreign.json` (for `pdfium_dart`, the release and hash are pinned in
`~/.pub-cache/hosted/pub.dev/pdfium_dart-<version>/lib/src/pdfium_archive_integrity.dart`).

## Local build

```bash
flatpak install -y flathub org.flatpak.Builder
flatpak remote-add --if-not-exists --user flathub https://dl.flathub.org/repo/flathub.flatpakrepo
cd linux/packaging/flatpak
flatpak run org.flatpak.Builder --force-clean --sandbox --user --install \
  --install-deps-from=flathub --ccache \
  --repo="$HOME/.cache/locus-flatpak/repo" \
  "$HOME/.cache/locus-flatpak/build" \
  io.github.r0madeus.Locus.yml
flatpak run io.github.r0madeus.Locus
```

The manifest is offline: all Dart/Cargo/Flutter SDK/PDFium sources are pinned
in `generated/`. If a build fails because a package tries to download
something, follow the `flatpak-flutter` troubleshooting flow (temporary
`--share=network` and `flutter build linux --release` without `--no-pub`) and
add the missing source to `foreign.json` or the manifest.

Lint checks used by Flathub:

```bash
flatpak run --command=flatpak-builder-lint org.flatpak.Builder manifest io.github.r0madeus.Locus.yml
flatpak run --command=flatpak-builder-lint org.flatpak.Builder appstream io.github.r0madeus.Locus.metainfo.xml
```

## GitHub releases

`.github/workflows/release.yml` builds
`Locus-<version>-linux-x64.flatpak` on a GitHub tag/dispatch. It copies the
committed manifest with `tool/prepare_flatpak_release_manifest.py`, replacing
the app source commit with the release commit, builds the bundle using
`flatpak/flatpak-github-actions`, and uploads it with the signed
`SHA256SUMS.txt`. The same workflow also builds the portable
`Locus-<version>-linux-x64.AppImage` with `tool/build_appimage.sh`; AppImage
keeps signed in-app updates, while Flatpak relies on Flathub or reinstalling a
newer bundle.

Flatpak does not self-update from an in-app downloader; users update through
Flathub or by installing the newer `.flatpak` bundle.

## Flathub submission

1. Push the repository so the pinned commit in `io.github.r0madeus.Locus.yml`
   exists on GitHub.
2. Fork `flathub/flathub` with **Copy the master branch only** unchecked.
3. Branch from `new-pr`, add `io.github.r0madeus.Locus.yml`, `flathub.json`
   and the `generated/` directory next to it.
4. Open the PR against `new-pr` titled `Add io.github.r0madeus.Locus`.
   In the description explain permissions:
   - `--filesystem=home`: the vault is an arbitrary local Markdown folder
     watched and edited directly by the Rust core.
   - `--share=network`: RSS reader, plugin catalog/plugin HTTP.
   - `--socket=pulseaudio`: voice recording and media playback through the
     runtime's PipeWire/FFmpeg tools.
   - `--socket=cups`: printing/export through the GTK print dialog.
   - `--talk-name=org.freedesktop.Notifications`: task reminders via the
     runtime's `notify-send`.

   The org.freedesktop.Platform 26.08 runtime provides `ffmpeg`, `ffprobe`,
   `ffplay`, `pw-record`, `pw-play`, `notify-send` and the portal-aware
   `xdg-open`. PDF rendering/text extraction uses the bundled PDFium engine
   (`pdfrx`) on Linux instead of host poppler tools; poppler CLI remains only
   as a fallback outside Flatpak. The in-app GitHub updater is disabled when
   `FLATPAK_ID` or `/.flatpak-info` is present; the update dialog points to
   Flathub instead.
5. Reply `bot, build` if the bot has not started a build, address review
   comments, and ask for `io.github.r0madeus.Locus` verification through the
   Flathub developer portal (GitHub login for the `io.github.r0madeus` ID).

   **Flathub Generative AI policy (read before submitting):** Flathub requires
   disclosure of AI-generated/AI-assisted application code, documentation and
   packaging, and states that Flathub manifests must not contain AI-generated
   or AI-assisted content. Submission PRs, their commit messages, descriptions
   and review replies must be written and opened by a human, not by an AI
   agent. The manifest/metainfo in this repository were prepared with AI
   assistance: a human maintainer must review/rewrite the submitted manifest
   and metadata, and write the disclosure and PR text personally.
6. After acceptance, updates go through the `flathub/io.github.r0madeus.Locus`
   repository; the generated manifest in this repo is still the source of
   truth for regenerating offline sources.
