#!/usr/bin/env bash
# Run this from your PC. It will connect to the watch via adb and try to open a ReSukiSU root shell.
# Usage: ./scripts/adb-root.sh [device-spec]
# Example: ./scripts/adb-root.sh        # uses default adb device
# Example: ./scripts/adb-root.sh 192.168.1.50:5555

set -euo pipefail

DEVICE_ARG="${1:-}"
ADB="adb"
if [ -n "$DEVICE_ARG" ]; then
  ADB="adb -s $DEVICE_ARG"
fi

echo "Checking for connected device..."
$ADB devices

echo "Attempting to locate libksud.so in installed packages..."
# This block runs on the device and prints a path to libksud.so if found.
KSUD_PATH="$($ADB shell <<'SH'
KSUD=""
for PKG in $(pm list packages | cut -d: -f2); do
  LIB="$(dumpsys package "$PKG" 2>/dev/null | sed -n 's/.*legacyNativeLibraryDir=//p' | head -1)"
  [ -z "$LIB" ] && LIB="$(dumpsys package "$PKG" 2>/dev/null | sed -n 's/.*nativeLibraryDir=//p' | head -1)"
  for CAND in "$LIB/arm/libksud.so" "$LIB/arm64/libksud.so" "$LIB/libksud.so"; do
    if [ -x "$CAND" ]; then
      echo "$CAND"
      exit 0
    fi
  done
done
echo ""
exit 0
SH
)"]

if [ -z "$KSUD_PATH" ]; then
  echo "libksud.so not found by package scan. You can install a compatible ReSukiSU Manager APK (ARM/ARMv7) or try to locate libksud.so manually."
  exit 1
fi

echo "Found libksud.so at: $KSUD_PATH"
echo "Opening root shell (this will run on the watch). Press Ctrl+C to exit."
# Start a root shell via libksud.so debug command
$ADB shell "$KSUD_PATH debug su -g"
