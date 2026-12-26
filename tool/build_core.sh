#!/usr/bin/env bash
# Builds the native Rust core library for host tests and local runs.
# Usage: tool/build_core.sh [release|debug]
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-release}"
if [ "$mode" = "debug" ]; then
  cargo build --manifest-path rust/Cargo.toml
else
  cargo build --release --manifest-path rust/Cargo.toml
fi
