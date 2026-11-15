# Offline document renderer

This directory is build-time JavaScript tooling for the native macOS application. It does not start a server and is not a separate browser application. Generated assets are committed under `Sources/LocalMDApp/Resources/Renderer`, so building the Swift application requires no npm installation or network access.

## Rebuild

Use a current supported Node LTS release (Node 24.15 or later, or Node 26). Run `npm ci`, `npm test`, and `npm run build` from the repository root. Exact dependency versions and integrity hashes are recorded in `package-lock.json`. The build includes third-party license texts and an inventory of packages contributing to the bundle. Tests use jsdom; the macOS application should additionally receive WebKit smoke tests for rendering and navigation.

## Bridge contract

The native host loads `localmd://app/index.html` and provides a `window.webkit.messageHandlers.localmd` message handler. Only the host can resolve scheme URLs to filesystem resources. The JavaScript API is:

```js
await window.localmd.render({
  content: '# Example',
  kind: 'markdown', // or plainText
  theme: 'light', // or dark
  fontSize: 16,
  documentToken: 'unique-native-document-token'
});
window.localmd.find({ query: 'Example', caseSensitive: false, wholeWord: true, index: 0 });
window.localmd.scrollToHeading('example');
window.localmd.setTheme('dark');
window.localmd.setFontSize(17);
```

Native messages are `ready`, `rendered` (with `documentToken` and `headings`), `search` (with `total`, zero-based `index`, and `limited`), `link` (with original `href`), `copy` (with original code block `text`, only after a user click), and `error` (with a user-safe message). `rendered` is emitted when document text and headings are ready; diagrams are rendered asynchronously afterward. Every render invalidates stale async diagram work. No document contents are logged or stored.

Search is literal, Unicode-aware, and can span inline emphasis. It does not search inaccessible math markup, rendered diagrams, or artificial code-language labels. Search results are capped at 10,000. Native source view can search the original Markdown for expressions and diagram syntax.

## Security boundary

- CSP denies networking, frames, media, object loading, and form submissions. The renderer does not use browser storage. All executable code, styles, and fonts are bundled. Native navigation policy and request blocking provide additional enforcement.
- Markdown and HTML are sanitized with DOMPurify before insertion. User CSS and executable controls are removed. KaTeX uses `trust: false`, bounded expansion, and bounded size. Generated math is sanitized separately so its required generated inline styles survive.
- Remote, data, absolute, and Windows-style image URLs are blocked. Document-relative images are encoded into `localmd://document/<token>/<relative-path>`. Native code must validate the token, canonicalize the path, enforce the authorized directory boundary, allow only safe image types, and bound file size. JavaScript rewriting is not the filesystem security boundary.
- Link clicks never navigate the WebKit view. Fragment links stay in the document; other links are reported to the native host for path validation or explicit external-link approval.
- Code copy buttons are generated only after user HTML is sanitized. They report code text to the native host rather than using a browser clipboard API. Native code must enforce the 1 MiB clipboard limit as well.
- Mermaid uses strict security, no HTML labels, bounded size/edges, no callbacks, and a second SVG sanitization pass. Diagrams containing frontmatter, configuration directives, interactive links, or image declarations remain readable as source. Malformed diagrams also fall back to source. At most 30 diagrams are rendered per document.
- There is no Markdown execution, JavaScript execution from documents, terminal execution, plugin execution, analytics, remote loading, or document persistence in this renderer.

The JavaScript layer is intentionally defensive, but privacy and filesystem permissions also rely on the native host. Third-party renderer libraries must be kept patched and generated assets rebuilt when dependencies change.
