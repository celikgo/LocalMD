# Contributing

LocalMD is a macOS reading tool for software engineers. Keep reading fast, protect the original file, and keep document rendering offline.

## Local workflow

1. Install Xcode with Swift 6.0+ and Node.js 24.15+.
2. Run `npm ci` and `npm run build` when changing the renderer.
3. Run `bash scripts/check.sh` before proposing a change.
4. Launch `dist/LocalMD.app` and open `examples/README.md` for a visual check.

Renderer sources live in `Renderer/`; the generated resource files are committed so building the native app never needs npm or internet access. Include source, lockfile, generated assets, and dependency notices when updating rendering dependencies.

Dependabot proposes monthly npm and GitHub Actions updates. Renderer updates require a maintainer to run `npm ci && npm run build` and commit the generated assets and notices; CI rejects source/resource drift. Dependency pull requests are not merged automatically.

## Design rules

- Keep filesystem loading and search in `LocalMDCore`, independent of UI frameworks.
- Treat all document bytes and links as untrusted. Avoid shell commands, remote loads, and raw HTML injection.
- Preserve file bytes. Viewer changes must never write to an opened document.
- Do not persist document content or filenames as a convenience feature without discussing the privacy change.
- Make native menus, shortcuts, accessibility labels, and error messages part of the feature.
- Add focused tests for meaningful boundary cases, especially path containment, encodings, search ranges, and malicious Markdown.

For a pull request, explain the user-visible behavior, the relevant trust boundary, and the checks you ran. Keep screenshots free of customer data and private filenames. Large architectural changes are easier to review with a short issue first.

## Bug reports

Include macOS version, processor architecture, LocalMD version, reproduction steps, and a minimal synthetic file when possible. Never attach confidential documents, credentials, or customer records. For security issues, follow [SECURITY.md](SECURITY.md).
