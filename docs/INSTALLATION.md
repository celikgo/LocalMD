# Installing LocalMD

LocalMD requires **macOS 14 Sonoma or newer**. Downloaded apps include everything needed to read Markdown; no browser, runtime server, Node.js, or Xcode is required.

## Download the app

1. Open [LocalMD Releases](https://github.com/celikgo/LocalMD/releases).
2. Choose an archive for your processor. In **Apple menu → About This Mac**, look for **Chip** or **Processor**.

| Your Mac | Download |
| --- | --- |
| Apple Silicon, such as Apple M1, M2, M3, or later | `LocalMD-<version>-arm64.zip` |
| Intel processor | `LocalMD-<version>-x86_64.zip` |

3. Double-click the ZIP in Finder to extract it.
4. Drag **LocalMD.app** to **Applications**.
5. Open LocalMD, then use **⌘O** for a file or **⇧⌘O** for a documentation folder. You can also choose LocalMD from a Markdown file's **Open With** menu.

Version 0.x releases are prereleases. The initial 0.1.1 app is **ad-hoc signed, not Developer ID signed or notarized**. The release notes state the signing status of each published version.

## First launch and Gatekeeper

macOS may block an unnotarized download because it cannot verify the developer. After attempting to open LocalMD, inspect **System Settings → Privacy & Security** for the app-specific **Open Anyway** option. Use that option only when you trust the source of the downloaded archive. See [Apple's guidance on opening apps safely](https://support.apple.com/en-us/102445).

This is a per-app approval; disabling Gatekeeper globally is unnecessary. Organization-managed Macs may prohibit unnotarized apps. If that applies, use an approved source-build workflow or a future Developer ID signed and notarized release.

## Verify a download

Each archive has a matching `.zip.sha256` asset. Download both into the same directory, then run:

```sh
cd ~/Downloads
shasum -a 256 -c LocalMD-0.1.1-arm64.zip.sha256
```

Use your downloaded version and processor suffix. The result should end in `OK`. A checksum detects corruption or a mismatch with the published asset; it is not a substitute for trusting the repository or verifying an Apple developer signature.

## Build from source

Requires an Xcode toolchain with Swift 6.0 or newer. The renderer is committed, so this build does not require npm or package downloads.

```sh
git clone https://github.com/celikgo/LocalMD.git
cd LocalMD
bash scripts/build-app.sh
open dist/LocalMD.app
```

The source build targets your current architecture and produces an ad-hoc-signed app. To work on the renderer or run the complete test suite, install Node.js 24.15+ and run `npm ci`, then `bash scripts/check.sh`.

## Updates and removal

LocalMD has no automatic updater. Quit the app, download a newer matching archive from Releases, and replace the app in Applications. Your Markdown documents are never copied into an application library or modified.

To remove LocalMD, quit it and move LocalMD.app to Trash. Appearance and reading-size preferences may remain in macOS user preferences; the app keeps no application-managed document history or content cache.
