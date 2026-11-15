#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
CONFIGURATION="${CONFIGURATION:-release}"
SCRATCH_PATH="${SCRATCH_PATH:-$ROOT/.build}"
DESTINATION="${DESTINATION:-$ROOT/dist}"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$SCRATCH_PATH/ModuleCache}"
export SWIFTPM_MODULECACHE_OVERRIDE="${SWIFTPM_MODULECACHE_OVERRIDE:-$SCRATCH_PATH/ModuleCache}"
mkdir -p "$CLANG_MODULE_CACHE_PATH" "$DESTINATION"

# Committed renderer assets make Node optional for native builds.
test -s Sources/LocalMDApp/Resources/Renderer/renderer.js || {
  echo "Missing bundled renderer. Run npm ci && npm run build first." >&2
  exit 1
}

BUILD_ARGUMENTS=(--configuration "$CONFIGURATION" --scratch-path "$SCRATCH_PATH")
if [[ "${SWIFTPM_DISABLE_SANDBOX:-0}" == "1" ]]; then BUILD_ARGUMENTS+=(--disable-sandbox); fi
if [[ -n "${BUILD_ARCH:-}" ]]; then BUILD_ARGUMENTS+=(--arch "$BUILD_ARCH"); fi
swift build "${BUILD_ARGUMENTS[@]}" --product LocalMD
BIN_DIR="$(swift build "${BUILD_ARGUMENTS[@]}" --show-bin-path)"
APP="$DESTINATION/LocalMD.app"
STAGING="$(mktemp -d "$DESTINATION/.LocalMD-build.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
mkdir -p "$STAGING/LocalMD.app/Contents/MacOS" "$STAGING/LocalMD.app/Contents/Resources"
cp "$BIN_DIR/LocalMD" "$STAGING/LocalMD.app/Contents/MacOS/LocalMD"
cp Packaging/Info.plist "$STAGING/LocalMD.app/Contents/Info.plist"

BUNDLE_COUNT=0
for BUNDLE in "$BIN_DIR"/*.bundle; do
  [[ -d "$BUNDLE" ]] || continue
  cp -R "$BUNDLE" "$STAGING/LocalMD.app/Contents/Resources/"
  BUNDLE_COUNT=$((BUNDLE_COUNT + 1))
done
if [[ "$BUNDLE_COUNT" -eq 0 ]]; then
  echo "Missing SwiftPM resource bundle in $BIN_DIR" >&2
  exit 1
fi

if [[ -f Packaging/AppIcon.icns ]]; then
  cp Packaging/AppIcon.icns "$STAGING/LocalMD.app/Contents/Resources/AppIcon.icns"
else
  swift Packaging/GenerateIcon.swift "$STAGING/AppIcon.iconset" "$STAGING/LocalMD.app/Contents/Resources/AppIcon.icns"
fi

plutil -lint "$STAGING/LocalMD.app/Contents/Info.plist"
codesign --force --deep --options runtime --sign "${SIGNING_IDENTITY:--}" "$STAGING/LocalMD.app"
codesign --verify --deep --strict "$STAGING/LocalMD.app"
bash scripts/verify-app.sh "$STAGING/LocalMD.app"
# Replace only this script's generated artifact after the new bundle is complete.
if [[ -e "$APP" ]]; then rm -rf "$APP"; fi
mv "$STAGING/LocalMD.app" "$APP"
echo "Built $APP"
echo "Launch with: open \"$APP\""
