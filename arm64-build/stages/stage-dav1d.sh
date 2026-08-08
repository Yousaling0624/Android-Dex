#!/usr/bin/env bash
# Stage 2: static dav1d 1.5.3 for aarch64-windows-gnu
set -euo pipefail
ROOT="${ROOT:-/tmp/adx-arm64}"
PREFIX="$ROOT/prefix"
SRC="$ROOT/src"
BUILD="$ROOT/build"

if [ ! -d "$SRC/dav1d-1.5.3" ]; then
  curl -sL -o "$SRC/dav1d.tar.gz" \
    "https://code.videolan.org/videolan/dav1d/-/archive/1.5.3/dav1d-1.5.3.tar.gz"
  tar xzf "$SRC/dav1d.tar.gz" -C "$SRC"
fi

BD="$BUILD/dav1d"
rm -rf "$BD"
meson setup "$BD" "$SRC/dav1d-1.5.3" \
  --cross-file="$ROOT/cross.txt" \
  --prefix="$PREFIX" --libdir=lib \
  -Denable_tests=false -Denable_tools=false \
  --default-library=static || { tail -30 "$BD/meson-logs/meson-log.txt"; exit 1; }

ninja -C "$BD"
ninja -C "$BD" install

echo "=== dav1d install ==="
ls -la "$PREFIX/lib"/libdav1d.a "$PREFIX/lib"/pkgconfig/dav1d.pc 2>&1
