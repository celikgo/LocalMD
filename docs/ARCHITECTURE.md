# Architecture

LocalMD is a native macOS application built with Swift Package Manager. SwiftUI and AppKit own application state, file selection, keyboard commands, and the desktop window. A contained WebKit view renders document content using local JavaScript and CSS. There is no HTTP server and no browser tab.

## Layers

| Layer | Responsibility | Must not do |
| --- | --- | --- |
| `LocalMDCore` | Bounded UTF-8 loading, directory model, literal search, canonical path policy | UI work or source file writes |
| `LocalMDApp` | File/folder grants, tab/session state, native UI, renderer bridge | Evaluate document scripts or silently open external URLs |
| `Renderer` | Parse/sanitize Markdown, code/math/diagram rendering, headings, rendered text search | Fetch remote resources or gain general filesystem access |
| `Packaging` / `scripts` | App metadata, resource copying, signing, artifact assembly | Download dependencies at application runtime |

## Data flow

1. The user opens files or a folder using native UI, Finder, or a drop.
2. Core validates the file type, byte limit, and UTF-8 encoding.
3. The app keeps the document in memory and assigns a resource token to its rendering context.
4. A typed JSON payload crosses the WebKit bridge. Text is passed as data, not interpolated into executable script source.
5. The renderer parses Markdown, sanitizes the output, and builds the heading outline. Diagram and math rendering use bundled code.
6. Images use token-bound custom-scheme requests. Native resolution canonicalizes paths and checks containment before reading supported resources.
7. Renderer messages expose navigation, heading metadata, search feedback, and user-requested code copying. Native code validates link destinations before opening another document or asking to open a browser; a code-copy action writes the selected code block to the macOS clipboard.

The web view uses an ephemeral data store. The application does not serialize document contents or opened paths. User interface preferences may be stored separately from document state; this must never grow into implicit document caching.

## Navigation model

The app supports multiple read-only documents in a single native window. Opening a folder makes its supported files available in a bounded explorer; build/dependency and hidden directories are skipped. Relative links work within the approved resource root. Heading links stay inside the current document. Remote resources never load inside the renderer.

Plain text and MDX take a text-only path. MDX imports, JavaScript expressions, and React components are never evaluated. Source mode displays the original decoded text rather than round-tripping rendered HTML.

The selected file is watched for external edits. Reload replaces the in-memory preview only after a successful read; if a file moves or becomes unreadable, the current preview remains available and the app reports the failure. This supports reading alongside an editor without introducing a save path.

## Search

Search is literal, with case and whole-word options, avoiding the cost and ambiguity of arbitrary regular expressions. Core reports UTF-16 ranges for native text views and line excerpts. The renderer marks visible text matches without executing or rewriting document HTML. The search UI supports next/previous navigation and no-match feedback.

## Runtime dependencies

The Swift package has no third-party native package dependency. Renderer dependencies are pinned by `package-lock.json`, bundled during development, and committed under app resources. Their licenses ship with the resource bundle. The installed app does not require Node.js, npm, or a compiler.

## Verification

Core tests cover filesystem and search behavior. Renderer tests cover supported Markdown and malicious input. `scripts/check.sh` runs both suites, rebuilds the renderer, builds the native app, and checks bundle metadata/signing. Native rendering and interaction also require a visual smoke check on macOS. See [RELEASING.md](RELEASING.md).
