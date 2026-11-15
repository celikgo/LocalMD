#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
APP="${APP_PATH:-$ROOT/dist/LocalMD.app}"
test -d "$APP" || { echo "Build the app first: bash scripts/build-app.sh" >&2; exit 1; }
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
PACKAGE_ARCH="${PACKAGE_ARCH:-$(uname -m)}"
OUTPUT="$ROOT/dist/LocalMD-$VERSION-$PACKAGE_ARCH.dmg"
STAGING="$(mktemp -d "$ROOT/dist/.LocalMD-dmg.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
cp -R "$APP" "$STAGING/LocalMD.app"
cp LICENSE "$STAGING/LICENSE.txt"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname LocalMD -srcfolder "$STAGING" -format UDZO -ov "$OUTPUT"
echo "Created $OUTPUT"
