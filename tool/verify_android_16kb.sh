#!/usr/bin/env bash
# Verify that an Android APK satisfies Android 15/16+ 16 KB page-size alignment:
# 1. ZIP entry alignment via `zipalign -c -P 16 4`
# 2. Every ELF LOAD segment of every bundled arm64-v8a .so has >= 0x4000 alignment
set -euo pipefail

apk="${1:-build/app/outputs/flutter-apk/app-release.apk}"
if [ ! -f "$apk" ]; then
  echo "error: APK not found: $apk" >&2
  exit 1
fi

sdk_dir="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}}"
zipalign_bin="$(ls -d "$sdk_dir"/build-tools/*/zipalign 2>/dev/null | sort -V | tail -1 || true)"
if [ -z "$zipalign_bin" ] && command -v zipalign >/dev/null 2>&1; then
  zipalign_bin="$(command -v zipalign)"
fi
if [ -z "$zipalign_bin" ]; then
  echo "error: zipalign not found under $sdk_dir/build-tools" >&2
  exit 1
fi

echo "Checking APK 16 KB zip alignment with $zipalign_bin ..."
"$zipalign_bin" -c -P 16 4 "$apk"

ndk_dir="${ANDROID_NDK_LATEST_HOME:-}"
if [ -z "$ndk_dir" ] || [ ! -d "$ndk_dir" ]; then
  ndk_dir="$(ls -d "$sdk_dir"/ndk/* 2>/dev/null | sort -V | tail -1 || true)"
fi
readelf_bin=""
if [ -n "$ndk_dir" ] && [ -x "$ndk_dir/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-readelf" ]; then
  readelf_bin="$ndk_dir/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-readelf"
elif command -v llvm-readelf >/dev/null 2>&1; then
  readelf_bin="$(command -v llvm-readelf)"
elif command -v readelf >/dev/null 2>&1; then
  readelf_bin="$(command -v readelf)"
fi
if [ -z "$readelf_bin" ]; then
  echo "error: llvm-readelf / readelf not found" >&2
  exit 1
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
unzip -q -o "$apk" 'lib/arm64-v8a/*.so' -d "$tmp_dir"

checked=0
failed=0
for so in "$tmp_dir"/lib/arm64-v8a/*.so; do
  [ -f "$so" ] || continue
  checked=$((checked + 1))
  bad_loads="$("$readelf_bin" -lW "$so" | python3 -c '
import sys
for line in sys.stdin:
    parts = line.split()
    if parts and parts[0] == "LOAD":
        align = int(parts[-1], 0)
        if align < 16384:
            print(line.rstrip())
')"
  if [ -n "$bad_loads" ]; then
    echo "FAIL: $(basename "$so") has LOAD segment alignment < 16 KB (0x4000):" >&2
    echo "$bad_loads" >&2
    failed=$((failed + 1))
  else
    echo "OK (16 KB): $(basename "$so")"
  fi
done

if [ "$checked" -eq 0 ]; then
  echo "error: no arm64-v8a .so files found in $apk" >&2
  exit 1
fi
if [ "$failed" -gt 0 ]; then
  exit 1
fi
echo "16 KB alignment verified for $checked native libraries."
