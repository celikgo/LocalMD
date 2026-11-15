import { JSDOM } from 'jsdom';

const dom = new JSDOM('<!doctype html><html><body><main id="content"></main></body></html>', { url: 'https://localmd.invalid/' });
for (const key of ['window', 'document', 'DOMParser', 'CSSStyleSheet']) globalThis[key] = key === 'window' ? dom.window : dom.window[key];
dom.window.scrollTo = () => {};
// jsdom lacks SVG layout. Only measurements are stubbed; the actual Mermaid parser,
// graph layout, SVG generation, and sanitization all execute from the real bundle dependency.
dom.window.SVGElement.prototype.getBBox = function () { return { x: 0, y: 0, width: (this.textContent || '').length * 8, height: 18 }; };
dom.window.SVGElement.prototype.getComputedTextLength = function () { return (this.textContent || '').length * 8; };
const { createRenderer } = await import('../src/renderer.mjs');
const renderer = createRenderer(dom.window);
await renderer.render({ content: '```mermaid\ngraph LR\n A[Source] --> B[Reader]\n```', kind: 'markdown', documentToken: 'abc', theme: 'light' });
const root = dom.window.document.getElementById('content');
console.log(JSON.stringify({
  svg: root.querySelectorAll('.diagram svg').length,
  paths: root.querySelectorAll('svg path').length,
  sourceFallback: root.querySelectorAll('.diagram-source').length,
  activeElements: root.querySelectorAll('foreignObject, svg script, svg image').length
}));
dom.window.close();
