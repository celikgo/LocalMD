const EXCLUDED = 'script, style, .katex-mathml, .katex-html, .diagram, .code-language, .code-copy, [aria-hidden="true"], .image-unavailable';
const MAX_MATCHES = 10_000;
const wordCharacter = /[\p{L}\p{N}\p{M}_]/u;

function isWordCharacter(value) { return !!value && wordCharacter.test(value); }
function characterBefore(text, index) {
  if (index === 0) return '';
  const previous = text.charCodeAt(index - 1);
  return text.slice(previous >= 0xdc00 && previous <= 0xdfff ? Math.max(0, index - 2) : index - 1, index);
}

/** Literal Unicode search across inline markup, bounded to 10k matches. */
export function createSearch(root, onResult = () => {}) {
  let marks = [];
  let lastKey = '';
  let total = 0;
  const clear = () => {
    for (const mark of marks) mark.replaceWith(root.ownerDocument.createTextNode(mark.textContent));
    marks = [];
    root.normalize();
  };

  const find = ({ query = '', caseSensitive = false, wholeWord = false, index = 0 } = {}) => {
    const key = JSON.stringify([query, caseSensitive, wholeWord]);
    if (key !== lastKey) {
      clear();
      lastKey = key;
      total = 0;
      if (query && query.length <= 1000) {
        const doc = root.ownerDocument;
        const walker = doc.createTreeWalker(root, 4, {
          acceptNode(node) {
            return node.parentElement?.closest(EXCLUDED) ? 2 : 1;
          }
        });
        const runs = [];
        let text = '';
        let previousBlock = null;
        let node;
        // Newline between blocks prevents false phrase matches across paragraphs.
        while ((node = walker.nextNode())) {
          const block = node.parentElement?.closest('p,li,pre,td,th,h1,h2,h3,h4,h5,h6,blockquote,summary');
          if (previousBlock && block !== previousBlock) text += '\n';
          previousBlock = block;
          runs.push({ node, start: text.length, end: text.length + node.textContent.length });
          text += node.textContent;
        }
        const escaped = query.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
        const pattern = new RegExp(escaped, caseSensitive ? 'gu' : 'giu');
        const matches = [];
        let match;
        while ((match = pattern.exec(text)) && matches.length < MAX_MATCHES) {
          const start = match.index;
          const end = start + match[0].length;
          if (wholeWord) {
            const before = characterBefore(text, start);
            const after = end < text.length ? String.fromCodePoint(text.codePointAt(end)) : '';
            if (isWordCharacter(before) || isWordCharacter(after)) continue;
          }
          matches.push({ start, end, matchIndex: matches.length });
        }
        total = matches.length;
        // Splitting from the end preserves all original text offsets.
        let matchCursor = matches.length - 1;
        for (let runIndex = runs.length - 1; runIndex >= 0; runIndex -= 1) {
          const run = runs[runIndex];
          while (matchCursor >= 0 && matches[matchCursor].start >= run.end) matchCursor -= 1;
          for (let i = matchCursor; i >= 0 && matches[i].end > run.start; i -= 1) {
            const item = matches[i];
            const localStart = Math.max(0, item.start - run.start);
            const localEnd = Math.min(run.end - run.start, item.end - run.start);
            const selected = run.node.splitText(localStart);
            selected.splitText(localEnd - localStart);
            const mark = doc.createElement('mark');
            mark.className = 'search-match';
            mark.dataset.matchIndex = String(item.matchIndex);
            selected.replaceWith(mark);
            mark.append(selected);
            marks.push(mark);
          }
        }
      }
    }
    const activeIndex = total ? ((Number(index) || 0) % total + total) % total : -1;
    let activeMark;
    for (const mark of marks) {
      const active = Number(mark.dataset.matchIndex) === activeIndex;
      mark.classList.toggle('search-current', active);
      if (active && !activeMark) activeMark = mark;
    }
    activeMark?.scrollIntoView?.({ behavior: 'instant', block: 'center' });
    const result = { total, index: activeIndex, limited: total === MAX_MATCHES };
    onResult(result);
    return result;
  };
  return {
    find,
    reset() { clear(); lastKey = ''; total = 0; }
  };
}
