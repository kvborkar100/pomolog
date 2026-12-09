#!/bin/bash
# Packages build/Pomodoro.app into build/Pomodoro-<version>.dmg with a drag-to-
# Applications layout, plus a SHA-256 checksum file. Run ./build_app.sh first.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-$(tr -d '[:space:]' < VERSION)}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
APP="build/Pomodoro.app"
DMG="build/Pomodoro-${VERSION}.dmg"
[ -d "$APP" ] || { echo "error: $APP not found; run ./build_app.sh first" >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

rm -f "$DMG"
echo "▸ Creating ${DMG}…"
hdiutil create -volname "Pomodoro" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null

if [ "$SIGN_IDENTITY" != "-" ]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
fi

( cd build && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256" )
echo "✓ $DMG ($(du -h "$DMG" | cut -f1))"
cat "${DMG}.sha256"
