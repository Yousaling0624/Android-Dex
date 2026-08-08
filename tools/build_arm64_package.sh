#!/usr/bin/env bash
# Build the Windows ARM64 package of Android-Dex.
#
# Strategy: the official Android_Dex_Windows.zip ships a x64 scrcpy stack in
# Build_copy/adb-windows/. We cross-compile scrcpy for aarch64-windows-gnu with
# zig (zig cc + lld, linking the MSVC-format .lib import libraries of the BtbN
# winarm64 FFmpeg build and the SDL3 VC devel package), then swap only the
# native tools under adb-windows/ with native ARM64 ones. Everything else (the
# x64 Flutter shell, adb.exe, scrcpy-server, JARs/APK) stays untouched and runs
# under Windows 11 ARM64 emulation; only scrcpy gets native speed.
#
# SCRCPY_VERSION must EXACTLY match the scrcpy-server bundled in the official
# zip: since scrcpy 3.1 the client/server stream protocol is versioned and a
# mismatch makes the mirror fail. The official zip currently ships scrcpy 4.0
# (verified: client string "scrcpy 4.0", server jar built from commit 048c747c
# "Bump version to 4.0"); if the upstream app bumps its server, this must too.
#
# Requirements on the build host (Linux or macOS, e.g. ubuntu-latest CI):
#   curl unzip tar python3 (zipfile) meson ninja pkg-config
# Everything else (zig, deps, sources) is downloaded by this script.
#
# Usage:
#   tools/build_arm64_package.sh            # build and repack
#   ADX_WORKDIR=/path tools/build_arm64_package.sh   # custom work dir
#
# Output: $ADX_WORKDIR/dist/Android_Dex_Windows_ARM64.zip

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="${ADX_WORKDIR:-$REPO_ROOT/build-arm64}"
DL="$WORK/dl"
DEPS="$WORK/deps"
SRC="$WORK/src"
DIST="$WORK/dist"

SCRCYP_VERSION=4.0
ZIG_VERSION=0.16.0
SDL3_VERSION=3.4.14
FFMPEG_BUILD=ffmpeg-n8.1-latest-winarm64-gpl-shared-8.1

SCRCYP_URL="https://github.com/Genymobile/scrcpy/archive/refs/tags/v${SCRCYP_VERSION}.tar.gz"
ZIG_URL="https://ziglang.org/download/${ZIG_VERSION}/zig-x86_64-linux-${ZIG_VERSION}.tar.xz"
FFMPEG_URL="https://github.com/BtbN/FFmpeg-Builds/releases/latest/download/${FFMPEG_BUILD}.zip"
SDL_RT_URL="https://github.com/libsdl-org/SDL/releases/download/release-${SDL3_VERSION}/SDL3-${SDL3_VERSION}-win32-arm64.zip"
SDL_DEV_URL="https://github.com/libsdl-org/SDL/releases/download/release-${SDL3_VERSION}/SDL3-devel-${SDL3_VERSION}-VC.zip"
APP_URL="https://github.com/Shrey113/Android-Dex/releases/latest/download/Android_Dex_Windows.zip"

# The ARM64 scrcpy links these FFmpeg DLLs (n8.1 ABI) plus SDL3.
FFMPEG_DLLS=(avcodec-62.dll avformat-62.dll avutil-60.dll swresample-6.dll)

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

for cmd in curl unzip tar python3 meson ninja pkg-config; do
    command -v "$cmd" >/dev/null || die "missing required tool: $cmd"
done

mkdir -p "$DL" "$DEPS" "$SRC" "$DIST"

fetch() { # fetch <url> <destfile>
    [ -f "$2" ] || curl -fL --retry 3 --retry-delay 5 -o "$2" "$1"
}

# ---------------------------------------------------------------- zig
log "zig ${ZIG_VERSION}"
fetch "$ZIG_URL" "$DL/zig.tar.xz"
if [ ! -d "$DL/zig" ]; then
    mkdir -p "$DL/zig" && tar -xJf "$DL/zig.tar.xz" -C "$DL/zig" --strip-components=1
fi
export PATH="$DL/zig:$PATH"
zig version

# ---------------------------------------------------------------- scrcpy source
log "scrcpy v${SCRCYP_VERSION} source"
fetch "$SCRCYP_URL" "$DL/scrcpy-${SCRCYP_VERSION}.tar.gz"
SCRCYP_DIR="$SRC/scrcpy-${SCRCYP_VERSION}"
if [ ! -d "$SCRCYP_DIR" ]; then
    mkdir -p "$SRC" && tar -xzf "$DL/scrcpy-${SCRCYP_VERSION}.tar.gz" -C "$SRC"
fi

# ---------------------------------------------------------------- FFmpeg winarm64
log "FFmpeg (${FFMPEG_BUILD})"
fetch "$FFMPEG_URL" "$DL/ffmpeg.zip"
if [ ! -d "$SRC/ffmpeg" ]; then
    mkdir -p "$SRC/ffmpeg" && unzip -q -o "$DL/ffmpeg.zip" -d "$SRC/ffmpeg"
fi
FF_DIR="$SRC/ffmpeg/$FFMPEG_BUILD"
[ -d "$FF_DIR" ] || die "FFmpeg zip did not extract $FFMPEG_BUILD/ (asset renamed? update FFMPEG_BUILD)"
for d in "${FFMPEG_DLLS[@]}"; do
    [ -f "$FF_DIR/bin/$d" ] || die "FFmpeg build lacks expected $d (ABI changed? update FFMPEG_DLLS)"
done

# ---------------------------------------------------------------- SDL3
log "SDL3 ${SDL3_VERSION} (arm64 runtime + VC devel)"
fetch "$SDL_RT_URL" "$DL/sdl3-rt.zip"
fetch "$SDL_DEV_URL" "$DL/sdl3-dev.zip"
if [ ! -d "$SRC/sdl3" ]; then
    mkdir -p "$SRC/sdl3" && unzip -q -o "$DL/sdl3-rt.zip" -d "$SRC/sdl3" && unzip -q -o "$DL/sdl3-dev.zip" -d "$SRC/sdl3"
fi
# Deterministic paths, no `find`: the rt zip extracts a bare SDL3.dll at the
# extract root and the VC devel zip extracts SDL3-${SDL3_VERSION}/lib/arm64/.
# Do NOT switch to `find -path '*arm64*'` here — on some hosts find is a
# sandbox shim whose -path semantics differ from GNU find (it returned the
# x86 import lib), while direct paths work identically everywhere.
SDL3_DEVEL="$SRC/sdl3/SDL3-${SDL3_VERSION}"
SDL3_RT_DLL="$SRC/sdl3/SDL3.dll"
SDL3_LIB="$SDL3_DEVEL/lib/arm64/SDL3.lib"
SDL_INC="$SDL3_DEVEL/include"
[ -f "$SDL3_LIB" ] && [ -f "$SDL3_RT_DLL" ] && [ -d "$SDL_INC" ] \
    || die "SDL3 zip structure unexpected (expect SDL3-${SDL3_VERSION}/lib/arm64/* and a bare SDL3.dll)"

# ---------------------------------------------------------------- stage deps
log "staging deps -> $DEPS"
rm -rf "$DEPS"
mkdir -p "$DEPS"/{include,lib,bin,lib/pkgconfig}
cp -r "$FF_DIR/include/." "$DEPS/include/"
cp "$FF_DIR"/lib/avcodec.lib "$FF_DIR"/lib/avformat.lib "$FF_DIR"/lib/avutil.lib "$FF_DIR"/lib/swresample.lib "$DEPS/lib/"
cp -r "$FF_DIR"/lib/pkgconfig/. "$DEPS/lib/pkgconfig/"
for d in "${FFMPEG_DLLS[@]}"; do cp "$FF_DIR/bin/$d" "$DEPS/bin/"; done
cp -r "$SDL_INC/." "$DEPS/include/"
cp "$SDL3_LIB" "$DEPS/lib/SDL3.lib"
cp "$SDL3_RT_DLL" "$DEPS/bin/SDL3.dll"
# machine-type sanity: SDL3's per-arch folders must genuinely be ARM64 (a
# wrong-arch import lib links silently as undefined symbols under LTO)
python3 - "$DEPS/lib/SDL3.lib" "$DEPS/bin/SDL3.dll" <<'PYEOF' \
    || die "SDL3 staged files are not ARM64"
import struct, sys

def lib_machine(path):
    data = open(path, 'rb').read()
    off = 8  # skip !<arch>\n
    while off + 60 <= len(data):
        try:
            size = int(data[off + 48:off + 58])
        except ValueError:
            return None
        member = data[off + 60:off + 60 + size]
        if member[:2] in (b'\x64\xaa', b'\x64\x86', b'\x4c\x01'):
            return struct.unpack('<H', member[:2])[0]
        off += 60 + size + (2 if size % 2 else 0)
    return None

def pe_machine(path):
    data = open(path, 'rb').read()
    if data[:2] != b'MZ' or len(data) < 0x40:
        return None
    off = struct.unpack('<I', data[0x3c:0x40])[0]
    return struct.unpack('<H', data[off + 4:off + 6])[0]

MACH = {0xaa64: 'ARM64', 0x8664: 'x64', 0x14c: 'x86'}
ok = True
for path, probe, kind in [(sys.argv[1], lib_machine, 'import lib'),
                          (sys.argv[2], pe_machine, 'runtime dll')]:
    m = probe(path)
    label = MACH.get(m, f'unknown(0x{m:x})') if m is not None else 'unreadable'
    print(f"  {path} [{kind}] machine: {label}")
    ok = ok and m == 0xaa64
sys.exit(0 if ok else 1)
PYEOF
cat > "$DEPS/lib/pkgconfig/sdl3.pc" <<PCEOF
prefix=\${pcfiledir}/../..
exec_prefix=\${prefix}
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: sdl3
Description: Simple DirectMedia Layer
Version: ${SDL3_VERSION}
Libs: -L\${libdir} -lSDL3
Cflags: -I\${includedir}
PCEOF

# ---------------------------------------------------------------- cross file
log "cross file"
CROSS="$WORK/cross_arm64.txt"
sed "s|@REPO_ROOT@|$REPO_ROOT|g" "$REPO_ROOT/tools/arm64/cross_arm64.txt" > "$CROSS"

# ---------------------------------------------------------------- build scrcpy
log "meson setup"
BUILD="$WORK/scrcpy-build"
rm -rf "$BUILD"
PKG_CONFIG_LIBDIR="$DEPS/lib/pkgconfig" meson setup "$BUILD" "$SCRCYP_DIR" \
    --cross-file "$CROSS" \
    --buildtype=release --strip \
    -Db_lto=true \
    -Dcompile_server=false \
    -Dportable=true \
    -Dusb=false \
    -Dc_args="-I$DEPS/include" \
    -Dc_link_args="-L$DEPS/lib"

log "ninja"
ninja -C "$BUILD" -j"$(nproc)"

SCRCYP_EXE="$BUILD/app/scrcpy.exe"
[ -f "$SCRCYP_EXE" ] || die "scrcpy.exe not produced"

# ---------------------------------------------------------------- verify
log "verifying scrcpy.exe"
if command -v file >/dev/null && ! file "$SCRCYP_EXE" | grep -qi 'arm64'; then
    die "scrcpy.exe is not ARM64: $(file "$SCRCYP_EXE")"
fi
# sanity: import DLL names must match what we ship
if command -v strings >/dev/null; then
    imports=$(strings "$SCRCYP_EXE" | grep -aE '\.dll$' | tr 'A-Z' 'a-z' | sort -u || true)
    for want in "${FFMPEG_DLLS[@]}" SDL3.dll; do
        echo "$imports" | grep -q "${want,,}" || die "scrcpy.exe does not import ${want} (check FFMPEG_DLLS)"
    done
    echo "  scrcpy.exe imports OK: ${FFMPEG_DLLS[*]} SDL3.dll"
fi

# ---------------------------------------------------------------- fetch + repack upstream zip
log "downloading official Android_Dex_Windows.zip"
fetch "$APP_URL" "$DL/android_dex_windows.zip"
APP_DIR="$WORK/app"
rm -rf "$APP_DIR" && mkdir -p "$APP_DIR"
unzip -q -o "$DL/android_dex_windows.zip" -d "$APP_DIR"

SWAP="$APP_DIR/Android_Dex/Build_copy/adb-windows"
[ -d "$SWAP" ] || die "adb-windows/ not found in upstream zip (layout changed?)"

# client/server version consistency: the official zip bundles its own scrcpy
# stack (x64 client + server jar); our swapped client MUST match the official
# server's version. If upstream bumps the app and its server, this check fails
# loudly instead of shipping a mismatched mirror.
if command -v strings >/dev/null; then
    official_v=$(strings "$SWAP/scrcpy.exe" \
        | grep -aoE 'scrcpy [0-9]+\.[0-9]+ <https://github.com/Genymobile/scrcpy>' \
        | head -1 | awk '{print $2}' || true)
    if [ -n "$official_v" ] && [ "$official_v" != "$SCRCYP_VERSION" ]; then
        die "official zip bundles scrcpy $official_v but SCRCPY_VERSION=$SCRCYP_VERSION; client/server must match — bump SCRCPY_VERSION and rebuild"
    fi
    echo "  official bundle scrcpy client version: ${official_v:-unknown} (matches)"
fi

log "swapping adb-windows/ natives"
cp "$SCRCYP_EXE" "$SWAP/scrcpy.exe"
for d in "${FFMPEG_DLLS[@]}"; do cp "$DEPS/bin/$d" "$SWAP/$d"; done
cp "$DEPS/bin/SDL3.dll" "$SWAP/SDL3.dll"
if [ -f "$SWAP/libusb-1.0.dll" ]; then
    rm "$SWAP/libusb-1.0.dll"   # ARM64 scrcpy is built with usb=false; nothing imports it
    echo "  removed libusb-1.0.dll (unused after swap)"
fi

log "repacking"
OUT="$DIST/Android_Dex_Windows_ARM64.zip"
python3 - "$APP_DIR/Android_Dex" "$OUT" <<'PY'
import os, sys, zipfile
src, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for root, dirs, files in os.walk(src):
        for f in sorted(files):
            p = os.path.join(root, f)
            z.write(p, os.path.relpath(p, os.path.dirname(src)))
PY

echo
echo "======================================================"
echo " ARM64 package: $OUT"
ls -la "$OUT"
sha256sum "$OUT"
echo "======================================================"
echo "swapped in Build_copy/adb-windows/:"
ls -la "$SWAP"
