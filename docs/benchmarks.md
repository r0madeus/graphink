# Locus Benchmarks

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

| Run | open_ms | read_all_ms | index_sync_ms | resync_noop_ms | incremental_ms (1 file) | search_ms (1000 hits) | quick_ms |
|---|---:|---:|---:|---:|---:|---:|---:|
| 1 | 5.7 | 7.9 | 28.7 | 2.8 | 6.9 | 40.8 | 2.1 |
| 2 | 4.1 | 7.5 | 29.0 | 2.9 | 6.4 | 41.7 | 2.1 |
| 3 | 4.1 | 7.5 | 29.2 | 2.8 | 6.0 | 41.7 | 2.1 |

`incremental_ms` covers writing one changed note plus re-syncing the SQLite/FTS
index. `/usr/bin/time -v` on the same 1000-note run reports ~15 MB maximum RSS
for the Rust benchmark binary (includes process, Rust core and SQLite cache).
Desktop release bundle idle RSS and first-frame time are not captured by the
headless benchmark and remain to be measured in a manual desktop session.

Hardening tests (`cargo test --test hardening`, debug): 5 MB Markdown note is
parsed/indexed/searched and snapshotted/restored in ~9 s (debug; release is
faster); read-only directory permission errors leave original content intact
with no temp-file leaks; recovery snapshots are capped at 20 per note; corrupt
`index.sqlite` self-heals; Dart sidecar/workspace/settings corrupt state falls
back to defaults. 10k-note and 50k-file stress measurements still require
Melih's explicit approval before running (not executed here).

## K24 — 10,000-note stress measurement (2026-12-30, release build)

Vault: `tool/bench/generate_vault.dart --count 10000` (10,000 Markdown notes,
~2.9 MB text, 5 folders, deterministic random links/tags). Command:
`tool/bench/stress_10k.sh /tmp/opencode/locus_bench_10k`.

| Run | open_ms | read_all_ms | index_sync_ms | resync_noop_ms | incremental_ms | search_ms (10k hits) | quick_ms | max RSS |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 (cold index) | 56.9 | 182.9 | 17833.7 | 36.2 | 39.6 | 603.3 | 28.4 | 49.5 MB |
| 2 | 27.4 | 88.3 | 297.7 | 35.8 | 41.7 | 594.6 | 27.9 | 49.2 MB |
| 3 | 28.1 | 88.5 | 297.4 | 35.9 | 42.1 | 596.5 | 28.0 | 49.5 MB |

Notes: the cold SQLite/FTS build over 10k notes takes ~18 s once; warm index
sync stays ~300 ms and a no-op resync ~36 ms. The search benchmark is the
worst-case "matches every note" query returning 10,000 line hits (~600 ms);
typical selective queries hit the FTS index and return in a few ms. Quick
switch stays under the 30 ms target and Rust peak RSS stays under the 50 MB
target. App-level desktop/Android 10k vault startup and idle RSS remain device
QA items (Melih).

## Targets introduced from M2 onward

| Metric | Target |
|---|---|
| Warm start: index ready (no changes) | < 1.5 s |
| Incremental update for one file | < 50 ms |
| Search p95 (typical query, 10k notes) | < 100 ms |
| Quick switcher p95 | < 30 ms |
| Rust index memory (10k notes) | < 50 MB |
