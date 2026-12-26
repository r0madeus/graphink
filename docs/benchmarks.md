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

## Targets introduced from M2 onward

| Metric | Target |
|---|---|
| Warm start: index ready (no changes) | < 1.5 s |
| Incremental update for one file | < 50 ms |
| Search p95 (typical query, 10k notes) | < 100 ms |
| Quick switcher p95 | < 30 ms |
| Rust index memory (10k notes) | < 50 MB |
