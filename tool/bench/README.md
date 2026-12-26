# Graphink performance harness

Baseline measurements for the Rust core and the desktop app.

```bash
# 1) Generate a deterministic vault (default 1000 notes; 10k only with explicit approval)
dart run tool/bench/generate_vault.dart --count 1000 --out /tmp/graphink_bench_vault

# 2) Measure native vault open + full Markdown read
cargo run --release --manifest-path rust/Cargo.toml --bin scan_bench -- /tmp/graphink_bench_vault
```

For app-level startup/RSS checks on a real desktop session, build the release
bundle (`flutter build linux --release`), launch `build/linux/x64/release/bundle/graphink`,
and record `VmHWM`/`VmRSS` from `/proc/<pid>/status` after the canvas is idle.
Numbers are recorded in `docs/benchmarks.md`.
