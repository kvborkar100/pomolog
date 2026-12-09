#!/bin/bash
# Notarizes and staples a signed DMG. Needs a paid Apple Developer account.
#   APPLE_ID, APPLE_TEAM_ID, APPLE_APP_PASSWORD (app-specific password)
# Usage: scripts/notarize.sh build/Pomodoro-1.0.0.dmg
set -euo pipefail
DMG="${1:?usage: notarize.sh <dmg>}"
: "${APPLE_ID:?}" "${APPLE_TEAM_ID:?}" "${APPLE_APP_PASSWORD:?}"
xcrun notarytool submit "$DMG" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
    --password "$APPLE_APP_PASSWORD" --wait
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
