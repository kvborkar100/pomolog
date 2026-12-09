#!/bin/bash
# Builds Pomodoro.app from the SwiftPM executable. No Xcode required: only the
# Swift toolchain (Command Line Tools) is needed.
#
#   ./build_app.sh                     release, universal (arm64 + x86_64), ad-hoc signed
#   ./build_app.sh debug               debug build
#
# Environment:
#   VERSION=1.2.3          version stamped into Info.plist (default: ./VERSION)
#   ARCHS=native           build only for this machine's architecture
#   SIGN_IDENTITY="Developer ID Application: …"   sign for distribution (default "-" = ad-hoc)
set -euo pipefail
cd "$(dirname "$0")"

APP="Pomodoro"
BUNDLE="build/${APP}.app"
CONFIG="${1:-release}"
VERSION="${VERSION:-$(tr -d '[:space:]' < VERSION)}"
ARCHS="${ARCHS:-universal}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

ARCH_FLAGS=()
if [ "$ARCHS" = "universal" ] && [ "$CONFIG" = "release" ]; then
    ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

echo "▸ Compiling ${APP} ${VERSION} (${CONFIG}, ${ARCHS})…"
swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN="$(swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)/${APP}"

echo "▸ Assembling app bundle…"
rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$BIN" "$BUNDLE/Contents/MacOS/${APP}"
cp Resources/Info.plist "$BUNDLE/Contents/Info.plist"
cp Resources/AppIcon.icns "$BUNDLE/Contents/Resources/AppIcon.icns"
/usr/libexec/PlistBuddy \
    -c "Set :CFBundleShortVersionString ${VERSION}" \
    -c "Set :CFBundleVersion ${VERSION}" \
    "$BUNDLE/Contents/Info.plist"

if [ "$SIGN_IDENTITY" = "-" ]; then
    echo "▸ Ad-hoc signing (not notarized: Gatekeeper will warn on first launch)…"
    codesign --force --deep --sign - "$BUNDLE"
else
    echo "▸ Signing with: ${SIGN_IDENTITY}"
    codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" "$BUNDLE"
fi
codesign --verify --deep --strict "$BUNDLE"

echo "✓ Built $BUNDLE ($(lipo -archs "$BUNDLE/Contents/MacOS/${APP}"))"
echo "  Run it:   open \"$BUNDLE\""
