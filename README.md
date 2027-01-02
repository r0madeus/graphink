<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/icon/locus_wordmark_dark.svg" />
    <img src="assets/icon/locus_wordmark_light.svg" alt="Locus" width="300" />
  </picture>
</p>

<p align="center">Local-first, Obsidian-compatible knowledge backbone for Markdown vaults.</p>

<p align="center">
  <a href="https://github.com/r0madeus/locus/releases/latest"><img src="https://img.shields.io/github/v/release/r0madeus/locus?label=release&style=flat-square" alt="Latest release" /></a>
  <a href="https://github.com/r0madeus/locus/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/r0madeus/locus/ci.yml?branch=main&label=CI&style=flat-square" alt="CI status" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--only-blue?style=flat-square" alt="GPL-3.0-only" /></a>
</p>

Locus turns a plain folder of Markdown notes into a connected workspace: writing and reading, typed relations and graphs, full-text search, and an extensible module system — all on your own machine. Your vault stays a normal folder of `.md` files; there is no account, no cloud dependency and no telemetry.

Built with **Flutter + Dart** for the UI, a native **Rust core** (`flutter_rust_bridge`) for vault storage, watching, graph/archive/RSS/ICS/spellcheck and search, and **QuickJS** for sandboxed local plugins. Published builds target **Linux desktop (x64)**, **Windows (x64)** and **Android (arm64)**.

**Status:** Beta (see [latest release](https://github.com/r0madeus/locus/releases/latest) and [CHANGELOG.md](CHANGELOG.md)). Interfaces, plugin API and UI may change between minor releases. Backup and recovery details are in [`docs/DATA-SAFETY.md`](docs/DATA-SAFETY.md). See [PRIVACY.md](PRIVACY.md), [CONTRIBUTING.md](CONTRIBUTING.md), [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md), [ACCESSIBILITY.md](ACCESSIBILITY.md) and [SECURITY.md](SECURITY.md) for privacy, contribution and reporting guidelines.

<p align="center">
  <img src="docs/screenshots/desktop-note.png" alt="Locus desktop — reading view with properties, backlinks and local graph" width="760" />
  <img src="docs/screenshots/mobile-note.png" alt="Locus mobile — note view" width="200" />
</p>

## Features

### Notes and writing
- **Obsidian-compatible Markdown:** open any local folder of `.md` notes. Standard `[[Note]]`, `[[Note|Alias]]`, `[[Note#Heading]]`, block refs (`#^block`), note/image embeds, `aliases` and YAML properties work directly on the source; `.obsidian/` settings such as `userIgnoreFilters` are respected.
- **Three view modes:** Live Preview (default, powered by `livemd_flutter`), Source mode and Reading view with callouts, task checkboxes, tables, note embeds, math and copyable code blocks.
- **Mermaid diagrams:** ` ```mermaid ` blocks render natively in Reading and Live Preview with pan/zoom, fullscreen, source toggle, SVG/PNG/Sketch export and HTML/PDF/print embedding; 28 diagram types, no WebView or network ([`docs/MERMAID.md`](docs/MERMAID.md)).
- **Editing assistance:** slash commands, wikilink/alias/heading/block autocomplete, inline Properties panel, find/replace, spellcheck, auto-save, conflict handling, version history and diff. UI available in English and Turkish.
- **Note tools:** random note, split note at cursor/heading, unique `YYYYMMDDHHmm` note creator, `---` slideshow presentation mode, and a right-sidebar footnotes panel with source jumps.
- **Workspace:** ribbon, tabs, split panes, stacked tabs, pinned sidebars, named workspace layouts, drag-and-drop tabs/notes, per-note icons, note statistics and word count.

### Graph and discovery
- **Network view:** force-directed graph with typed relation filters, folder and hierarchical tag slicing, and a Barnes–Hut layout ($O(N \log N)$ above 64 nodes) with viewport culling.
- **Focus (Context Lens) view:** deterministic focus graph that places broader concepts above, narrower ones below, basis/cause on the left and exception/contrast on the right.
- **Typed relations:** semantic links from Obsidian YAML properties (`basis: ["[[Constitution]]"]`, nested `relations:`) or Dataview-style inline fields (`exception:: [[Concept]] — condition`). Relation queries via `Alt+Q`.
- **Active recall (occlusion):** hide node labels, relation labels or both and reveal them on inspection.
- **Local context:** backlinks (including unlinked mentions), outgoing links, outline, tag counts, properties and a per-note local mini graph.

### Search, navigation and tools
- **Rust-powered full-text search** with operators such as `content:`, `task:`, `[key:value]`, comparisons, `OR`, regex and match-case; saved searches, history, embedded ```` ```query ```` blocks and result hover previews.
- **Quick switcher and command palette** with pinned/recent commands, fuzzy matching and file actions.
- **Home dashboard:** heatmap, mini calendar, recent notes, quick capture, tasks, vault health and RSS widgets.
- **Calendar:** full-screen Month / Week / Agenda view merging daily notes, dated tasks (`due::` / `📅`), frontmatter date fields and read-only `.ics` subscriptions; day panel, quick add, drag-to-reschedule, task completion and `.ics` export ([`docs/CALENDAR.md`](docs/CALENDAR.md)).
- **Built-in tools:** daily notes, templates, bookmarks and quick notes; offline English dictionary; RSS reader with OPML import, readability extraction and podcast enclosures; PDF viewer with annotations; image, CSV, DOCX and media viewers; reminders; Sketch and Canvas boards; Notion Markdown/CSV ZIP import; HTML/PDF export.
- **Local secrets:** AES-256-GCM encrypted per-vault secret store for plugin/RSS tokens ([`docs/SECRETS.md`](docs/SECRETS.md)).
- **AI access (MCP):** optional local MCP bridge with per-client approval, reader/proposer/writer modes, edit proposals with diff approval, audit log and undo; off by default ([`docs/MCP.md`](docs/MCP.md)).
- **Vault manager, backups and data safety:** create/rename/move vaults, configurable trash behaviour, health checks and documented recovery boundaries ([`docs/DATA-SAFETY.md`](docs/DATA-SAFETY.md)).

### Modules and plugins
- Core features are toggleable modules registered through a shared `ModuleRegistry` (Graph, Search, Files, Editor, Bookmarks, Workspace, Daily notes, Templates, Dictionary, Panels, Quick notes, PDF viewer, Media, Sketch, RSS, Home, Calendar, …), each contributing commands, shortcuts, views and settings.
- Local plugins live in `<vault>/.locus/plugins/<id>/` and run in an isolated QuickJS worker with explicit permission approval, memory limits and per-vault state. Bundled examples (`law-linker`, `smart-cards`, `flashcards-srs`, `calibre-bridge`, `vault-hygiene`, `focus-meter`, `quick-templates`) install from the Plugin Manager. See [`docs/PLUGIN_API.md`](docs/PLUGIN_API.md) and [`examples/plugins/`](examples/plugins).

## Install

Download the latest assets from [GitHub Releases](https://github.com/r0madeus/locus/releases).

### Linux (Flatpak bundle or AppImage)

<!-- Replace <version> with the release version you downloaded from Releases. -->

```bash
flatpak install --user ./Locus-<version>-linux-x64.flatpak
flatpak run io.github.r0madeus.Locus
```

```bash
chmod +x ./Locus-<version>-linux-x64.AppImage
./Locus-<version>-linux-x64.AppImage
```

Both formats ship in every release. The AppImage supports signed in-app updates from GitHub Releases; the Flatpak bundle is updated by installing a newer `.flatpak` (or through Flathub once the submission in `linux/packaging/flatpak/` is accepted). See [`docs/FLATPAK.md`](docs/FLATPAK.md) for build details.

### Windows (x64 installer or portable ZIP)

Download `Locus-<version>-windows-x64-setup.exe` (Inno Setup installer, registers `locus://` deep links) or `Locus-<version>-windows-x64.zip` (portable) from Releases.

> Windows builds are currently unsigned (no paid Authenticode certificate), so Windows Defender SmartScreen may show an "Unknown publisher" prompt on first run. Verify integrity against `SHA256SUMS.txt` and its Minisign signature before running.

### Android

Download `Locus-<version>-android-arm64.apk` from Releases and install it on an arm64 device (allow installation from the file manager if prompted). Release builds are signed; updates are verified before installing.

### Verify downloads

Each release contains `SHA256SUMS.txt` and its Minisign signature (`SHA256SUMS.txt.minisig`):

```bash
sha256sum -c SHA256SUMS.txt
```

The public key and verification/rotation details are in [`docs/UPDATE-SIGNING.md`](docs/UPDATE-SIGNING.md).

## First run and shortcuts

On first launch Locus opens the vault manager: open an existing Markdown folder, create a new vault, or explore the built-in sample concept vault. All workspace state lives inside `<vault>/.locus/`; your notes are never reformatted unless you edit them.

| Shortcut | Action |
| --- | --- |
| `Ctrl/Cmd+K` | Focus graph search, or quick switcher outside the graph |
| `Ctrl/Cmd+O` | Quick switcher |
| `Ctrl/Cmd+P` | Command palette |
| `Ctrl/Cmd+N` | New note |
| `Ctrl/Cmd+T` | New tab |
| `Ctrl/Cmd+W` | Close active tab (unpinned) |
| `Ctrl/Cmd+Tab` / `Ctrl/Cmd+Shift+Tab` | Next / previous tab in the pane |
| `Ctrl/Cmd+E` | Toggle editing |
| `Ctrl/Cmd+G` | Open or focus the graph view |
| `Ctrl/Cmd+Shift+F` | Search the vault |
| `Ctrl/Cmd+Shift+E` | Toggle the Files sidebar |
| `Alt+D` | Open today's daily note |
| `Ctrl/Cmd+Alt+S` | Open Settings |
| `Esc` | Close overlay, clear search, exit editing or deselect |

Graph-only keys (when the graph is active and no overlay is open): `F` fit to view, `R` cycle recall mode, `L` toggle link mode, `Space` switch Network / Focus, `Alt+Q` relation query. All bindings can be changed in Settings → Hotkeys.

### Deep links

Locus accepts `locus://` URIs from the command line, Linux second-instance forwarding and Android intents:

```bash
locus 'locus://open?file=Hukuk/Anayasa.md'
locus 'locus://search?query=istisna'
locus 'locus://new?title=Yeni%20Not&folder=Hukuk'
```

## Development

Requirements: Flutter (Dart) toolchain, Rust toolchain, Linux desktop build dependencies and the `flutter_rust_bridge_codegen` 2.13.0 CLI for FFI changes.

```bash
flutter pub get
tool/build_core.sh          # builds rust/target/release/librust_lib_locus.so
dart run tool/check_l10n.dart
python3 tool/check_repo_hygiene.py
flutter analyze --no-fatal-infos
flutter test                # needs the native library built above
(cd rust && cargo test && cargo clippy --all-targets -- -D warnings)
flutter run -d linux
flutter build linux --release
```

After changing the Rust FFI surface in `rust/src/api/`, regenerate bindings with `flutter_rust_bridge_codegen generate`.

Project docs ([`docs/README.md`](docs/README.md)):
- [`PRIVACY.md`](PRIVACY.md) — zero-telemetry policy and outbound network table
- [`CHANGELOG.md`](CHANGELOG.md) — release history
- [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) — community expectations and enforcement
- [`ACCESSIBILITY.md`](ACCESSIBILITY.md) — accessibility status, known limitations and reporting
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — layer map and subsystems
- [`docs/PLUGIN_API.md`](docs/PLUGIN_API.md) — plugin API, permissions and examples
- [`docs/MCP.md`](docs/MCP.md) — local MCP bridge, AI access modes and tools
- [`docs/SPELLCHECK.md`](docs/SPELLCHECK.md), [`docs/RSS-ICS.md`](docs/RSS-ICS.md), [`docs/CAPSULE.md`](docs/CAPSULE.md) — spellcheck, syndication/calendar parsing and capsule UI rules
- [`docs/UX-PARITY.md`](docs/UX-PARITY.md) — implemented Obsidian-parity checklist
- [`docs/DATA-SAFETY.md`](docs/DATA-SAFETY.md) — backups, trash and security boundaries
- [`docs/FLATPAK.md`](docs/FLATPAK.md), [`docs/UPDATE-SIGNING.md`](docs/UPDATE-SIGNING.md), [`docs/ANDROID_SIGNING.md`](docs/ANDROID_SIGNING.md) — packaging, updates and signing
- [`docs/benchmarks.md`](docs/benchmarks.md) — performance records

Some code and documentation in this repository is written with AI coding agents under the maintainer's direction and review. The maintainer reviews every change and is responsible for each release.

## License

Locus is free software licensed under the GNU General Public License v3.0 only (`GPL-3.0-only`). See [`LICENSE`](LICENSE).

> Previously known as Graphink — renamed in v0.12.0. Locus is an independent project and is not affiliated with or endorsed by Obsidian / Dynalist Inc.
