# Locus Architecture (M0–M1 baseline)

Locus is a local-first Markdown note-taking app whose UI stays in **Flutter + Dart**
while the native **Rust core** (`rust/`, crate `rust_lib_locus`) owns vault I/O,
watching and write operations. The bridge is
[`flutter_rust_bridge`](https://crates.io/crates/flutter_rust_bridge) 2.13.0.

```
Flutter UI (Dart)
  lib/ui/*, lib/state/*, lib/graph/*
  lib/vault/markdown_parser.dart   Thin facade → Rust parser (sync FFI for sample/single notes)
  lib/vault/note_mapper.dart       Rust ParsedNote → Dart NoteDocument
  lib/vault/vault_scanner.dart     Scan/watch/save through Rust core + persistent index
        │
        ▼
  lib/core/locus_core.dart      Thin Dart facade (init, vault sessions, ops, search, queries)
  lib/core/bridge/generated/       Generated FRB bindings (do not edit by hand)
        │  flutter_rust_bridge (async + streams)
        ▼
Rust core (rust/src)
  api/            FRB-exposed functions and DTOs (core_api, vault_api, note_api,
                  plugin_api, update_api, security_api, sidecar_api)
  security/
    note_lock.rs  PBKDF2-HMAC-SHA256 + AES-256-GCM per-note lock envelope
    secret_store.rs  AES-256-GCM `.locus/secrets.enc` + 0600 key file
  sidecar/
    mod.rs        atomic `.locus/*.json` sidecar reads/writes + legacy dir move
    insights.rs   `.locus/insights/*.jsonl` merge/load/atomic flush
  graph/
    mod.rs        concept graph build + keyed incremental sessions
                  (path > stem > title > alias resolution, ghost nodes,
                  relation categories, edge dedupe; delta upserts/removals)
  archive/
    zip_safe.rs   shared bounded ZIP extraction (stored/deflate, zip-slip,
                  symlink/encrypted guards, entry/size limits, CRC check)
    docx.rs       DOCX/OOXML `word/document.xml` → Markdown converter
    notion.rs     Notion Markdown/CSV ZIP importer (UUID cleanup, allow-list)
    export_path.rs symlink-aware vault embed path resolver for HTML/PDF export
  spellcheck/
    mod.rs        ferrolex Hunspell engine (tr_TR + en fallback), check/suggest,
                  Markdown masking and UTF-16 issue offsets
  feeds/
    parser.rs     RSS 2.0/RDF/Atom/JSON Feed + HTML feed discovery + dates
    readability.rs boilerplate extraction, HTML → Markdown, URL resolution
    ics.rs        RFC 5545 VEVENT parse/build, escaping and line folding
  vault/
    paths.rs      Path normalization (POSIX, NFC, NBSP), validation, traversal guards
    filters.rs    Obsidian `.obsidian/app.json` userIgnoreFilters (prefix + /regex/)
    fs_atomic.rs  Atomic write (temp + fsync + rename), BOM stripping, helpers
    scan.rs       Vault tree scan, hidden/system directory skipping
    store.rs      Vault registry, real-path map (NFC/NFD), known-stat map, index handle
    ops.rs        read_text, read_markdown_files, write_note, create_note/folder,
                  rename_entry (+ link rewrite), trash/restore, recovery snapshots
    links.rs      Wikilink/Markdown-link rewrite preserving alias/heading/code fences
    watch.rs      notify-based watcher with stat reconciliation and echo suppression
  doc/
    parser.rs     CommonMark/Obsidian-aware Markdown parser (YAML frontmatter,
                  Properties, Dataview inline fields, wikilinks, md links, tags,
                  headings, block ids, summary, UTF-16 ranges)
    stats.rs      Body word / wikilink / completed-task counts for save deltas
  mcp/
    model.rs      MCP client, mode, proposal, audit and undo models
    store.rs      app-data MCP state (config, token hashes, proposals, audit, undo)
    runtime.rs    per-vault bridge server (Unix socket; Windows named pipe),
                  client approval handshake, MCP JSON-RPC, UI action queue
    tools.rs      MCP tool schemas, mode/scope checks, tool execution, undo
    client.rs     stdio shim logic (also built as the `locus-mcp` binary)
    transport.rs  Local IPC abstraction: Unix socket + SO_PEERCRED, Windows
                  named pipe with user DACL, remote-client rejection and
                  server-process verification; DPAPI encryption on Windows
  index/
    fold.rs       Turkish/diacritic-insensitive folding + folded→original span map
    store.rs      SQLite schema: files, notes, links, tags, headings, blocks,
                  properties, fts_notes (FTS5); upsert/load/remove
    sync.rs       Incremental vault↔index sync (stat + content hash), refresh_note
    search.rs     Query parser/evaluator (terms, phrases, path:/file:/tag:,
                  line:/section:/block: scopes, boolean, negation, /regex/),
                  quick switch (fuzzy + recency), backlinks, outgoing links,
                  unlinked mentions, tags, outline, property summaries
```

## Storage

| Data | Location |
|---|---|
| Notes and attachments | `<vault>/**` (plain `.md` files, source of truth) |
| Obsidian settings | `<vault>/.obsidian/**` (read-only compatibility) |
| Locus vault state | `<vault>/.locus/` (`layout.json` for pinned coordinates) |
| Recovery snapshots | OS app-data dir `locus/recovery/<vault_id>/<path_hash>/<ms>.snap` (last 20 per note) |
| Trash | `<vault>/.trash/<original relative path>` with ` 2`, ` 3` collision suffixes |
| MCP state | `<app-data>/mcp/vaults/<vault-id>/` (`config.json`, `proposals/`, `audit.jsonl`, `undo/`), outside the vault; runtime Unix socket in `$XDG_RUNTIME_DIR/locus/mcp/` or Windows named pipe `\\.\pipe\locus-mcp-<sid-hash>-<vault-id>` |
| Derived index (M2) | OS cache dir `locus/vaults/<vault_id>/index.sqlite` (SQLite WAL + FTS5) |

`vault_id` is the first 16 hex characters of SHA-256 over the canonical vault root path.

## FFI rules

- All paths crossing the bridge are vault-relative POSIX paths (no leading slash, NFC).
- `read_text` returns content without a UTF-8 BOM plus the SHA-256 of the raw bytes.
- `write_note` is atomic, snapshots the previous version for Markdown notes, returns
  `written` / `unchanged` / `conflict`, and updates the watcher's known-stat map so
  own writes never echo back as external events.
- Flutter-free core modules: `locus_core.dart`, DTO facades, `vault_state_store.dart`
  and `workspace_layout.dart` have no Flutter imports. `commands.dart`, `module.dart`
  and `settings.dart` intentionally use Flutter `foundation/services/widgets` for
  `ChangeNotifier`, `ShortcutActivator` and `IconData`. Tests build the native library
  first with `tool/build_core.sh` (release) so the generated FRB loader finds
  `rust/target/release/librust_lib_locus.so` when `flutter test` runs.
- Coordinate rule: Rust works in UTF-8 bytes internally; all Dart-facing ranges
  (`ParsedRelation.start_u16/end_u16`, `SearchSpan`, headings, outline) are UTF-16
  code-unit offsets into the full raw note content.
- Search folding: FTS5 indexes Turkish/diacritic-folded text (`İ/I/ı→i, ç→c, ğ→g,
  ö→o, ş→s, ü→u`, combining marks dropped); query terms are folded the same way.
- The index is derived state: deleting `index.sqlite` is always safe and triggers a
  rebuild on the next sync. Vault operations (`ops`) keep the index updated in place.

## Development

```bash
flutter pub get
tool/build_core.sh            # cargo build --release --manifest-path rust/Cargo.toml
flutter analyze --no-fatal-infos
flutter test                  # needs the release native library for Rust-backed tests
(cd rust && cargo test && cargo clippy --all-targets -- -D warnings && cargo fmt --check)
flutter build linux --release # cargokit builds and bundles the Rust library
```

Regenerate Dart/Rust bindings after changing `rust/src/api/`:

```bash
flutter_rust_bridge_codegen generate   # pinned to 2.13.0
```

## M3 — Flutter modules & core UX (2026-12-26)

- `lib/core/module.dart`: `LocusModule` lifecycle, `ModuleRegistry`, LIFO
  `CleanupStack`, `ModuleContext` (commands, keybindings, settings schema, layout-ready).
- `lib/core/commands.dart`: `CommandRegistry`, `KeybindingService` (chord parsing,
  overrides, Flutter shortcut map). `lib/core/settings.dart`: declarative settings schema
  and persistent `SettingsStore`. `lib/core/workspace_layout.dart`: persisted pane/tab
  split tree (`.locus/workspace.json`). `lib/core/vault_state_store.dart`: atomic
  `.locus/*.json` sidecar state (never notes).
- Built-in modules (`lib/modules/builtin_modules.dart`): graph, files, search,
  command-palette, editor, panels, daily-notes, templates, bookmarks, workspace, updates;
  each toggleable in Settings and persisted in `.locus/modules.json`.
- UI overlays: file explorer sidebar with note/folder create, rename, move, trash and
  restore; command palette (`Ctrl+P`), quick switcher (`Ctrl+O`), global search
  (`Ctrl+Shift+F`) backed by the Rust index; note panels (backlinks, outgoing, unlinked
  mentions, outline, properties editor, tags, local graph); settings (language, font
  scale, reduced motion, folders, shortcut editor, module toggles); workspace tabs/splits.
- Editor stage 1: `MarkdownEditingController` source highlighting, find/replace bar,
  version history dialog (recovery snapshots), bookmark toggle, word count, save-conflict
  detection (hash check via Rust `write_note`) with non-destructive error banner.
- Live Preview R&D is intentionally deferred to a later milestone.

## M4 — Sandboxed plugin host v1 (2026-12-26)

- `rust/src/plugin/`: manifest validation (`locus-plugin.json`), discovery under
  `<vault>/.locus/plugins/<id>/`, per-vault manager with trust state
  (`state.json`), QuickJS worker thread per plugin (`rquickjs`), 3 s execution deadline,
  32 MB memory / 512 KB stack limits, no Node/DOM/fs globals.
- Capability-gated host functions: `vault.read/write/create/delete`, `commands`, `views`,
  `settings`, `notifications`, `network` (allow-list enforced; actual HTTP transfer is
  not wired in this build). Plugin vault operations reuse the same Rust `ops`/`index`
  paths as the app (atomic writes, path traversal guards, recovery snapshots).
- Declarative view schema (`heading/text/code/list/table/button/input/select/toggle/row/column`)
  rendered natively by `lib/ui/plugin_manager.dart` (`PluginViewPanel`, no DOM).
- Plugin manager overlay: permission approval prompt, enable/disable/unload with
  `onUnload` handlers, reload, command runner, views, logs, per-plugin `data.json`.
  Loaded plugin commands are registered into the shared command palette as
  `plugin:<id>:<command>`.
- Samples in `examples/plugins/`: word-count, table-view, greeting-settings.
- Docs: `docs/PLUGIN_API.md`. Limitations for v1: local folder install only (no zip or
  remote registry), `http.fetch` capability boundary only, plugin post-processors/code
  block renderers not yet wired in the host.

## M5 — Graph differentiation, deep links & mobile polish (2026-12-26)

- Note view local mini graph (`lib/ui/local_graph.dart`): interactive 1-hop
  neighbourhood rendered with CustomPainter; taps open the neighbour note.
- Relation query view (`lib/ui/relation_query.dart`, "Locus Bases"): filter typed
  relations by type, qualified-only and free-text; jump to relation endpoints.
  Registered as command `graph.relationQuery` (`Alt+Q`) and in the vault menu.
- `locus://` deep links (`lib/core/deep_link_service.dart`):
  `open?file=&vault=`, `search?query=`, `new?title=&folder=&content=`.
  - Linux: GApplication `G_APPLICATION_HANDLES_OPEN` forwards URIs from a second
    instance to the primary via the `com.r0madeus.locus/deep_link` method channel;
    pending URIs are fetched by Dart on startup (`linux/runner/my_application.cc`).
  - Android: `VIEW`/`BROWSABLE` intent filter for `locus` scheme; MainActivity
    forwards initial/new-intent URIs over the same method channel.
  - CLI arguments containing `locus://` are parsed by Dart `main`.
- Mobile shell: `PopScope` back handling closes overlay → sidebar → filters/search →
  drawer → selection before exiting; Android edge-to-edge + transparent system bars;
  reduced-motion preference also disables ambient canvas motion.
- Plugin host polish: hidden vault paths rejected for plugin reads; `statusBar.set`
  host API; plugin settings JSON form backed by `plugin_get_data`/`plugin_save_data`;
  `PluginViewPanel` input controllers are owned/disposed properly.

## M6 — Hardening, CI and 0.5.0 readiness (2026-12-26)

- Resilience tests: 5 MB note pipeline, read-only directory write failures with
  no temp leaks, recovery snapshot cap (20/note), corrupt SQLite cache rebuild,
  corrupt `.locus` sidecar fallback, Turkish search/property/file-name tests.
- Quality: `tool/check_l10n.dart` verifies EN/TR ARB key and placeholder parity and
  runs in CI; keyboard focus color token added; local mini graph exposes Semantics.
- CI: `flutter-checks` runs l10n check, FRB binding drift check, Rust fmt/clippy/tests,
  release native core build, analyze and Flutter tests; release workflow carries the
  same pinned Rust toolchain/targets for Windows/Linux/Android. Desktop targets use
  rquickjs-sys's bundled bindings; Android enables rquickjs's `bindgen` feature
  (target-specific dependency) and CI/release install `libclang-dev`, wiring
  `BINDGEN_EXTRA_CLANG_ARGS_aarch64-linux-android` to the Android NDK sysroot before
  `flutter build apk`.
- Version bumped to `0.5.0+7` (`rust` crate 0.5.0); `CHANGELOG.md` added. **No 1.0
  tag or GitHub Release is cut in M6** — that requires Melih's explicit approval after
  CI/device verification.

## UI/UX parity track (2026-12-26)

A new Obsidian-level UI/UX track is tracked in [`docs/UX-PARITY.md`](UX-PARITY.md). U1 adds a v2 desktop workspace shell (ribbon,
left/right tabbed sidebars, resizable split panes, per-pane tabs, status bar and
`workspace-v2.json` persistence). U2 starts the note-view upgrade with inline properties and
edit/read toggling. U3 adds a vault manager and file explorer sorting/actions. Live Preview
engine selection remains a spike gated on Melih's approval; Canvas/Bases and mobile extras
remain later phases.

## UI/UX parity completion (2026-12-27)

U4 adds the extended Rust search operator set and rich search sidebar, pinned/recent
command palette, quick-switcher file menu, backlinks/unlinked panels, hover page previews
and named workspace layouts. U5 restructures Settings into searchable categories and
persists default editor mode/trash behavior. U6 adds the phone shell (header, bottom
navigation, tab switcher, edge-swipe drawers, editor toolbar, note history). U7 closes
hardening/docs/testing; deferred items remain Canvas/Bases, Formatting Keyboard/Markdown
Gamepad, native mobile quick-capture/widgets and OS pop-out windows.

## Rust migration track (2027-01-01)

First two items of the Rust module migration plan are implemented:

- **Per-note lock + local secret store → Rust:** `NoteLockService.lock/unlock`
  calls `security_api` async FFI (worker pool) so PBKDF2 never blocks the UI
  isolate; `LocalSecretStore` uses the Rust AES-256-GCM implementation through
  sync FFI (small token maps). Dart `pointycastle` was removed. The stored
  envelope and `.locus/secrets.*` formats are backward compatible.
- **Sidecars + stats/insights → Rust:** `VaultStateStore` reads/writes
  `.locus/*.json` through `sidecar_api` (atomic temp + fsync + rename);
  `WorkspaceSession` uses the facade for `workspace.json`/`workspaces.json`;
  `InsightsStore` loads/merges device `.jsonl` files and flushes/reset through
  Rust; save/create insight deltas use `note_api.note_stats` instead of Dart
  regex word/link/task scans. These small JSON/text calls use sync FFI so
  widget lifecycle code has no async gaps.
- **Graph build + incremental update → Rust:** `rust/src/graph/` owns node/edge
  construction, target resolution, ghost nodes, relation categories and tag/
  relation-type sets; `GraphBuilder.build` is a thin facade. `WorkspaceController`
  keeps a keyed Rust session per scope and sends only changed/removed notes on
  save, lock/unlock and watcher batches; Rust returns a delta that is applied to
  the existing `GraphIndex` in place (changed nodes/edges only, byte-identical
  note references updated on body-only edits). Folder/excluded-folder/scope
  changes and vault open use `graph_session_build` (full reset). Force layout
  and Context Lens placement remain in Dart.
- **Archive/ZIP/DOCX/Notion + export path safety → Rust:** `rust/src/archive/`
  parses DOCX into Markdown (`DocxConverter` sync for compatibility + async
  worker-pool path used by the preview UI), imports Notion ZIP exports with
  UUID cleanup/allow-list/limits (`NotionImporter` async), decodes gzip
  dictionary assets, and extracts plugin ZIPs through one shared bounded
  extractor (`PluginInstaller`); backup restore reuses the same strict path
  validation and bounded entry reader (`rust/src/vault/backup.rs`); `NoteExporter`
  resolves embedded vault files through the Rust symlink-aware containment
  check. Dart `archive` moved to dev dependencies; the `xml` dependency was
  dropped from production dependencies.
- **Spellcheck engine → Rust:** `rust/src/spellcheck/` uses pure-Rust
  `ferrolex` with embedded gzipped Hunspell dictionaries for Turkish (`tr_TR`,
  MIT `dictionary-tr`) and English (`en_US`, `MIT AND BSD` / SCOWL
  `dictionary-en`); sync FFI check/suggest with Markdown-aware
  masking and UTF-16 offsets. `LocalSpellCheckService` keeps the Flutter
  `SpellCheckService` API; Settings has active-language chips, personal words
  persist in `.locus/spellcheck.json`, and Live Preview passes
  `SpellCheckConfiguration` through the local `livemd_flutter` fork. See
  `docs/SPELLCHECK.md`.
- **RSS/ICS/Readability parsing → Rust:** `rust/src/feeds/` parses RSS 2.0/RDF/
  Atom/JSON Feed, HTML feed discovery, Readability extraction + HTML→Markdown,
  and RFC 5545 ICS parse/build; Dart facades keep the existing public APIs and
  HTTP/storage/UI stay in Dart. See `docs/RSS-ICS.md`.
- Remaining planned candidate (not started): live editor parser unification.

## Roadmap state

- ✅ M0: FRB integration, Rust toolchain, CI, benchmark harness, architecture docs.
- ✅ M1: Rust vault core (paths, filters, atomic writes, watcher, ops, trash, recovery,
  link rewrite) with Dart facade and migration of scanning/watching/saving.
- ✅ M2: Rust Markdown/Obsidian parser (Dart parser removed; existing parser and
  Obsidian compatibility tests run through Rust), persistent SQLite/FTS5 metadata
  index synced with ops/watcher, full-text search with operators, quick switcher,
  backlinks/outgoing links/unlinked mentions, tags/outline/properties queries.
  Note: the parser is an Obsidian-oriented extension layer (frontmatter, Properties,
  Dataview fields, wikilinks, md links, tags, headings, block ids) rather than a full
  CommonMark AST; GraphBuilder target resolution stays in Dart while the Rust
  `Resolver` powers backlinks/outgoing queries. Index sync is an async blocking FFI
  call (no progress stream).
- ✅ M3: Flutter module protocol, module registry, file explorer, palette/search
  overlays, note panels, settings, workspace tabs/splits, editor stage 1.
  Notes: the existing graph stays in `lib/graph` + `lib/ui/graph_canvas.dart` exposed
  through the module registry; workspace tab/split layout is persisted and managed
  through `WorkspaceTabsOverlay` (the note drawer still edits one active note; full
  multi-pane note rendering and tab drag-and-drop are not wired). Light theme, editor
  auto-pair/list continuation/Tab indent/line numbers, Ctrl-click links, and Live
  Preview are not implemented yet. Module enabled state persists per vault in
  `.locus/modules.json`.
- ✅ M4: QuickJS sandboxed plugin host with manifest/trust, capabilities, commands,
  declarative views, plugin manager UI and samples (local folder install only).
- ✅ M5: local mini graph, typed relation query, `locus://` deep links with Linux
  and Android single-instance forwarding, mobile back/edge-to-edge/reduced-motion polish.
- ✅ M6: hardening tests, l10n check/CI, benchmarks, docs, 0.5.0 version bump (1.0
  tag deliberately not cut). CI verified Linux, Windows and Android release builds on
  dispatch. Not covered yet: 10k/50k stress runs (need Melih's approval), manual desktop
  idle RSS/first-frame and device deep-link tests, full accessibility audit. Next:
  device tests, then decide 1.0. Canvas/Bases full compatibility, CSS snippets and sync
  remain post-1.0.

## M5 — MCP bridge / AI access (2027-01-01)

- `rust/src/mcp/` implements the local MCP server described in
  [`docs/MCP.md`](MCP.md): per-vault client config in
  `<app-data>/mcp/vaults/<vault-id>/config.json` (dual-era MCP server:
  stateless `2026-07-28` with `server/discover`, per-request `_meta`,
  `resultType`, `ttlMs`/`cacheScope`, tool titles/annotations/outputSchema;
  legacy `initialize` compatibility through `2025-11-25` and older),
  approval handshake with hashed tokens, three modes (reader / proposer /
  writer) with per-client write scopes, read/write/proposal/UI tools, audit log
  and undo records. The app process is the single writer; the `locus-mcp`
  stdio binary (bundled next to the app on Linux and Windows) forwards MCP
  JSON-RPC over a local Unix socket or Windows named pipe with a per-user DACL.
- `rust/src/api/mcp_api.rs` exposes Settings operations through FRB;
  `lib/core/mcp_service.dart` polls UI actions, pushes active context and
  attention counts; `lib/ui/mcp_settings_section.dart` renders Settings → AI
  access (master switch, clients, pending approvals, proposal diffs, audit +
  undo). On Flatpak the bridge socket lives in
  `$XDG_RUNTIME_DIR/app/$FLATPAK_ID/locus/mcp/` and the shim is invoked via
  `flatpak run --command=locus-mcp io.github.r0madeus.Locus`.

