# LocalMD

**Your repository's docs, with room to read.**

A local macOS Markdown reader for software engineers. Open a README, browse a documentation folder, follow relative links, and find the line you need without leaving a desktop app. Your files stay on your Mac.

LocalMD is an original MIT-licensed implementation inspired by [Markdown Live Preview](https://github.com/tanabe/markdown-live-preview). It is designed as a native reading tool rather than a browser editor.

## Install

Download a ZIP from [GitHub Releases](https://github.com/celikgo/LocalMD/releases): choose **arm64** for Apple Silicon or **x86_64** for Intel, unzip it, and move **LocalMD.app** to **Applications**. Requires **macOS 14+**. No Node.js or Xcode installation is needed to run the downloaded app.

The initial **0.1.1 prerelease is ad-hoc signed and not notarized**. See the [installation guide](docs/INSTALLATION.md) for first-launch approval, checksums, and building from source. LocalMD does not check for updates automatically.

## What it does

- Native macOS window, file picker, menus, keyboard shortcuts, and Finder file opening.
- Folder explorer, file filtering, multiple document tabs, and a heading outline.
- Find in the current document with next/previous, case-sensitive, and whole-word matching.
- Read rendered Markdown or inspect the original source without modifying the file.
- GitHub-style tables, checklists, fenced code highlighting, footnotes, KaTeX math, and Mermaid diagrams.
- One-click copy for fenced code blocks and GitHub-style note/warning callouts.
- Relative Markdown links and local images within the opened document's permitted folder.
- Automatic refresh when the current file changes in your editor.
- Light/dark appearance and adjustable reading size.
- Bundled rendering assets: no localhost server, account, analytics, CDN, or runtime package download.

`.md`, `.markdown`, `.mdown`, and `.mkd` render as Markdown. `.txt` and `.mdx` open as source text; JSX is never executed. Files must be UTF-8 and at most 10 MiB. Large dependency/build directories are excluded from the explorer.

## Build and run

Requires **macOS 14+** and an installed Xcode toolchain with **Swift 6.0+**. The checked-in renderer is ready to use; Node is needed only to rebuild its assets or run its tests.

```sh
git clone https://github.com/celikgo/LocalMD.git
cd LocalMD
bash scripts/build-app.sh
open dist/LocalMD.app
```

Open `examples/README.md` for a synthetic technical document demonstrating the supported Markdown features. Use **File → Open Folder** to browse the example directory.

For development:

```sh
# Node.js 24.15+ / npm
npm ci
npm run build

# Core + renderer tests, release build, and package checks
bash scripts/check.sh
```

The resulting `dist/LocalMD.app` is ad-hoc signed for local development. It is **not notarized**. Optional Developer ID signing and notarization are documented in [release instructions](docs/RELEASING.md). To build an Intel binary on a supported SDK, pass `BUILD_ARCH=x86_64`; the default is your Mac's architecture.

`scripts/verify-app.sh` copies the finished app to a temporary location and checks that its resources resolve from inside the copied app. If your development environment already runs inside a sandbox and SwiftPM's nested sandbox fails, opt in to `SWIFTPM_DISABLE_SANDBOX=1`; normal builds retain SwiftPM's default sandbox.

## Keyboard shortcuts

| Action | Shortcut |
| --- | --- |
| Open file / folder | ⌘O / ⇧⌘O |
| Find in document | ⌘F |
| Next / previous match | ⌘G / ⇧⌘G |
| Close tab | ⌘W |
| Reload from disk | ⌘R |
| Reveal in Finder | ⇧⌘R |
| Toggle explorer / outline | ⌃⌘S / ⌃⌘T |
| Increase / decrease reading size | ⌘+ / ⌘− |
| Reset reading size | ⌘0 |

## Privacy and trust boundaries

LocalMD reads files and never edits them. Document contents and opened paths are held in memory, with no application-managed content cache, recent-file database, telemetry, or cloud sync. Rendering uses a nonpersistent WebKit data store. macOS can still use system facilities such as swap and diagnostics.

Remote resources inside documents are blocked, including tracking images. External links require a deliberate click and confirmation before opening your default browser. Local resources are resolved against an approved folder after symlink resolution. This development build does not enable the macOS App Sandbox; the renderer's resource boundary and the application process's OS permissions are distinct. Read the [security model](SECURITY.md) before using sensitive documents.

## Project structure

```text
Sources/LocalMDCore/              File access, tree scanning, search, path policy
Sources/LocalMDApp/               SwiftUI/AppKit shell and WebKit bridge
Sources/LocalMDApp/Resources/     Bundled offline renderer
Renderer/                        Renderer source and tests
Tests/LocalMDCoreTests/           Domain and filesystem tests
Packaging/                       App metadata and code-native icon
scripts/                         Validation, app assembly, ZIP/DMG packaging
```

See [architecture](docs/ARCHITECTURE.md), [contribution guide](CONTRIBUTING.md), and [upstream assessment](docs/UPSTREAM.md). This is a document reader, with no editing, terminal execution, MDX evaluation, or plugin execution.

## License

[MIT](LICENSE). Bundled renderer dependencies retain their licenses in `Sources/LocalMDApp/Resources/Renderer/THIRD_PARTY_NOTICES.txt`.
