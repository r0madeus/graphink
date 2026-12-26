# Graphink Benchmarks

All targets are measured on the development machine (Fedora Linux 45, AMD Ryzen 7
7730U, 16 GB RAM, release builds) and are *goals*, not guarantees. Re-measure every
milestone and record regressions.

## Baseline — M0/M1 native vault (2026-12-26)

Vault: `tool/bench/generate_vault.dart --count 1000` (1000 Markdown notes, ~285 KB
total text, 5 folders, deterministic random links/tags).

Command: `cargo run --release --manifest-path rust/Cargo.toml --bin scan_bench -- <vault>`

| Run | open_ms | read_all_ms | total_ms |
|---|---:|---:|---:|
| 1 | 2.7 | 7.8 | 10.5 |
| 2 | 3.0 | 7.6 | 10.6 |
| 3 | 2.3 | 7.7 | 10.0 |

- 10k-note vault benchmark requires Melih's explicit approval before running (disk/CPU
  impact); not run for M1.
- App-level desktop startup/idle RSS must be measured on a real desktop session with
  the release bundle (`flutter build linux --release`).

## M2 — parser + SQLite FTS5 index + queries (2026-12-26)

Same 1000-note generated vault. Command runs inside `scan_bench` and reports
`open_vault`, `sync_vault_notes` (cold index on first run, incremental no-op
afterwards), a broad search (`performans`, 1000 matching lines), a quick-switch
query (`konu 00042`) and a no-op resync.

| Run | index_sync_ms | resync_noop_ms | search_ms (total=1000) | quick_ms | quick top |
|---|---:|---:|---:|---:|---|
| 1 (cold) | 284.4 | 4.3 | 130.3 | 2.9 | `Borclar/Konu 00042.md` |
| 2 | 103.2 | 8.2 | 154.5 | 6.0 | `Borclar/Konu 00042.md` |
| 3 | 120.9 | 7.0 | 142.0 | 8.2 | `Borclar/Konu 00042.md` |

Notes: the first run also creates the SQLite schema/WAL and may be slower. The
search benchmark is a worst-case "matches every note" query (1000 line hits);
typical selective queries are much faster. 10k-note measurements still require
Melih's explicit approval.

## M6 — hardening benchmark (2026-12-26, release build)

Same 1000-note vault after M3–M6 (`scan_bench` release):

| Run | open_ms | read_all_ms | index_sync_ms | resync_noop_ms | search_ms (1000 hits) | quick_ms |
|---|---:|---:|---:|---:|---:|---:|
| 1 | 8.3 | 8.3 | 31.5 | 2.9 | 41.6 | 2.1 |
| 2 | 4.0 | 8.0 | 29.1 | 2.7 | 42.9 | 2.2 |
| 3 | 4.0 | 7.6 | 29.1 | 2.7 | 41.3 | 2.1 |

Hardening tests (`cargo test --test hardening`, debug): 5 MB Markdown note is
parsed/indexed/searched and snapshotted/restored in ~9 s (debug; release is
faster); read-only directory permission errors leave original content intact
with no temp-file leaks; recovery snapshots are capped at 20 per note; corrupt
`index.sqlite` self-heals; Dart sidecar/workspace/settings corrupt state falls
back to defaults. 10k-note and 50k-file stress measurements still require
Melih's explicit approval before running (not executed here).

## Targets introduced from M2 onward

| Metric | Target |
|---|---|
| Warm start: index ready (no changes) | < 1.5 s |
| Incremental update for one file | < 50 ms |
| Search p95 (typical query, 10k notes) | < 100 ms |
| Quick switcher p95 | < 30 ms |
| Rust index memory (10k notes) | < 50 MB |
