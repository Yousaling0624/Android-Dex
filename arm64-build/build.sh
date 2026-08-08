#!/usr/bin/env bash
# Build a native Windows ARM64 scrcpy.exe from source.
#
# Single compiler: Zig 0.16 (aarch64-windows-gnu, mingw-w64 ABI).
# Mirror of scrcpy's own app/deps/*.sh recipes, adapted to aarch64-windows.
#
# Output: $ROOT/out/scrcpy.exe (fully static, self-contained — no DLLs needed).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAGES="$SCRIPT_DIR/stages"

# Official Windows release — only scrcpy-server.jar is taken from it (arch-independent).
# Point RELEASE_DIR at an extracted Android_Dex bundle if not already set.
RELEASE_DIR="${RELEASE_DIR:-/tmp/adx_win/Android_Dex}"
SERVER="$RELEASE_DIR/Build_copy/adb-windows/scrcpy-server"
[ -f "$SERVER" ] || { echo "scrcpy-server not found at $SERVER (set RELEASE_DIR)"; exit 1; }
export SERVER

export ROOT="${ROOT:-/tmp/adx-arm64}"
export PREFIX="$ROOT/prefix"
export SRC="$ROOT/src"
export BUILD="$ROOT/build"
export ZIG="${ZIG:-/tmp/zig/zig}"
export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig"
mkdir -p "$PREFIX" "$SRC" "$BUILD" "$ROOT/bin" "$ROOT/out"

# --- Zig toolchain -----------------------------------------------------------
if [ ! -x "$ZIG" ]; then
  ZIG_DIR="$(dirname "$ZIG")"
  echo "==> downloading zig"
  curl -sL -o "$ZIG_DIR/zig.tar.xz" "https://ziglang.org/download/0.16.0/zig-x86_64-linux-0.16.0.tar.xz"
  tar xJf "$ZIG_DIR/zig.tar.xz" -C "$ZIG_DIR"
  mv "$ZIG_DIR"/zig-x86_64-linux-* "$ZIG_DIR/zig" 2>/dev/null || true
  chmod +x "$ZIG"
fi
"$ZIG" version >/dev/null

# Windres shim (zig rc emits arch-neutral .res; lld-link embeds it for ARM64).
cp "$SCRIPT_DIR/windres" "$ROOT/bin/windres"
chmod +x "$ROOT/bin/windres"

# Zig C/C++ wrappers: cmake calls the compiler bare, but zig 0.16 needs the
# explicit `cc`/`c++` subcommand. Bake in the target too (aarch64-windows-gnu).
for pair in 'cc:cc' 'c++:cxx'; do
  cmd="${pair%%:*}"; name="${pair##*:}"
  cat > "$ROOT/bin/zig-$name" <<EOF
#!/bin/sh
exec "$ZIG" $cmd -target aarch64-windows-gnu "\$@"
EOF
  chmod +x "$ROOT/bin/zig-$name"
done

# --- Build chain -------------------------------------------------------------
for stage in zlib dav1d ffmpeg sdl scrcpy; do
  echo "==================== stage: $stage ===================="
  "$STAGES/stage-$stage.sh"
done

echo "==================== DONE ===================="
cp "$BUILD/scrcpy/app/scrcpy.exe" "$ROOT/out/scrcpy.exe"
file "$ROOT/out/scrcpy.exe"
echo "ARM64 scrcpy.exe at $ROOT/out/scrcpy.exe"
