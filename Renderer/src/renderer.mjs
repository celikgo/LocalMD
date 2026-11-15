import createDOMPurify from 'dompurify';
import { createMarkdownParser, localImageURL, safeLink } from './markdown.mjs';
import { createSearch } from './search.mjs';

const MAX_DIAGRAMS = 30;
const MAX_DIAGRAM_LENGTH = 20_000;
const FORBIDDEN_TAGS = ['script', 'style', 'iframe', 'object', 'embed', 'form', 'video', 'audio', 'source', 'link', 'meta', 'base', 'button', 'textarea', 'select'];

export function createRenderer(window, { loadMermaid = async () => (await import('mermaid')).default } = {}) {
  const { document } = window;
  const root = document.getElementById('content');
  if (!root) throw new Error('Missing content element');
  const purify = createDOMPurify(window);
  const parser = createMarkdownParser(purify);
  const post = message => window.webkit?.messageHandlers?.localmd?.postMessage(message);
  const search = createSearch(root, result => post({ type: 'search', ...result }));
  let revision = 0;
  let lastOptions;
  let mermaid;
  let headings = [];
  let lastFindOptions;

  function setFontSize(size) {
    const value = Math.min(26, Math.max(12, Number(size) || 16));
    document.documentElement.style.setProperty('--reader-font-size', `${value}px`);
    if (lastOptions) lastOptions.fontSize = value;
  }

  function setTheme(theme) {
    const next = theme === 'dark' ? 'dark' : 'light';
    document.documentElement.dataset.theme = next;
    document.documentElement.style.colorScheme = next;
    if (lastOptions && lastOptions.theme !== next) {
      const scroll = window.scrollY;
      render({ ...lastOptions, theme: next }).then(() => window.scrollTo?.(0, scroll));
    }
  }

  function scrollToHeading(id) {
    if (typeof id !== 'string') return false;
    // No selectors: IDs may contain punctuation or non-Latin characters.
    const target = document.getElementById(id);
    if (!target || !root.contains(target)) return false;
    target.scrollIntoView?.({ behavior: 'smooth', block: 'start' });
    return true;
  }

  root.addEventListener('click', event => {
    const anchor = event.target?.closest?.('a');
    if (!anchor) return;
    event.preventDefault();
    event.stopPropagation();
    const href = anchor.getAttribute('href') || '';
    if (!safeLink(href)) return;
    if (href.startsWith('#')) {
      try { scrollToHeading(decodeURIComponent(href.slice(1))); } catch { /* Invalid fragment. */ }
    } else post({ type: 'link', href });
  });

  function prepareDocumentImages(documentToken) {
    for (const image of root.querySelectorAll('img')) {
      const source = image.getAttribute('src') || '';
      image.removeAttribute('srcset');
      image.removeAttribute('style');
      // Markdown image renderer already generated scoped URLs; raw HTML images need rewriting.
      const isScoped = source.startsWith(`localmd://document/${documentToken}/`);
      const url = isScoped ? source : localImageURL(source, documentToken);
      if (!url) {
        const placeholder = document.createElement('span');
        placeholder.className = 'image-unavailable';
        placeholder.textContent = `↗ ${image.alt || 'Image'} · remote image blocked`;
        image.replaceWith(placeholder);
      } else {
        image.setAttribute('src', url);
        image.addEventListener('error', () => {
          const placeholder = document.createElement('span');
          placeholder.className = 'image-unavailable';
          placeholder.textContent = `${image.alt || 'Image'} · local image unavailable`;
          image.replaceWith(placeholder);
        }, { once: true });
      }
    }
  }

  function prepareHeadings() {
    const occurrences = new Map();
    headings = Array.from(root.querySelectorAll('h1,h2,h3,h4,h5,h6')).map(element => {
      const text = element.textContent.trim();
      const slug = text.toLowerCase().replace(/[^\p{L}\p{N}\p{M}\s_-]/gu, '').trim().replace(/\s+/g, '-') || 'section';
      const count = occurrences.get(slug) || 0;
      occurrences.set(slug, count + 1);
      const id = count ? `${slug}-${count}` : slug;
      element.id = id;
      return { id, text, level: Number(element.tagName.slice(1)) };
    });
  }

  function prepareAlerts() {
    for (const quote of root.querySelectorAll('blockquote')) {
      const paragraph = quote.firstElementChild;
      const first = paragraph?.firstChild;
      if (paragraph?.tagName !== 'P' || first?.nodeType !== 3) continue;
      const marker = first.textContent.match(/^\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\](?:\r?\n|$)/);
      if (!marker) continue;
      const type = marker[1].toLowerCase();
      first.textContent = first.textContent.slice(marker[0].length);
      if (!paragraph.textContent.trim() && !paragraph.querySelector('img,code')) paragraph.remove();
      quote.classList.add('markdown-alert', `markdown-alert-${type}`);
      const title = document.createElement('p');
      title.className = 'markdown-alert-title';
      title.textContent = type.charAt(0).toUpperCase() + type.slice(1);
      quote.prepend(title);
    }
  }

  function prepareCodeCopy() {
    for (const block of root.querySelectorAll('.code-block')) {
      const code = block.querySelector('pre > code');
      if (!code) continue;
      const text = code.textContent;
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'code-copy';
      button.textContent = 'Copy';
      button.setAttribute('aria-label', 'Copy code block');
      if (new TextEncoder().encode(text).length > 1024 * 1024) {
        button.disabled = true;
        button.title = 'Code block exceeds the 1 MiB clipboard limit';
      } else {
        button.addEventListener('click', event => {
          event.preventDefault();
          event.stopPropagation();
          post({ type: 'copy', text });
          button.textContent = 'Copied';
          window.setTimeout(() => { if (button.isConnected) button.textContent = 'Copy'; }, 1400);
        });
      }
      block.prepend(button);
    }
  }

  async function render(options = {}) {
    const currentRevision = ++revision;
    const documentToken = String(options.documentToken || '');
    const content = typeof options.content === 'string' ? options.content : '';
    const theme = options.theme === 'dark' ? 'dark' : 'light';
    lastOptions = { ...options, content, documentToken, theme };
    search.reset();
    document.documentElement.dataset.theme = theme;
    document.documentElement.style.colorScheme = theme;
    setFontSize(options.fontSize);
    root.classList.toggle('plain-text', options.kind === 'plainText');
    let diagrams = [];
    try {
      if (options.kind === 'plainText') {
        const pre = document.createElement('pre');
        pre.textContent = content;
        root.replaceChildren(pre);
      } else {
        const parsed = parser.render(content, documentToken);
        // No user-supplied styles, scripts, active controls, or arbitrary protocols survive.
        root.innerHTML = purify.sanitize(parsed.html, {
          USE_PROFILES: { html: true },
          FORBID_TAGS: FORBIDDEN_TAGS,
          FORBID_ATTR: ['style', 'srcset', 'name'],
          ADD_ATTR: ['data-localmd-math', 'data-localmd-diagram'],
          ALLOW_UNKNOWN_PROTOCOLS: false,
          ALLOWED_URI_REGEXP: /^(?:(?:https?|mailto|localmd):|[^a-z]|[a-z+.-]+(?:[^a-z+.:\-]|$))/i,
          SANITIZE_DOM: true
        });
        // KaTeX is generated from untrusted TeX using trust:false and bounded expansion.
        for (const element of root.querySelectorAll('[data-localmd-math]')) {
          const math = parsed.math[Number(element.dataset.localmdMath)];
          if (math) {
            element.innerHTML = purify.sanitize(parser.renderMath(math.source, math.display), {
              USE_PROFILES: { html: true, mathMl: true },
              FORBID_TAGS: FORBIDDEN_TAGS,
              FORBID_ATTR: ['href', 'src', 'srcset', 'id', 'name']
            });
            element.classList.add(math.display ? 'math-block' : 'math-inline');
          }
          element.removeAttribute('data-localmd-math');
        }
        prepareDocumentImages(documentToken);
        prepareAlerts();
        prepareCodeCopy();
        for (const input of root.querySelectorAll('input')) {
          if (input.type === 'checkbox') input.disabled = true;
          else input.remove();
        }
        for (const anchor of root.querySelectorAll('a')) {
          if (!safeLink(anchor.getAttribute('href'))) anchor.removeAttribute('href');
          anchor.removeAttribute('target');
          anchor.setAttribute('rel', 'noreferrer noopener');
        }
        diagrams = parsed.diagrams;
      }
      prepareHeadings();
      window.scrollTo?.(0, 0);
      // Give native UI outline data immediately; diagram generation can finish later.
      post({ type: 'rendered', documentToken, headings });
      if (lastFindOptions?.query) search.find(lastFindOptions);
      if (diagrams.length) {
        mermaid ||= await loadMermaid();
        if (currentRevision !== revision) return { headings };
        mermaid.initialize({
          startOnLoad: false,
          securityLevel: 'strict',
          secure: ['securityLevel', 'startOnLoad', 'secure', 'maxTextSize', 'maxEdges', 'themeCSS', 'htmlLabels', 'flowchart', 'fontFamily'],
          theme: theme === 'dark' ? 'dark' : 'neutral',
          fontFamily: '-apple-system, BlinkMacSystemFont, sans-serif',
          htmlLabels: false,
          flowchart: { htmlLabels: false },
          suppressErrorRendering: true,
          maxTextSize: MAX_DIAGRAM_LENGTH,
          maxEdges: 500,
          deterministicIds: true
        });
        const elements = Array.from(root.querySelectorAll('[data-localmd-diagram]'));
        for (const element of elements) {
          if (currentRevision !== revision) return { headings };
          const index = Number(element.dataset.localmdDiagram);
          const source = diagrams[index] || '';
          element.removeAttribute('data-localmd-diagram');
          // Configuration directives can weaken global policy or reference resources. Ignore them.
          if (index >= MAX_DIAGRAMS || source.length > MAX_DIAGRAM_LENGTH || /^\s*---|%%\{|\b(?:click|href|image)\s/i.test(source)) {
            element.classList.add('diagram-source');
            const note = document.createElement('small');
            note.textContent = 'Diagram shown as source: directives, interactions, or size limit.';
            element.prepend(note);
            continue;
          }
          try {
            const { svg } = await mermaid.render(`diagram-${currentRevision}-${index}`, source);
            if (currentRevision !== revision) return { headings };
            element.innerHTML = purify.sanitize(svg, {
              USE_PROFILES: { svg: true, svgFilters: true },
              FORBID_TAGS: ['foreignObject', 'a', 'image', 'script', 'iframe', 'object', 'embed'],
              FORBID_ATTR: ['href', 'xlink:href', 'src', 'onload'],
              ALLOW_DATA_ATTR: false
            });
            element.setAttribute('role', 'img');
            element.setAttribute('aria-label', 'Mermaid diagram');
          } catch {
            element.classList.add('diagram-source');
            const note = document.createElement('small');
            note.textContent = 'Could not render this diagram. Source is shown below.';
            element.prepend(note);
          }
        }
      }
      return { headings };
    } catch {
      const pre = document.createElement('pre');
      pre.textContent = content;
      root.replaceChildren(pre);
      headings = [];
      post({ type: 'error', documentToken, message: 'Markdown could not be rendered. Showing the original source.' });
      post({ type: 'rendered', documentToken, headings });
      return { headings };
    }
  }

  function find(options) {
    lastFindOptions = { ...options };
    return search.find(lastFindOptions);
  }

  return { render, find, scrollToHeading, setTheme, setFontSize };
}
