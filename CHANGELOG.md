# Changelog

All notable changes to Graphink are documented here. Versions follow
`vMAJOR.MINOR.PATCH` in `pubspec.yaml` / `Cargo.toml`.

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
