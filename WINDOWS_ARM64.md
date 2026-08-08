# Windows ARM64 Build

This fork provides a **Windows ARM64 package** of Android DEX. The official
release ships x64 binaries only; on Windows 11 ARM64 devices they run under
emulation. This package keeps the app fully working and gives the scrcpy
mirroring stack **native ARM64 speed**.

## Download

Build the package from the GitHub Actions workflow:

1. Open **Actions → Build Windows ARM64 package**.
2. Click **Run workflow** (or push to the `feature/windows-arm64` branch).
3. Download the `Android_Dex_Windows_ARM64` artifact and extract it.

You can also build it locally, see [Building](#building).

## What's inside

The package is the official `Android_Dex_Windows.zip` with only the native
scrcpy tools under `Build_copy/adb-windows/` swapped for native ARM64 builds:

| File | Official | ARM64 package |
| :--- | :--- | :--- |
| `Build_copy/adb-windows/scrcpy.exe` | x64 | **native ARM64** (cross-compiled v4.1) |
| `.../avcodec-62.dll`, `avformat-62.dll`, `avutil-60.dll`, `swresample-6.dll` | x64 | **native ARM64** (BtbN winarm64) |
| `.../SDL3.dll` | x64 | **native ARM64** |
| `.../libusb-1.0.dll` | x64 | removed (unused: USB attached mode is not used) |
| `.../adb.exe`, `AdbWinApi.dll`, `AdbWinUsbApi.dll` | x86 | unchanged (run fine under emulation) |
| `.../scrcpy-server`, `scrcpy-noconsole.vbs`, icons | arch-independent | unchanged |
| Everything else (`Android_Dex.exe`, Flutter DLLs, `data/app.so`, JARs, APK) | x64 | unchanged (x64 shell runs under Windows 11 ARM64 emulation) |

> Why not a full native ARM64 app? The Flutter app source is private, so the
> x64 shell cannot be rebuilt for ARM64. scrcpy is the only native component
> worth rebuilding — it decodes and renders the video stream, which is exactly
> where emulation costs the most.

## Requirements

- Windows 11 on ARM64 (24H2 or later recommended)
- Same Android device requirements as the official release (Android 8.0+,
  USB debugging or wireless debugging)

## Building

The build cross-compiles scrcpy for `aarch64-windows-gnu` on a Linux host
using [zig](https://ziglang.org) — no Windows or ARM64 hardware needed.

Prerequisites (e.g. `ubuntu-latest`):

```sh
sudo apt-get install -y pkg-config unzip python3 python3-pip python3-venv
python3 -m venv ~/venv && ~/venv/bin/pip install meson ninja
export PATH="$HOME/venv/bin:$PATH"
```

Build:

```sh
tools/build_arm64_package.sh
```

The script downloads everything (zig 0.16.0, scrcpy v4.1 source, BtbN
`ffmpeg-n8.1-latest-winarm64-gpl-shared-8.1`, SDL3 3.4.14 arm64 runtime + VC
devel, the official `Android_Dex_Windows.zip`) and outputs:

```
build-arm64/dist/Android_Dex_Windows_ARM64.zip
```

### How the cross-compile works

- **Compiler**: `zig cc -target aarch64-windows-gnu` (clang + lld) — the
  wrapper scripts live in `tools/arm64/` (`zigcc`, `zig-ar`, `zig-ranlib`,
  `zig-strip`, `zig-rc`), wired up through `tools/arm64/cross_arm64.txt`.
- **Meson flags**: `--buildtype=release --strip -Db_lto=true
  -Dcompile_server=false -Dportable=true -Dusb=false` (matches the official
  build script; `compile_server=false` keeps the arch-independent
  `scrcpy-server` from the official zip).
- **Libraries**: zig's lld links the MSVC-format import libraries directly —
  `avcodec.lib`/`avformat.lib`/`avutil.lib`/`swresample.lib` from BtbN's
  winarm64 build and `SDL3.lib` from the SDL3 VC devel package — with
  pkg-config resolving include/lib paths via the staged `.pc` files.
- **Resources**: `zig rc` (resinator) with `/:target aarch64` +
  `/:output-format coff` produces an ARM64 COFF resource object.

### Verification

The script checks the produced `scrcpy.exe` is a PE32+ ARM64 binary
(`file(1)` says `PE32+ executable (ARM64)`) and that its DLL imports match the
ARM64 DLLs bundled into the package.
