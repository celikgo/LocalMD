#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${APP_PATH:-$ROOT/dist/LocalMD.app}"
test -d "$APP" || { echo "Build LocalMD.app first." >&2; exit 1; }
: "${MACOS_SIGNING_CERTIFICATE_P12:?Missing base64 Developer ID p12 certificate}"
: "${MACOS_SIGNING_CERTIFICATE_PASSWORD:?Missing p12 password}"
: "${MACOS_SIGNING_IDENTITY:?Missing Developer ID Application identity}"
: "${APPLE_NOTARY_KEY_P8:?Missing base64 App Store Connect team API key}"
: "${APPLE_NOTARY_KEY_ID:?Missing App Store Connect key ID}"
: "${APPLE_NOTARY_ISSUER_ID:?Missing App Store Connect issuer ID}"
[[ "$MACOS_SIGNING_IDENTITY" == "Developer ID Application:"* ]] || {
  echo "Use a Developer ID Application signing identity." >&2; exit 1;
}

STAGING="$(mktemp -d "${TMPDIR:-/tmp}/LocalMD-signing.XXXXXX")"
KEYCHAIN="$STAGING/signing.keychain-db"
KEYCHAIN_PASSWORD="$(openssl rand -hex 32)"
cleanup() {
  security delete-keychain "$KEYCHAIN" >/dev/null 2>&1 || true
  rm -rf "$STAGING"
}
trap cleanup EXIT
umask 077
printf '%s' "$MACOS_SIGNING_CERTIFICATE_P12" | base64 --decode > "$STAGING/certificate.p12"
printf '%s' "$APPLE_NOTARY_KEY_P8" | base64 --decode > "$STAGING/AuthKey.p8"
security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security set-keychain-settings -lut 21600 "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security import "$STAGING/certificate.p12" -k "$KEYCHAIN" -P "$MACOS_SIGNING_CERTIFICATE_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
security set-key-partition-list -S apple-tool:,apple: -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null

codesign --force --options runtime --timestamp --keychain "$KEYCHAIN" --sign "$MACOS_SIGNING_IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$STAGING/LocalMD-notarization.zip"
xcrun notarytool submit "$STAGING/LocalMD-notarization.zip" \
  --key "$STAGING/AuthKey.p8" --key-id "$APPLE_NOTARY_KEY_ID" --issuer "$APPLE_NOTARY_ISSUER_ID" \
  --wait --timeout 20m --output-format json > "$STAGING/result.json"
STATUS="$(/usr/bin/plutil -extract status raw -o - "$STAGING/result.json")"
[[ "$STATUS" == Accepted ]] || { echo "Apple notarization did not accept this app: $STATUS" >&2; exit 1; }
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose "$APP"
bash "$ROOT/scripts/verify-app.sh" "$APP"
echo "Developer ID signing, notarization, and stapling passed."
