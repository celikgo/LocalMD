# Building and releasing

## Local artifact

```sh
npm ci
bash scripts/check.sh
bash scripts/package-dmg.sh
```

For a ZIP archive, including in environments without disk-image services, run `bash scripts/package-zip.sh`. The ZIP preserves executable permissions and includes the complete app bundle; a SHA-256 sidecar is written alongside it.

`dist/LocalMD.app` includes its SwiftPM resources, icon, and document associations. The default build targets the current architecture; `BUILD_ARCH=x86_64 bash scripts/build-app.sh` builds Intel when the installed toolchain supports that target. Build and test each architecture on its own runner before shipping it.

The build runs `scripts/verify-app.sh`, which checks signatures and launches a no-window resource diagnostic from a temporary copy of the app. This confirms the copied app resolves its own resources instead of relying on SwiftPM's absolute build-directory fallback.

The default app uses an ad-hoc signature. A development build has no Developer ID provenance or notarization ticket. Do not label it notarized or tell users to disable Gatekeeper globally.

## GitHub release workflow

`.github/workflows/release.yml` runs on pushed `v*` tags and can also be dispatched manually for an **existing tag**. It checks that the tag matches `Packaging/Info.plist`, runs the complete test/build checks on Apple Silicon and Intel runners, verifies committed renderer output, and packages an architecture-specific ZIP and checksum.

A separate publish job downloads and verifies both archives before creating the GitHub release. Only that job has `contents: write`. Failed architecture checks prevent publication. Version 0.x and suffixed versions are prereleases; the initial `v0.1.0` is intentionally ad-hoc signed and unnotarized. Re-running against an existing published release fails instead of overwriting its assets.

```sh
# After checks pass and version metadata is committed and pushed:
git tag -a v0.1.0 -m 'LocalMD 0.1.0'
git push origin v0.1.0

# Or dispatch publication for a tag that already exists:
gh workflow run release.yml --ref main -f version=v0.1.0 -F prerelease=true
```

These commands publish a public release after checks pass. Push a new version tag for a new build; do not move an already published tag. The normal CI workflow continues to upload developer artifacts without publishing a release.

## Optional Developer ID signing and notarization

An Apple Developer account, a Developer ID Application certificate, and an App Store Connect **team API key** are needed for the optional automated signing path. Keep signing material outside the repository.

Configure these repository secrets using GitHub's encrypted secrets interface:

| Secret | Value |
| --- | --- |
| `MACOS_SIGNING_CERTIFICATE_P12` | Base64-encoded exported Developer ID Application `.p12` |
| `MACOS_SIGNING_CERTIFICATE_PASSWORD` | Password protecting the `.p12` |
| `MACOS_SIGNING_IDENTITY` | Full `Developer ID Application: … (TEAMID)` identity |
| `APPLE_NOTARY_KEY_P8` | Base64-encoded App Store Connect team API `.p8` key |
| `APPLE_NOTARY_KEY_ID` | The API key ID |
| `APPLE_NOTARY_ISSUER_ID` | The API issuer UUID |

Set repository variable `LOCALMD_SIGN_RELEASES=true` to enable signing for tag releases, or select `sign_and_notarize` when manually dispatching. Missing secrets fail the requested signed build rather than downgrading it to an unsigned release. The initial release does not enable this option.

`scripts/sign-and-notarize.sh` imports the certificate into an isolated temporary keychain, signs the app with hardened runtime and a secure timestamp, submits a ZIP to Apple, requires an `Accepted` result, staples the app, and assesses it with Gatekeeper. It deletes the temporary keychain and credentials on exit without changing the user's keychain search list. Final archives are created after stapling. No certificate or notarization claim is made unless these steps succeed.

For a local signing environment that already has an identity and a stored notary profile, the manual alternative is:

```sh
SIGNING_IDENTITY='Developer ID Application: Your Organization (TEAMID)' bash scripts/build-app.sh
bash scripts/package-dmg.sh

# Configure the keychain profile once with your organization credentials.
xcrun notarytool submit dist/LocalMD-0.1.0-arm64.dmg --keychain-profile localmd-notary --wait
xcrun stapler staple dist/LocalMD-0.1.0-arm64.dmg
xcrun stapler validate dist/LocalMD-0.1.0-arm64.dmg
spctl --assess --type open --context context:primary-signature --verbose dist/LocalMD-0.1.0-arm64.dmg
```

Adjust the filename for Intel builds. Re-run `codesign --verify --deep --strict dist/LocalMD.app` and validate a clean installation on each supported architecture. Default local builds and CI do not notarize; the release workflow does so only when explicitly configured.

## Release checklist

- Set `CFBundleShortVersionString` and `CFBundleVersion` in `Packaging/Info.plist`; update `CHANGELOG.md`.
- Run all checks and inspect example tables, fenced code, math, footnotes, diagrams, images, and relative links.
- Confirm native open/folder/drop, Finder opening, tabs, outline, source view, case/whole-word search, and no-match behavior.
- Confirm remote images/scripts stay blocked and external links require confirmation.
- Run `npm audit` when updating dependencies; investigate findings rather than blindly changing versions.
- Developer ID sign, notarize, staple, and test the public artifact on a clean Mac.
- Publish source, license notices, architecture-specific artifacts, SHA-256 hashes, and honest release notes.

See [GitHub's certificate setup documentation](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications) and [Apple's notarization documentation](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) for the account and certificate prerequisites.
