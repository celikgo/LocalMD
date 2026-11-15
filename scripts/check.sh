#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$ROOT/.build/ModuleCache}"
export SWIFTPM_MODULECACHE_OVERRIDE="${SWIFTPM_MODULECACHE_OVERRIDE:-$ROOT/.build/ModuleCache}"
mkdir -p "$CLANG_MODULE_CACHE_PATH"
SWIFT_ARGUMENTS=(--scratch-path .build)
if [[ "${SWIFTPM_DISABLE_SANDBOX:-0}" == "1" ]]; then SWIFT_ARGUMENTS+=(--disable-sandbox); fi
swift test "${SWIFT_ARGUMENTS[@]}"
npm test
npm run build
bash scripts/build-app.sh
bash scripts/verify-app.sh "${DESTINATION:-$ROOT/dist}/LocalMD.app"
echo "Core tests, renderer tests, and app packaging passed."
