# Security policy

LocalMD treats Markdown, HTML, diagrams, links, and images as untrusted input. Its security model focuses on offline rendering, read-only file access, and explicit navigation.

## What is protected

- Native loading reads UTF-8 files up to 10 MiB and never writes to the source.
- The renderer has no shell or general-purpose filesystem bridge.
- A custom `localmd:` URL scheme serves bundled assets and permitted local resources. Canonical path checks reject traversal and symlink escapes from the approved root.
- An explicitly opened folder defines the resource root. For a single document, its parent directory defines the root for relative documents and images. Choosing a file therefore permits the renderer to request supported local resources in that directory, not just the selected file.
- The web view uses nonpersistent storage and a restrictive Content Security Policy. Network resource loads are blocked; images cannot fetch remote tracking URLs. JavaScript required for Markdown rendering is bundled with the app.
- HTML is sanitized, scripts and embedded frames are removed, and Mermaid uses strict security mode. MDX is displayed as text, never evaluated.
- External links are handed to macOS only following a user click and confirmation.
- Opened content and paths are not stored by application-managed history, analytics, or a document cache.

## Boundaries and limitations

The development app is ad-hoc signed, not notarized, and does not use the macOS App Sandbox. Native code runs with the launching user's permissions. The path policy limits renderer requests; it is not an OS-level file permission boundary. Public distribution should use a Developer ID identity and notarization.

The application does not control system swap, screen capture, accessibility services, backups, crash diagnostics, or a compromised OS. Offline rendering is one property of the tool; it is not a regulatory compliance certification.

There are practical resource limits on file size, folder scanning, and rendering. Parser/rendering dependencies remain part of the attack surface, including native WebKit and image decoders. Keep macOS and bundled dependencies updated.

## Reporting a vulnerability

Use the repository's private GitHub vulnerability reporting if the maintainers enable it. Do not publish confidential file contents, working exploit payloads, or access credentials in a public issue. If private reporting is unavailable, open a minimal issue requesting a private contact channel without exploit details.

Until a stable release and maintenance policy are established, fixes target the latest source revision. Contributors should include synthetic regression cases for security fixes and avoid logging full document text or paths.
