#!/usr/bin/env bash
# Repack the official Android_Dex_Windows.zip with the native ARM64 scrcpy.exe.
#
# Usage:
#   REPACK_RELEASE=/path/to/Android_Dex_Windows.zip ./arm64-build/repack.sh
#
# What is replaced:
#   Build_copy/adb-windows/scrcpy.exe   <- ARM64 static build (self-contained)
#
# Everything else is kept as-is:
#   - Android_Dex.exe / flutter_windows.dll / data/ ...   x64 (run under Win11 ARM64 emulation)
#   - adb.exe (32-bit) + AdbWinApi/UsbApi.dll             emulated
#   - Build_copy/*.jar, Build_copy/adb-windows/scrcpy-server  arch-independent
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

RELEASE_ZIP="${RELEASE_ZIP:-${1:-/tmp/adx_win.zip}}"
[ -f "$RELEASE_ZIP" ] || { echo "release zip not found: $RELEASE_ZIP"; exit 1; }

SCRCPY_ARM64="${SCRCPY_ARM64:-/tmp/adx-arm64/out/scrcpy.exe}"
[ -f "$SCRCPY_ARM64" ] || { echo "ARM64 scrcpy.exe not found at $SCRCPY_ARM64"; exit 1; }

file "$SCRCPY_ARM64" | grep -q "ARM64" || {
  echo "error: $SCRCPY_ARM64 is not an ARM64 binary"; file "$SCRCPY_ARM64"; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
echo "==> extracting release"
python3 -m zipfile -e "$RELEASE_ZIP" "$WORK"

echo "==> replacing scrcpy.exe"
install -m 755 "$SCRCPY_ARM64" \
  "$WORK/Android_Dex/Build_copy/adb-windows/scrcpy.exe"

OUT="$SCRIPT_DIR/../dist/Android_Dex_Windows_ARM64.zip"
mkdir -p "$(dirname "$OUT")"
echo "==> creating $OUT"
# python3 3.14's `zipfile -c` roots entries at os.path.basename(path), so
# passing $WORK would bake the temp-dir name into every archive path. Walk
# $WORK ourselves and write entries relative to it instead.
python3 - "$OUT" "$WORK" <<'EOF'
import os, sys, zipfile
out, work = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as zf:
    for dirpath, dirnames, filenames in os.walk(work):
        for name in filenames:
            path = os.path.join(dirpath, name)
            zf.write(path, os.path.relpath(path, work))
EOF
ls -lh "$OUT"
