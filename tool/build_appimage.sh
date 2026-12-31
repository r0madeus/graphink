#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="${1:-}"
if [ -z "$VERSION" ]; then
  pubspec_ver="$(awk '/^version:[[:space:]]*/{print $2; exit}' pubspec.yaml | tr -d '\r')"
  VERSION="${pubspec_ver%%+*}"
fi

OUT_DIR="${2:-$ROOT_DIR/build/linux/x64/release/appimage}"
BUNDLE_DIR="$ROOT_DIR/build/linux/x64/release/bundle"

if [ ! -x "$BUNDLE_DIR/locus" ] || [ ! -f "$BUNDLE_DIR/lib/libapp.so" ]; then
  echo "Linux release bundle not found in $BUNDLE_DIR; run 'flutter build linux --release' first." >&2
  exit 1
fi

APPIMAGETOOL_VERSION="1.9.1"
APPIMAGETOOL_SHA256="ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0"
APPIMAGETOOL_URL="https://github.com/AppImage/appimagetool/releases/download/${APPIMAGETOOL_VERSION}/appimagetool-x86_64.AppImage"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/locus-appimage.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT

APPIMAGETOOL_BIN="${APPIMAGETOOL:-}"
if [ -z "$APPIMAGETOOL_BIN" ]; then
  APPIMAGETOOL_BIN="$WORK_DIR/appimagetool-x86_64.AppImage"
  curl -fsSL -o "$APPIMAGETOOL_BIN" "$APPIMAGETOOL_URL"
  echo "${APPIMAGETOOL_SHA256}  ${APPIMAGETOOL_BIN}" | sha256sum -c -
  chmod +x "$APPIMAGETOOL_BIN"
fi

APPDIR="$WORK_DIR/Locus.AppDir"
mkdir -p \
  "$APPDIR/usr/bin" \
  "$APPDIR/usr/share/icons/hicolor/512x512/apps" \
  "$APPDIR/usr/share/icons/hicolor/scalable/apps"

cp -a "$BUNDLE_DIR/." "$APPDIR/usr/bin/"
install -m 0755 "$ROOT_DIR/linux/packaging/appimage/AppRun" "$APPDIR/AppRun"
install -m 0644 "$ROOT_DIR/linux/packaging/appimage/io.github.r0madeus.Locus.desktop" \
  "$APPDIR/io.github.r0madeus.Locus.desktop"
install -m 0644 "$ROOT_DIR/linux/packaging/flatpak/io.github.r0madeus.Locus.png" \
  "$APPDIR/io.github.r0madeus.Locus.png"
install -m 0644 "$ROOT_DIR/linux/packaging/flatpak/io.github.r0madeus.Locus.png" \
  "$APPDIR/usr/share/icons/hicolor/512x512/apps/io.github.r0madeus.Locus.png"
install -m 0644 "$ROOT_DIR/assets/icon/locus_logo.svg" \
  "$APPDIR/usr/share/icons/hicolor/scalable/apps/io.github.r0madeus.Locus.svg"
ln -sf io.github.r0madeus.Locus.png "$APPDIR/.DirIcon"

mkdir -p "$OUT_DIR"
APPIMAGE_NAME="Locus-${VERSION}-linux-x64.AppImage"
APPIMAGE_PATH="$OUT_DIR/$APPIMAGE_NAME"

ARCH=x86_64 VERSION="$VERSION" APPIMAGE_EXTRACT_AND_RUN=1 "$APPIMAGETOOL_BIN" \
  --no-appstream \
  "$APPDIR" \
  "$APPIMAGE_PATH"

chmod +x "$APPIMAGE_PATH"
ls -lh "$APPIMAGE_PATH"
