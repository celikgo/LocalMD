import { createRenderer } from './renderer.mjs';

window.localmd = createRenderer(window);
window.webkit?.messageHandlers?.localmd?.postMessage({ type: 'ready' });
