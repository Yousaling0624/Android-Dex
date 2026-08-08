#!/usr/bin/env bash
# Stage 3: static FFmpeg 8.1.2 for aarch64-windows-gnu (zig)
# Mirror of scrcpy's app/deps/ffmpeg.sh, adapted to aarch64 + zig.
set -euo pipefail
ROOT="${ROOT:-/tmp/adx-arm64}"
PREFIX="$ROOT/prefix"
SRC="$ROOT/src"
BUILD="$ROOT/build"
ZIG="${ZIG:-/tmp/zig/zig}"

if [ ! -d "$SRC/ffmpeg-8.1.2" ]; then
  curl -sL -o "$SRC/ffmpeg.tar.xz" "https://ffmpeg.org/releases/ffmpeg-8.1.2.tar.xz"
  tar xJf "$SRC/ffmpeg.tar.xz" -C "$SRC"
fi

BD="$BUILD/ffmpeg"
rm -rf "$BD"
mkdir -p "$BD"
cd "$BD"

export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig"
export CFLAGS="-O2 -I$PREFIX/include"
export LDFLAGS="-L$PREFIX/lib"

"$SRC/ffmpeg-8.1.2/configure" \
    --prefix="$PREFIX" \
    --pkg-config-flags=--static \
    --extra-cflags="$CFLAGS" \
    --extra-ldflags="$LDFLAGS" \
    --disable-programs \
    --disable-doc \
    --disable-swscale \
    --disable-avfilter \
    --disable-network \
    --disable-everything \
    --disable-vulkan \
    --disable-vaapi \
    --disable-vdpau \
    --disable-avdevice \
    --enable-swresample \
    --enable-libdav1d \
    --enable-decoder=h264 \
    --enable-decoder=hevc \
    --enable-decoder=av1 \
    --enable-decoder=vp8 \
    --enable-decoder=vp9 \
    --enable-decoder=libdav1d \
    --enable-decoder=pcm_s16le \
    --enable-decoder=opus \
    --enable-decoder=aac \
    --enable-decoder=flac \
    --enable-decoder=png \
    --enable-protocol=file \
    --enable-demuxer=image2 \
    --enable-parser=png \
    --enable-zlib \
    --enable-muxer=matroska \
    --enable-muxer=mp4 \
    --enable-muxer=opus \
    --enable-muxer=flac \
    --enable-muxer=wav \
    --enable-static \
    --disable-shared \
    --enable-cross-compile \
    --target-os=mingw32 \
    --arch=aarch64 \
    --cc="$ZIG cc -target aarch64-windows-gnu" \
    --cxx="$ZIG c++ -target aarch64-windows-gnu" \
    --ar="$ZIG ar" \
    --ranlib="$ZIG ranlib" \
    --strip="$ZIG strip" \
    --windres="$ROOT/bin/windres" \
    || { echo "=== configure failed; check config.log tail ==="; tail -40 config.log; exit 1; }

make -j"$(nproc)" V=0
make install

echo "=== ffmpeg install ==="
ls -la "$PREFIX/lib"/libav* "$PREFIX/lib"/pkgconfig/libav*.pc 2>&1
