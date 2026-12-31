<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/icon/locus_wordmark_dark.svg" />
    <img src="assets/icon/locus_wordmark_light.svg" alt="Locus" width="300" />
  </picture>
</p>

# Locus

> Previously known as Graphink — renamed in v0.12.0.

A cross-platform, local-first concept graph lens for Markdown vaults built with pure **Flutter + Dart**.

## Core Principles

- **Obsidian-compatible Markdown source of truth:** Open any local folder of `.md` notes with zero lock-in. Standard `[[Note]]`, `[[Note|Alias]]`, `[[Note#Heading]]` wikilinks and relative `[Label](Note.md)` Markdown links work out of the box, `.obsidian/` and `.obsidian/app.json` (`userIgnoreFilters`) are respected, `aliases` resolve automatically, and external edits sync incrementally without resetting your view.
- **Typed, directed relations:** Express semantic relationships natively using Obsidian top-level YAML Properties (`basis: ["[[Constitution]]"]`), nested `relations:`/`iliskiler:`, or Dataview-compatible inline fields (`exception:: [[Concept]] — condition`). Links resolve to file stems so Obsidian never sees broken links.
- **Folder & tag slicing:** Scope the graph to any subfolder, hide noisy directories (`Templates/`, `Archive/`) per vault, slice by hierarchical `#parent/child` tags, and switch quickly between recent vaults.
- **Two focused views:**
  - **Network:** Force-directed overview with relation-type filters and zero idle CPU once settled.
  - **Context Lens:** Deterministic layered focus mode placing upper concepts above, sub-concepts below, basis/cause on the left, and exceptions/contrasts on the right.
- **Active Recall (Occlusion):** Hide concept labels, relation labels, or both with one click and reveal on inspection.
- **Sharp-Contrast Instrument UI (Monochrome + REC):** `#09090B` graphite canvas, `#FAFAFA` primary ink, `#E5484D` REC signal for focus/exceptions/contrasts, `1px` borders, `2–4px` radii, embedded `Plus Jakarta Sans` + `JetBrains Mono` fonts, zero decorative shadows.
- **Scales cleanly:** Barnes-Hut quadtree force layout ($O(N \log N)$ above 64 nodes) with viewport culling and automatic last-vault restore.

## Keyboard Shortcuts

- `Ctrl/Cmd+K` — Focus concept search
- `Ctrl/Cmd+N` — Create new concept note
- `Ctrl/Cmd+S` — Save note while editing
- `F` — Fit graph to viewport
- `R` — Cycle Recall (Occlusion) mode
- `Space` — Toggle Network / Context Lens
- `Esc` — Exit edit mode, clear search, or deselect

## Install on Linux (Flatpak or AppImage)

GitHub releases ship both a single-file Flatpak bundle and a portable AppImage:

```bash
flatpak install --user ./Locus-<version>-linux-x64.flatpak
flatpak run io.github.r0madeus.Locus
```

```bash
chmod +x ./Locus-<version>-linux-x64.AppImage
./Locus-<version>-linux-x64.AppImage
```

The AppImage supports signed in-app updates from GitHub releases. The Flathub
submission is prepared in `linux/packaging/flatpak/`; once it is accepted, the
app can be installed with:

```bash
flatpak install flathub io.github.r0madeus.Locus
```

Flatpak builds and updates are handled by Flathub, so Locus does not install
updates from inside the Flatpak package. See [`docs/FLATPAK.md`](docs/FLATPAK.md)
for building and regenerating the manifest locally.

## Development

Locus uses **Flutter + Dart** for the UI and a native **Rust core**
(`rust/`, via `flutter_rust_bridge` 2.13.0) for vault storage, watching and
atomic write operations. See `docs/ARCHITECTURE.md` for the layer map and
`docs/benchmarks.md` for performance records.

```bash
flutter pub get
tool/build_core.sh          # builds rust/target/release/librust_lib_locus.so
dart run tool/check_l10n.dart
flutter analyze --no-fatal-infos
flutter test                # needs the native library built above
(cd rust && cargo test && cargo clippy --all-targets -- -D warnings)
flutter run -d linux
flutter build linux --release
```

After changing the Rust FFI surface in `rust/src/api/`, regenerate bindings with
`flutter_rust_bridge_codegen generate` (version pinned to 2.13.0).

Windows, Android and Linux AppImage release updates are signed with Minisign
and verified in-app; Flatpak updates are delivered by Flathub (or by
reinstalling a newer `.flatpak` bundle). See `docs/UPDATE-SIGNING.md` for the
public key, secret handling and rotation.

Backups, restore safety rules, vault health checks and security boundaries are
documented in `docs/DATA-SAFETY.md`.

## Modules & plugins

Core features (graph, files, search, panels, daily notes, templates, bookmarks, editor,
command palette) are toggleable modules registered through the shared
`ModuleRegistry`. Local plugins live in `<vault>/.locus/plugins/<id>/` and run in a
sandboxed QuickJS worker with explicit permission approval; see
[`docs/PLUGIN_API.md`](docs/PLUGIN_API.md) and `examples/plugins/`. Architecture is
documented in [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Workspace and editing

Locus 0.5 ships an Obsidian-level workspace: ribbon, tabbed split panes, left/right
sidebars, stacked tabs, pinned sidebar notes, named workspace layouts, unified
`workspace.json` v2 with legacy migration, Live Preview editing via `livemd_flutter`
(Source and Reading modes included), slash commands, `[[note#heading]]` / `[[#^block]]`
autocomplete, inline Properties, callouts/tasks/note embeds/code copy, catalogued settings,
search operators (`content:`, `task:`, `[status:Draft OR Published]`, comparisons),
pinned/recent commands, quick-switcher file actions, page-preview hover cards, and a
phone shell with tab switcher, side drawers and editor toolbar. See
[`docs/UX-PARITY.md`](docs/UX-PARITY.md) for the implemented parity checklist.

## Deep links

Locus accepts `locus://` URIs from the command line, Linux second-instance
forwarding and Android intents:

```bash
locus 'locus://open?file=Hukuk/Anayasa.md'
locus 'locus://search?query=istisna'
locus 'locus://new?title=Yeni%20Not&folder=Hukuk'
```

## License

Locus is free software licensed under the GNU General Public License v3.0
only (`GPL-3.0-only`). See [`LICENSE`](LICENSE).
