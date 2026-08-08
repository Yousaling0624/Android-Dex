# Native ARM64 Windows build for Android-DEX

This directory recompiles the one piece that matters for Windows ARM64 — the
**scrcpy** client (the H.264/HEVC/AV1 decoder, i.e. the heavy CPU work) — as a
native ARM64 binary, and repackages the official Android-DEX release with it.

See [doc/ARM64.md](../doc/ARM64.md) for the full story (why only scrcpy is
native, the v4.0 version pin, what can't be done yet).

## Layout

| File | Purpose |
| :--- | :--- |
| `build.sh` | orchestrates the whole chain, downloads Zig |
| `cross.txt` | meson cross-file: `aarch64-windows-gnu` via zig |
| `windres` | shim so scrcpy's `.rc` icon/manifest builds for ARM64 |
| `stages/stage-zlib.sh` | static zlib (meson wrap) |
| `stages/stage-dav1d.sh` | static dav1d 1.5.3 |
| `stages/stage-ffmpeg.sh` | static FFmpeg 8.1.2 |
| `stages/stage-sdl.sh` | static SDL3 3.4.12 (cmake) |
| `stages/stage-scrcpy.sh` | scrcpy v4.0 client, static, prebuilt server |
| `repack.sh` | swap the ARM64 exe into a copy of the official bundle |

## Requirements (build host)

Linux x64 with `gcc` (FFmpeg's host tools), `cmake`, `ninja`, `meson`, and
`python3`. Zig is downloaded automatically by `build.sh`.

## Usage

```bash
# 1. unzip the official Windows release somewhere
python3 -m zipfile -e Android_Dex_Windows.zip /tmp/adx_win

# 2. build the ARM64 scrcpy.exe (10–25 min)
RELEASE_DIR=/tmp/adx_win/Android_Dex ./build.sh

# 3. repack: output -> dist/Android_Dex_Windows_ARM64.zip
RELEASE_ZIP=/tmp/adx_win.zip ./repack.sh
```

The same steps run in CI: `.github/workflows/arm64-build.yml`.
