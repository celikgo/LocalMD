import MarkdownIt from 'markdown-it';
import footnote from 'markdown-it-footnote';
import taskLists from 'markdown-it-task-lists';
import hljs from 'highlight.js/lib/common';
import katex from 'katex';

const MAX_CODE_LENGTH = 100_000;
const MAX_MATH_LENGTH = 10_000;

/** Returns only document-relative image URLs. Native code enforces the file boundary. */
export function localImageURL(value, token) {
  if (typeof value !== 'string' || !/^[A-Za-z0-9-]+$/.test(token)) return null;
  let decoded;
  // Strip URL syntax before percent-decoding so a filename containing %23 or %3F survives.
  try { decoded = decodeURIComponent(value.split(/[?#]/, 1)[0]); } catch { return null; }
  if (!decoded || /^[\/\\]/.test(decoded) || /^[a-z][a-z0-9+.-]*:/i.test(decoded) || /[\u0000-\u001f\\]/.test(decoded)) return null;
  const path = decoded;
  if (!path) return null;
  return `localmd://document/${token}/${path.split('/').map(encodeURIComponent).join('/')}`;
}

export function safeLink(value) {
  if (typeof value !== 'string' || /[\u0000-\u001f\\]/.test(value)) return false;
  const compact = value.trim();
  if (/^(?:https?:|mailto:|#)/i.test(compact)) return true;
  return !/^(?:[a-z][a-z0-9+.-]*:|\/\/|\/)/i.test(compact);
}

function mathPlugin(md) {
  md.inline.ruler.before('escape', 'localmd_math', (state, silent) => {
    const start = state.pos;
    const dollar = state.src[start] === '$' && state.src[start + 1] !== '$';
    const parenthesis = state.src.slice(start, start + 2) === '\\(';
    if (!dollar && !parenthesis) return false;
    const openLength = dollar ? 1 : 2;
    const endMarker = dollar ? '$' : '\\)';
    const contentStart = start + openLength;
    if (dollar && /\s/.test(state.src[contentStart] || ' ')) return false;
    let end = contentStart;
    while ((end = state.src.indexOf(endMarker, end)) !== -1) {
      if (state.src[end - 1] !== '\\' && (!dollar || !/\s/.test(state.src[end - 1]))) break;
      end += endMarker.length;
    }
    if (end === -1 || end === contentStart || end - contentStart > MAX_MATH_LENGTH) return false;
    // Avoid interpreting ordinary currency such as "$5 and $10" as math.
    if (dollar && /\d/.test(state.src[end + 1] || '')) return false;
    if (!silent) {
      const token = state.push('localmd_math', 'span', 0);
      token.content = state.src.slice(contentStart, end);
    }
    state.pos = end + endMarker.length;
    return true;
  });
  md.block.ruler.before('fence', 'localmd_math_block', (state, startLine, endLine, silent) => {
    const start = state.bMarks[startLine] + state.tShift[startLine];
    const first = state.src.slice(start, state.eMarks[startLine]).trim();
    const marker = first.startsWith('$$') ? '$$' : first.startsWith('\\[') ? '\\[' : null;
    if (!marker) return false;
    const endMarker = marker === '$$' ? '$$' : '\\]';
    if (silent) return true;
    let content = first.slice(2);
    let nextLine = startLine + 1;
    if (content.endsWith(endMarker)) content = content.slice(0, -2);
    else {
      let closed = false;
      for (; nextLine < endLine; nextLine += 1) {
        const line = state.src.slice(state.bMarks[nextLine] + state.tShift[nextLine], state.eMarks[nextLine]);
        if (line.trimEnd().endsWith(endMarker)) {
          content += `\n${line.trimEnd().slice(0, -2)}`;
          nextLine += 1;
          closed = true;
          break;
        }
        content += `\n${line}`;
        if (content.length > MAX_MATH_LENGTH) return false;
      }
      if (!closed) return false;
    }
    if (content.length > MAX_MATH_LENGTH) return false;
    const token = state.push('localmd_math_block', 'div', 0);
    token.block = true;
    token.content = content.trim();
    token.map = [startLine, nextLine];
    state.line = nextLine;
    return true;
  });
  const renderMath = (tokens, idx, _options, env) => {
    const id = env.math.length;
    const display = tokens[idx].type === 'localmd_math_block';
    env.math.push({ source: tokens[idx].content, display });
    const tag = display ? 'div' : 'span';
    return `<${tag} data-localmd-math="${id}"></${tag}>`;
  };
  md.renderer.rules.localmd_math = renderMath;
  md.renderer.rules.localmd_math_block = renderMath;
}

export function createMarkdownParser(purify) {
  const md = new MarkdownIt({
    html: true,
    linkify: true,
    typographer: false,
    highlight(code, language) {
      if (language && code.length <= MAX_CODE_LENGTH && hljs.getLanguage(language)) {
        try { return hljs.highlight(code, { language, ignoreIllegals: true }).value; } catch { /* Show source. */ }
      }
      return '';
    }
  }).use(footnote).use(taskLists, { enabled: false }).use(mathPlugin);

  const defaultFence = md.renderer.rules.fence.bind(md.renderer.rules);
  md.renderer.rules.fence = (tokens, idx, options, env, self) => {
    const language = tokens[idx].info.trim().split(/\s+/)[0].toLowerCase();
    if (language === 'mermaid') {
      const id = env.diagrams.length;
      env.diagrams.push(tokens[idx].content);
      return `<div class="diagram" data-localmd-diagram="${id}"><pre>${md.utils.escapeHtml(tokens[idx].content)}</pre></div>`;
    }
    const result = defaultFence(tokens, idx, options, env, self);
    const label = language ? `<span class="code-language">${md.utils.escapeHtml(language)}</span>` : '';
    return `<div class="code-block">${label}${result}</div>`;
  };

  md.renderer.rules.image = (tokens, idx, _options, env) => {
    const token = tokens[idx];
    const original = token.attrGet('src') || '';
    const alt = md.utils.escapeHtml(token.content || 'Image');
    const url = localImageURL(original, env.documentToken);
    if (!url) return `<span class="image-unavailable" role="img" aria-label="Remote image blocked">↗ ${alt} <small>remote image blocked</small></span>`;
    return `<img src="${md.utils.escapeHtml(url)}" alt="${alt}" loading="lazy" decoding="async">`;
  };

  const defaultLink = md.renderer.rules.link_open || ((tokens, idx, options, _env, self) => self.renderToken(tokens, idx, options));
  md.renderer.rules.link_open = (tokens, idx, options, env, self) => {
    const token = tokens[idx];
    if (!safeLink(token.attrGet('href'))) token.attrSet('href', '#');
    token.attrSet('rel', 'noreferrer noopener');
    return defaultLink(tokens, idx, options, env, self);
  };

  return {
    render(content, documentToken) {
      const env = { documentToken, math: [], diagrams: [] };
      const html = md.render(content, env);
      return { html, math: env.math, diagrams: env.diagrams };
    },
    renderMath(source, display) {
      return katex.renderToString(source, {
        displayMode: display,
        output: 'htmlAndMathml',
        throwOnError: false,
        trust: false,
        strict: 'ignore',
        maxExpand: 500,
        maxSize: 20,
        macros: {}
      });
    }
  };
}
