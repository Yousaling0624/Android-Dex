#!/usr/bin/env bash
# Stage 5: scrcpy v4.0 for aarch64-windows-gnu (static ffmpeg/sdl3, prebuilt server)
#
# Version note: Android-Dex ships the stock, unmodified scrcpy **v4.0** server
# (confirmed: the bundled Build_copy/adb-windows/scrcpy-server hash-identical to
# Genymobile's official scrcpy-server-v4.0). The scrcpy client and server must
# match versions, so the client is built at v4.0 too.
set -euo pipefail
ROOT="${ROOT:-/tmp/adx-arm64}"
PREFIX="$ROOT/prefix"
SRC="$ROOT/src"
BUILD="$ROOT/build"
SERVER="${SERVER:?set SERVER to the scrcpy-server jar}"

if [ ! -d "$SRC/scrcpy" ]; then
  git clone --depth 1 --branch v4.0 https://github.com/Genymobile/scrcpy.git "$SRC/scrcpy"
fi

export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig"

BD="$BUILD/scrcpy"
rm -rf "$BD"
meson setup "$BD" "$SRC/scrcpy" \
  --cross-file="$ROOT/cross.txt" \
  --buildtype=release \
  --strip \
  -Dstatic=true \
  -Dusb=false \
  -Dcompile_server=false \
  -Dprebuilt_server="$SERVER" \
  -Dportable=true \
  || { tail -40 "$BD/meson-logs/meson-log.txt"; exit 1; }

ninja -C "$BD"

echo "=== scrcpy output ==="
file "$BD/app/scrcpy.exe"
