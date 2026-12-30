#!/usr/bin/env bash
# Reproducible 10k-note stress measurement for the Rust vault core.
# Run only when a 10k-scale measurement is explicitly requested/approved.
# Usage: tool/bench/stress_10k.sh [/tmp/locus_bench_10k]
set -euo pipefail
cd "$(dirname "$0")/../.."
out="${1:-/tmp/locus_bench_10k}"
rm -rf "$out"
dart run tool/bench/generate_vault.dart --count 10000 --out "$out"
cargo build --release --manifest-path rust/Cargo.toml --bin scan_bench >/dev/null
for run in 1 2 3; do
  echo "run $run"
  /usr/bin/time -f "rss_kb=%M" rust/target/release/scan_bench "$out"
done
