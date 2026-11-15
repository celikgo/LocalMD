import test from 'node:test';
import assert from 'node:assert/strict';
import { JSDOM } from 'jsdom';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { createRenderer } from '../src/renderer.mjs';
import { localImageURL, safeLink } from '../src/markdown.mjs';

function harness() {
  const dom = new JSDOM('<!doctype html><html><body><main id="content"></main></body></html>', { url: 'https://localmd.invalid/' });
  const messages = [];
  dom.window.scrollTo = () => {};
  dom.window.webkit = { messageHandlers: { localmd: { postMessage: message => messages.push(message) } } };
  const diagrams = [];
  const renderer = createRenderer(dom.window, { loadMermaid: async () => ({
    initialize: configuration => diagrams.push(configuration),
    render: async (_id, source) => ({ svg: `<svg xmlns="http://www.w3.org/2000/svg"><text>${source}</text><script>bad()</script><image href="https://tracker.test/x"/></svg>` })
  }) });
  return { dom, renderer, messages, diagrams, root: dom.window.document.getElementById('content') };
}

const options = content => ({ content, kind: 'markdown', theme: 'light', fontSize: 16, documentToken: 'abc-123' });

test('renders headings, highlighted code, tables, read-only tasks, footnotes, and accessible math', async () => {
  const { renderer, root, messages } = harness();
  await renderer.render(options('# Engineer guide\n\n## Setup\n\n```js\nconst value = 3;\n```\n\n| A | B |\n| - | - |\n| 1 | 2 |\n\n- [x] Done\n\nA note[^1] and $x^2$.\n\n[^1]: Reference.\n\n$$\n\\frac{1}{2}\n$$\n'));
  assert.equal(root.querySelector('h1').id, 'engineer-guide');
  assert.equal(root.querySelectorAll('table td').length, 2);
  assert.ok(root.querySelector('.hljs-keyword'));
  assert.equal(root.querySelector('input').disabled, true);
  assert.ok(root.querySelector('.footnotes'));
  const footnoteLink = root.querySelector('.footnote-ref a');
  assert.ok(root.querySelector(`[id="${footnoteLink.getAttribute('href').slice(1)}"]`));
  assert.ok(root.querySelector('.katex-mathml math'));
  assert.equal(root.querySelectorAll('.math-block').length, 1);
  const rendered = messages.find(message => message.type === 'rendered');
  assert.equal(rendered.documentToken, 'abc-123');
  assert.deepEqual(rendered.headings.map(item => item.text), ['Engineer guide', 'Setup']);
});

test('HTML scripts, event handlers, CSS, frames, and dangerous links are removed', async () => {
  const { renderer, root } = harness();
  await renderer.render(options('<script>alert(1)</script>\n\n<img src="https://tracker.test/x" onerror="alert(1)">\n\n<iframe src="https://tracker.test"></iframe>\n\n<a href="javascript:alert(1)" style="background:url(https://tracker.test)">bad</a>\n\n[bad](file:///etc/passwd)\n\n[good](https://example.com)'));
  assert.equal(root.querySelectorAll('script, iframe, object, embed, [onerror], [style]').length, 0);
  assert.equal(root.querySelectorAll('[href^="javascript:"], [href^="file:"]').length, 0);
  assert.equal(root.querySelectorAll('img').length, 0);
  assert.match(root.textContent, /remote image blocked/);
  assert.ok(root.querySelector('a[href="https://example.com"]'));
});

test('relative images are scoped and encoded, remote/data/absolute images are blocked', async () => {
  assert.equal(localImageURL('images/hello%20world.png', 'abc'), 'localmd://document/abc/images/hello%20world.png');
  assert.equal(localImageURL('images/issue%23one.png?version=1', 'abc'), 'localmd://document/abc/images/issue%23one.png');
  for (const source of ['https://host/x.png', '//host/x', '/etc/file', 'data:image/svg+xml,abc', 'file:///x', '\\host\\x', '%00bad', '%2fetc/passwd']) assert.equal(localImageURL(source, 'abc'), null, source);
  const { renderer, root } = harness();
  await renderer.render(options('![local](./assets/icon.png)\n\n![remote](https://tracker.test/a)\n\n<img src="../shared/figure.png">'));
  assert.deepEqual(Array.from(root.querySelectorAll('img')).map(image => image.getAttribute('src')), ['localmd://document/abc-123/./assets/icon.png', 'localmd://document/abc-123/../shared/figure.png']);
});

test('links require explicit native handling and anchors stay inside the document', async () => {
  const { renderer, root, dom, messages } = harness();
  await renderer.render(options('# Setup\n\n[external](https://example.com) [next](guide.md) [jump](#setup)'));
  for (const anchor of root.querySelectorAll('a')) anchor.dispatchEvent(new dom.window.MouseEvent('click', { bubbles: true, cancelable: true }));
  assert.deepEqual(messages.filter(message => message.type === 'link').map(message => message.href), ['https://example.com', 'guide.md']);
  for (const link of ['javascript:evil()', 'file:///etc/passwd', 'data:text/html,hi', '//host/x', '\\host']) assert.equal(safeLink(link), false);
});

test('find spans inline elements, uses literal Unicode-aware matches, and clears highlights', async () => {
  const { renderer, root, messages } = harness();
  await renderer.render(options('A **local** file and LOCAL file.\n\nCafé café cafeteria, 🧠 and a+b.'));
  assert.deepEqual(renderer.find({ query: 'local file', index: 1 }), { total: 2, index: 1, limited: false });
  assert.equal(root.querySelectorAll('.search-current').length, 1);
  assert.equal(renderer.find({ query: 'local file', caseSensitive: true }).total, 1);
  assert.equal(renderer.find({ query: 'café', wholeWord: true }).total, 2);
  assert.equal(renderer.find({ query: 'a+b' }).total, 1);
  assert.equal(renderer.find({ query: '🧠' }).total, 1);
  assert.equal(renderer.find({ query: 'absent' }).total, 0);
  assert.equal(root.querySelectorAll('mark').length, 0);
  assert.equal(renderer.find({ query: '' }).index, -1);
  assert.ok(messages.some(message => message.type === 'search' && message.total === 2));
});

test('whole-word search respects non-ASCII letters and wraps backward navigation', async () => {
  const { renderer } = harness();
  await renderer.render(options('cat cats cat_ CAT café uncafé.\n\nread **this** text'));
  assert.equal(renderer.find({ query: 'cat', wholeWord: true, index: -1 }).total, 2);
  assert.equal(renderer.find({ query: 'cat', wholeWord: true, index: -1 }).index, 1);
  assert.equal(renderer.find({ query: 'café', wholeWord: true }).total, 1);
  assert.equal(renderer.find({ query: 'read this text' }).total, 1);
});

test('plain text is escaped and resets previous search state', async () => {
  const { renderer, root } = harness();
  await renderer.render(options('hello hello'));
  renderer.find({ query: 'hello' });
  await renderer.render({ ...options('<script>hello()</script>'), kind: 'plainText' });
  assert.equal(root.querySelectorAll('script').length, 0);
  assert.equal(root.textContent, '<script>hello()</script>');
  assert.equal(renderer.find({ query: 'hello' }).total, 1);
});

test('duplicate headings get stable unique IDs including non-Latin titles', async () => {
  const { renderer, root } = harness();
  await renderer.render(options('# Başlangıç\n\n## Setup\n\n## Setup\n\n## 中文'));
  assert.deepEqual(Array.from(root.querySelectorAll('h1,h2')).map(item => item.id), ['başlangıç', 'setup', 'setup-1', '中文']);
});

test('Mermaid output is sanitized and interactive/configured diagrams stay source-only', async () => {
  const { renderer, root, diagrams } = harness();
  await renderer.render(options('```mermaid\ngraph TD\n A --> B\n```\n\n```mermaid\n%%{init: { securityLevel: "loose" }}%%\ngraph TD\n A --> B\n```'));
  assert.ok(root.querySelector('.diagram svg'));
  assert.equal(root.querySelectorAll('svg script, svg image').length, 0);
  assert.equal(diagrams[0].securityLevel, 'strict');
  assert.equal(root.querySelectorAll('.diagram-source').length, 1);
});

test('KaTeX never creates external resource links from untrusted TeX', async () => {
  const { renderer, root } = harness();
  await renderer.render(options('$\\href{javascript:alert(1)}{evil}$ $\\includegraphics{https://tracker.test/x}$'));
  assert.equal(root.querySelectorAll('a[href], img').length, 0);
});

test('GitHub alert markers become clear labels without changing ordinary blockquotes', async () => {
  const { renderer, root } = harness();
  await renderer.render(options('> [!NOTE]\n> A note.\n\n> [!TIP]\n> Use **local** files.\n\n> [!IMPORTANT]\n> Required.\n\n> [!WARNING]\n> Check this.\n\n> [!CAUTION]\n> Careful.\n\n> Ordinary quote.'));
  assert.deepEqual(Array.from(root.querySelectorAll('.markdown-alert-title')).map(item => item.textContent), ['Note', 'Tip', 'Important', 'Warning', 'Caution']);
  assert.equal(root.querySelectorAll('.markdown-alert').length, 5);
  assert.equal(root.querySelectorAll('blockquote:not(.markdown-alert)').length, 1);
  assert.ok(root.querySelector('.markdown-alert-tip strong'));
  assert.doesNotMatch(root.textContent, /\[!TIP\]/);
});

test('code copy is generated after sanitization and sends original source to the native clipboard bridge', async () => {
  const { renderer, root, dom, messages } = harness();
  await renderer.render(options('```js\nconst value = "hello";\n```\n\n<button onclick="steal()">untrusted</button>'));
  assert.equal(root.querySelectorAll('button').length, 1);
  const copy = root.querySelector('.code-copy');
  copy.dispatchEvent(new dom.window.MouseEvent('click', { bubbles: true, cancelable: true }));
  assert.deepEqual(messages.find(message => message.type === 'copy'), { type: 'copy', text: 'const value = "hello";\n' });
  assert.equal(renderer.find({ query: 'Copied' }).total, 0);
});

test('backslash math delimiters render while currency and fenced code stay literal', async () => {
  const { renderer, root } = harness();
  await renderer.render(options('Inline \\(a+b\\), and $5 and $10 costs.\n\n\\[\nx^2\n\\]\n\n```tex\n$literal$ \\(code\\)\n```'));
  assert.equal(root.querySelectorAll('.math-inline').length, 1);
  assert.equal(root.querySelectorAll('.math-block').length, 1);
  assert.match(root.textContent, /\$5 and \$10/);
  assert.match(root.querySelector('pre').textContent, /\$literal\$ \\\(code\\\)/);
});

test('search and font size survive theme-driven document rerenders', async () => {
  const { renderer, root, dom } = harness();
  await renderer.render(options('hello **hello**'));
  renderer.find({ query: 'hello', index: 1 });
  renderer.setFontSize(19);
  renderer.setTheme('dark');
  assert.equal(root.querySelectorAll('.search-match').length, 2);
  assert.equal(root.querySelector('.search-current').textContent, 'hello');
  assert.equal(dom.window.document.documentElement.style.getPropertyValue('--reader-font-size'), '19px');
  assert.equal(dom.window.document.documentElement.dataset.theme, 'dark');
});

test('bundled Mermaid library renders a real flowchart through the sanitizer', async () => {
  // A separate process sets browser globals before Mermaid and DOMPurify import.
  const result = JSON.parse(execFileSync(process.execPath, [fileURLToPath(new URL('./mermaid-smoke.mjs', import.meta.url))], { encoding: 'utf8', timeout: 10_000 }));
  assert.equal(result.svg, 1);
  assert.ok(result.paths > 0);
  assert.equal(result.sourceFallback, 0);
  assert.equal(result.activeElements, 0);
});
