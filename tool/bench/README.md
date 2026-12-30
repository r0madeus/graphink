# Locus performance harness

Baseline measurements for the Rust core and the desktop app.

```bash
# 1) Generate a deterministic vault (default 1000 notes; 10k only with explicit approval)
dart run tool/bench/generate_vault.dart --count 1000 --out /tmp/locus_bench_vault

# 2) Measure native vault open + full Markdown read
cargo run --release --manifest-path rust/Cargo.toml --bin scan_bench -- /tmp/locus_bench_vault
```

For app-level startup/RSS checks on a real desktop session, build the release
bundle (`flutter build linux --release`), launch `build/linux/x64/release/bundle/locus`,
and record `VmHWM`/`VmRSS` from `/proc/<pid>/status` after the canvas is idle.
Numbers are recorded in `docs/benchmarks.md`.

## 10k-note stress run (K24)

Once a 10k-scale measurement is explicitly requested/approved, the whole cycle
(generate deterministic 10k vault, build release benchmark, run 3 times with RSS)
is reproducible with:

```bash
tool/bench/stress_10k.sh /tmp/locus_bench_10k
```

Recorded results live in `docs/benchmarks.md` (K24 section). The 10k generated
vault is disposable and stays under the temp directory.
