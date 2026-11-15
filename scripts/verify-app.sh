#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-$ROOT/dist/LocalMD.app}"
[[ -d "$APP" ]] || { echo "App bundle not found: $APP" >&2; exit 1; }
APP="$(cd "$APP" && pwd -P)"
test -x "$APP/Contents/MacOS/LocalMD"
test -s "$APP/Contents/Resources/AppIcon.icns"
plutil -lint "$APP/Contents/Info.plist"
codesign --verify --deep --strict "$APP"

# A copied bundle must resolve its own resources independently of its location
# and the development checkout. The app's early diagnostic mode starts no UI.
STAGING="$(mktemp -d "${TMPDIR:-/tmp}/LocalMD-verify.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
cp -R "$APP" "$STAGING/LocalMD.app"
COPY="$(cd "$STAGING/LocalMD.app" && pwd -P)"
RESOLVED="$(cd "$STAGING" && "$COPY/Contents/MacOS/LocalMD" --verify-resources)"
[[ -d "$RESOLVED" ]] || { echo "App resource diagnostic returned an invalid directory: $RESOLVED" >&2; exit 1; }
RESOLVED="$(cd "$RESOLVED" && pwd -P)"
[[ "$RESOLVED" == "$COPY/Contents/Resources/"*.bundle ]] || {
  echo "App resolved resources outside its copied bundle: $RESOLVED" >&2
  exit 1
}
RESOURCE_ROOT="$RESOLVED"
if [[ -d "$RESOLVED/Contents/Resources" ]]; then RESOURCE_ROOT="$RESOLVED/Contents/Resources"; fi
for RESOURCE in Renderer/index.html Renderer/renderer.js Renderer/reader.css Renderer/katex.min.css Renderer/THIRD_PARTY_NOTICES.txt Welcome.md; do
  test -s "$RESOURCE_ROOT/$RESOURCE" || { echo "Missing packaged resource: $RESOURCE" >&2; exit 1; }
done
echo "Verified self-contained app resources."
