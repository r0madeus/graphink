# Graphink Architecture (M0–M1 baseline)

Graphink is a local-first Markdown note-taking app whose UI stays in **Flutter + Dart**
while the native **Rust core** (`rust/`, crate `rust_lib_graphink`) owns vault I/O,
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
  lib/core/graphink_core.dart      Thin Dart facade (init, vault sessions, ops, search, queries)
  lib/core/bridge/generated/       Generated FRB bindings (do not edit by hand)
        │  flutter_rust_bridge (async + streams)
        ▼
Rust core (rust/src)
  api/            FRB-exposed functions and DTOs (core_api, vault_api, note_api)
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
| Graphink vault state | `<vault>/.graphink/` (`layout.json` for pinned coordinates) |
| Recovery snapshots | OS app-data dir `graphink/recovery/<vault_id>/<path_hash>/<ms>.snap` (last 20 per note) |
| Trash | `<vault>/.trash/<original relative path>` with ` 2`, ` 3` collision suffixes |
| Derived index (M2) | OS cache dir `graphink/vaults/<vault_id>/index.sqlite` (SQLite WAL + FTS5) |

`vault_id` is the first 16 hex characters of SHA-256 over the canonical vault root path.

## FFI rules

- All paths crossing the bridge are vault-relative POSIX paths (no leading slash, NFC).
- `read_text` returns content without a UTF-8 BOM plus the SHA-256 of the raw bytes.
- `write_note` is atomic, snapshots the previous version for Markdown notes, returns
  `written` / `unchanged` / `conflict`, and updates the watcher's known-stat map so
  own writes never echo back as external events.
- Marks: Dart `core/` must not import Flutter widgets. Tests build the native library
  first with `tool/build_core.sh` (release) so the generated FRB loader finds
  `rust/target/release/librust_lib_graphink.so` when `flutter test` runs.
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

## Roadmap state

- ✅ M0: FRB integration, Rust toolchain, CI, benchmark harness, architecture docs.
- ✅ M1: Rust vault core (paths, filters, atomic writes, watcher, ops, trash, recovery,
  link rewrite) with Dart facade and migration of scanning/watching/saving.
- ✅ M2: Rust Markdown/Obsidian parser (Dart parser removed; existing parser and
  Obsidian compatibility tests run through Rust), persistent SQLite/FTS5 metadata
  index synced with ops/watcher, full-text search with operators, quick switcher,
  backlinks/outgoing links/unlinked mentions, tags/outline/properties queries.
- Next (M3): Flutter module protocol/workspace, file explorer, quick switch and
  search UI, tabs/panes, backlinks/properties panels, editor stage 1.
