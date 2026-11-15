# Why this is an original desktop implementation

The requested reference is [tanabe/markdown-live-preview](https://github.com/tanabe/markdown-live-preview), a small browser-based live Markdown editor under MIT.

Its [application source](https://github.com/tanabe/markdown-live-preview/blob/main/src/main.js) combines Monaco editing, Markdown conversion, Mermaid rendering, editor state, and browser interactions. It restores editor content through browser storage. Its [package manifest](https://github.com/tanabe/markdown-live-preview/blob/main/package.json) describes a Vite web application with dependencies including Marked, DOMPurify, Mermaid, and Monaco.

That is a useful reference for Markdown preview behavior. The requested product, however, needs native macOS file handling, read-only repository navigation, explicit local-resource authorization, and an offline packaged runtime. A fork would preserve a browser editor's state and deployment model while most application code needed replacement.

LocalMD therefore uses an independent SwiftUI/AppKit desktop shell and a small, isolated renderer. No upstream source files are copied. The reference project is credited here; renderer dependencies ship with their own notices. The use of an embedded WebKit rendering surface does not launch a browser or an HTTP server: desktop navigation and filesystem boundaries remain native application responsibilities.

Reference review: 15 November 2026. Upstream can change after this review.
