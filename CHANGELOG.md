# Changelog

All notable changes to Graphink are documented here. Versions follow
`vMAJOR.MINOR.PATCH` in `pubspec.yaml` / `Cargo.toml`.

## 0.7.0+9 — Stabilization, UI Modularity & Plugin API v2 (2026-12-27)

- **P0 Stabilization:** Live Preview ↔ Source controller sync, autosave flush on
  note switch/dispose (`saveNoteById`), unlinked mentions alias fix + Rust index API,
  Quick Switcher `Create` ordering, stacked tabs `PageController` lifecycle,
  narrow-screen `NoteHoverPreview` clamp, and Rust `ops::delete_permanently` with
  recovery snapshot and path containment.
- **P1 UX, Search, Rust & Mobile Polish:** Full Settings search + responsive narrow
  layout + dynamic `package_info_plus` version; Search `Aa` case-sensitivity, per-file
  collapse, $O(M \log M)$ date sort, `task:` explain; Rust `eval_task` line spans,
  single-char task markers, and FTS5 narrowing for `Exact`/`Task`; Source Undo/Redo,
  live `defaultLivePreview`, `[[#`/`[[##` completion, reading task toggle & external
  URL launch, cached `_ReadingQueryEmbed`; Palette `X`/`ArrowRight`/`confirmDelete`,
  Outline code-fence filtering, Bookmarks saved searches; Mobile/Tablet drawer clamp,
  edge-swipe sync, back-button handling and icons.
- **UI Modularity & Daily Editor Polish:** 4 `ModuleContext` UI contribution points
  (`registerRibbonAction`, `registerSidebarPanel`, `registerViewType`,
  `registerStatusBarItem`) with `CleanupStack` teardown; Rust-backed right sidebar
  panels; per-tab note state (`NoteTabStateStore`); foldable callouts (`+`/`-`),
  syntax-highlighted code blocks, inline backlinks footer, heading/line jump from
  Outline/Search/`[[Note#Heading]]`, and vault `attachments/` image insertion.
- **QuickJS Plugin API v2:** `apiVersion: 1 | 2` with `editor.read`/`editor.write`/
  `events`/`keybindings`/`codeblocks` permissions; plugin tab/sidebar views & main
  status bar integration; debounced `onNoteOpen`/`onNoteSave`/`onVaultChange` events;
  declarative `registerCodeBlock(lang, fn)` rendering; editor hooks + pure-Rust
  allow-listed `http.fetch` + `keybindings.register`; local folder & safe `.zip`
  install/uninstall in Plugin Manager.
- **Verification:** 34 Rust tests (`--release`), 124 Flutter tests, EN/TR l10n
  455/455, `cargo fmt`/`clippy`/`flutter analyze` clean.

## 0.6.0+8 — UI/UX parity release (2026-12-27)

- Obsidian-level workspace: ribbon, tabbed split panes, left/right sidebars, stacked tabs,
  pinned notes, named workspace layouts, unified `workspace.json` v2 with v1 migration.
- Live Preview editor (`livemd_flutter`), Source/Reading modes, inline Properties, slash
  commands, `[[note#heading]]`/`[[#^block]]` completion, callouts/tasks/embeds/code copy.
- Vault manager + onboarding, full file explorer (multi-select, bulk actions, sort,
  actions, drag-drop, configurable deletion), rich search operator engine and sidebar,
  pinned/recent command palette, quick-switcher file menu, hover previews.
- Catalogue Settings (General/Editor/Files/Appearance/Hotkeys/Core plugins/Plugins/About),
  Neomodern theme, phone/tablet mobile shell with tab switcher, side drawers and editor
  toolbar.
- Hardening: 105 Flutter tests, 30 Rust tests, EN/TR l10n CI check, Linux/Windows/Android
  release builds verified on main push.

## 0.5.0+7 — M3–M6 (hardening, not a 1.0 release)

- Modular Flutter workspace: module registry, command palette, quick switcher,
  global search, file explorer with trash/restore, note panels (backlinks,
  outgoing, unlinked mentions, outline, properties, tags, local mini graph),
  settings, daily notes, templates, bookmarks, workspace tabs.
- Editor stage 1: source highlighting, find/replace, version history restore,
  save-conflict detection, word count.
- Sandboxed QuickJS plugin host v1: manifest/trust, capability permissions,
  execution/memory limits, declarative views, plugin manager, local samples.
- `graphink://` deep links with Linux single-instance forwarding and Android
  intent filter; mobile back handling, edge-to-edge, reduced motion.
- Hardening: corrupt index/sidecar recovery, 5 MB note pipeline, permission
  errors, atomic sidecar writes, EN/TR l10n key CI check, benchmarks.
- U1–U6 UX parity: unified workspace v2 + legacy migration, ribbon/tabs/splits/sidebars,
  Live Preview editor (`livemd_flutter`), callouts/tasks/embeds/code copy, search
  operators + rich search sidebar, pinned commands, quick-switcher file menu, page
  previews, named workspace layouts, settings categories, phone shell with tab switcher,
  side drawers and editor toolbar.
- Android release builds compile rquickjs bindings with bindgen against the NDK
  sysroot (desktop keeps bundled bindings).

## 0.4.0+6 — M0–M2 (Rust core)

- `flutter_rust_bridge` 2.13 integration and native Rust vault core: atomic
  writes, reconcile watcher, trash/restore, recovery snapshots, link rewriting.
- Markdown/Obsidian parser moved to Rust; Dart parser removed.
- Persistent SQLite FTS5 metadata index with incremental sync, full-text search
  operators, quick switch, backlinks, outgoing/unlinked links, tags/outline.
