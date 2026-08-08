#!/usr/bin/env bash
# Stage 1: static zlib for aarch64-windows-gnu via meson wrap
set -euo pipefail
ROOT="${ROOT:-/tmp/adx-arm64}"
PREFIX="$ROOT/prefix"
Z="$ROOT/zlibroot"

mkdir -p "$Z/subprojects"
cd "$Z"

cat > meson.build <<'EOF'
project('zlib-root', 'c')
subproject('zlib')
EOF

if [ ! -f subprojects/zlib.wrap ]; then
  meson wrap install zlib
fi

rm -rf builddir
meson setup builddir . \
  --cross-file="$ROOT/cross.txt" \
  --prefix="$PREFIX" --libdir=lib \
  --default-library=static || { tail -30 builddir/meson-logs/meson-log.txt; exit 1; }

ninja -C builddir
DESTDIR= ninja -C builddir install

echo "=== zlib install ==="
ls -la "$PREFIX/lib"/libz* "$PREFIX/lib"/pkgconfig/zlib.pc 2>&1
