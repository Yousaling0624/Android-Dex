#!/usr/bin/env bash
# Stage 4: static SDL3 3.4.12 for aarch64-windows-gnu via cmake + zig
set -euo pipefail
ROOT="${ROOT:-/tmp/adx-arm64}"
PREFIX="$ROOT/prefix"
SRC="$ROOT/src"
BUILD="$ROOT/build"
ZIG="${ZIG:-/tmp/zig/zig}"

if [ ! -d "$SRC/SDL-release-3.4.12" ]; then
  curl -sL -o "$SRC/sdl3.tar.gz" \
    "https://github.com/libsdl-org/SDL/archive/refs/tags/release-3.4.12.tar.gz"
  tar xzf "$SRC/sdl3.tar.gz" -C "$SRC"
fi

BD="$BUILD/sdl3"
rm -rf "$BD"
# zig 0.16 needs the explicit `cc`/`c++` subcommand; cmake calls the compiler
# bare. Use wrapper scripts (bin/zig-cc, bin/zig-cxx) that prepend the
# subcommand and bake in the target, so cmake's own target flags are not needed.
cmake -S "$SRC/SDL-release-3.4.12" -B "$BD" -G Ninja \
  -DCMAKE_SYSTEM_NAME=Windows \
  -DCMAKE_SYSTEM_PROCESSOR=arm64 \
  -DCMAKE_C_COMPILER="$ROOT/bin/zig-cc" \
  -DCMAKE_CXX_COMPILER="$ROOT/bin/zig-cxx" \
  -DCMAKE_BUILD_TYPE=Release \
  -DSDL_STATIC=ON \
  -DSDL_SHARED=OFF \
  -DSDL_TESTS=OFF \
  -DSDL_TEST_LIBRARY=OFF \
  -DSDL_INSTALL_TESTS=OFF \
  -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  || { echo "=== cmake configure failed ==="; tail -40 "$BD/CMakeFiles/CMakeConfigureLog.yaml" 2>/dev/null || tail -40 "$BD/CMakeFiles/CMakeError.log" 2>/dev/null; exit 1; }

ninja -C "$BD"
ninja -C "$BD" install

# cmake builds the archive with /usr/bin/ar qc + /usr/bin/ranlib (GNU
# binutils). GNU ranlib can't parse zig's ARM64 COFF objects, so the archive
# has no symbol-index member and lld-link can't resolve SDL symbols from it.
# Add the index with zig ar, which understands ARM64 COFF.
"$ZIG" ar s "$PREFIX/lib/libSDL3.a"

echo "=== sdl3 install ==="
ls -la "$PREFIX/lib"/libSDL3* "$PREFIX/lib"/pkgconfig/*sdl* 2>&1
