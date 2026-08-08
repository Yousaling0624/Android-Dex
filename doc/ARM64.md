# Windows ARM64 Support

Android-DEX has no published Flutter/Dart source — the repos here are the
landing/docs pages, and only pre-built x64 binaries are released. This fork
therefore adapts the *release bundle* rather than recompiling the app.

## What you get

`Android_Dex_Windows_ARM64.zip` — the official Windows release, with one file
swapped:

| File | Official (x64) | This build | Notes |
| :--- | :--- | :--- | :--- |
| `Build_copy/adb-windows/scrcpy.exe` | x86-64 | **native ARM64** | recompiled from source, fully static |
| everything else | x86-64 / 32-bit / Java | unchanged | see below |

## Why only scrcpy.exe is native

Windows 11 ARM64 already emulates x64 and x86 applications. Every component
that runs under emulation keeps working, so the meaningful native-ARM64 win is
the part doing the heaviest CPU work:

- **scrcpy** decodes the H.264/HEVC/AV1 video stream from the phone — the
  dominant CPU cost. Its `scrcpy.exe` is recompiled from source as a native
  ARM64 binary, so the video decode runs at full speed with zero emulation.
- The **Flutter shell** (`Android_Dex.exe`, `flutter_windows.dll`, the plugins)
  stays x64 and runs under Win11's x64 emulation. It is *not* recompiled
  because its source is not public.
- **adb.exe** (32-bit x86) and the ADB USB DLLs stay as-is and run under
  emulation.
- All **Java JARs** and the **APK** (`AndroidDex-main-server.jar`,
  `scrcpy-server`, `AndroidDex.apk`) are architecture-independent bytecode and
  need no changes.

## scrcpy version pin

Android-DEX ships the stock, unmodified **scrcpy v4.0** server (the bundled
`Build_copy/adb-windows/scrcpy-server` is hash-identical to Genymobile's
official `scrcpy-server-v4.0`). scrcpy requires the client and server to match
versions, so the client is also built at **v4.0**.

## How the ARM64 scrcpy.exe is built

`arm64-build/` contains a fully reproducible, single-compiler build:

- **Zig 0.16** targets `aarch64-windows-gnu` (mingw-w64 ABI) — one toolchain
  for the whole chain, no CRT/ABI mismatches, no third-party ARM64 binaries.
- Static libraries, mirroring scrcpy's own `app/deps/*.sh` recipes:
  zlib → dav1d 1.5.3 → FFmpeg 8.1.2 → SDL3 3.4.12 → scrcpy v4.0.
- The result is a **fully static, self-contained `scrcpy.exe`** — it needs no
  `avcodec-62.dll` / `SDL3.dll` / etc. alongside it.
- `arm64-build/windres` is a shim: `zig rc` emits arch-neutral `.res`, which
  `lld-link` embeds as the `.rsrc` section for the ARM64 target (this is what
  lets scrcpy's Windows icon/manifest resource build for ARM64).
- `arm64-build/repack.sh` swaps the exe into a copy of the official bundle and
  writes `dist/Android_Dex_Windows_ARM64.zip`.

Build it yourself:

```bash
# on any Linux x64 machine
sudo apt install -y gcc cmake ninja-build
pip install --user meson

RELEASE_DIR=/path/to/extracted/Android_Dex ./arm64-build/build.sh
RELEASE_ZIP=/path/to/Android_Dex_Windows.zip ./arm64-build/repack.sh
```

## What is NOT possible (yet)

A **fully native ARM64 app** (ARM64 Flutter shell + ARM64 adb) cannot be built
without the upstream Flutter/Dart source. Upstream, the code that actually
implements the app is split across private/undocumented repos (only the docs
landing is public here). If you want a complete native port, please
[open an issue upstream](https://github.com/Shrey113/Android-Dex/issues) asking
the author to publish the Flutter source under a permissive license.

## Testing status

Built and verified (PE header, section layout, static linkage) on a Linux x64
host. **Not yet runtime-tested on actual Windows ARM64 hardware** — if you have
a Snapdragon X / Microsoft SQ3 machine, please report whether mirroring works
and whether the decode is smooth.
