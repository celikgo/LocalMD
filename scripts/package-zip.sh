#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
APP="${APP_PATH:-$ROOT/dist/LocalMD.app}"
test -d "$APP" || { echo "Build the app first: bash scripts/build-app.sh" >&2; exit 1; }
bash scripts/verify-app.sh "$APP"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
PACKAGE_ARCH="${PACKAGE_ARCH:-$(uname -m)}"
OUTPUT="$ROOT/dist/LocalMD-$VERSION-$PACKAGE_ARCH.zip"
# ditto preserves the bundle's symlinks, executable bits, and macOS metadata.
ditto -c -k --sequesterRsrc --keepParent "$APP" "$OUTPUT"
(cd "$ROOT/dist" && shasum -a 256 "$(basename "$OUTPUT")") > "$OUTPUT.sha256"
echo "Created $OUTPUT"
