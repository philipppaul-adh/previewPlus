// Page script for the Markdown view: renders the document and handles link clicks.
import { host } from '../shared/host.ts';
import { fillDiagrams } from './diagram-blocks.ts';
import { createMarkdown, render } from './render.ts';
import { updateToc } from './toc.ts';
import { installViewControls } from './view-controls.ts';

const md = createMarkdown();
let hasDiagrams = false;

host.start({
  // Diagrams are drawn here, before the swap, so the page changes in one step and keeps its place.
  async prepare(source: string) {
    const { html, diagrams } = render(md, source);
    hasDiagrams = diagrams.length > 0;
    if (!hasDiagrams) return html;
    try {
      const { renderDiagrams } = await import('./diagrams.ts'); // loads Mermaid only now (R13)
      return fillDiagrams(html, await renderDiagrams(diagrams), md.utils.escapeHtml);
    } catch {
      return html; // the blocks stay readable as code
    }
  },
  commit(prepared) {
    const root = document.querySelector<HTMLElement>('.markdown-body');
    if (!root) return;
    root.innerHTML = prepared as string; // safe: html is off, and the CSP blocks inline script
    updateToc(root);
  },
});

installViewControls();

// Diagram colours are drawn into the SVG, so redraw when the appearance changes (R14).
matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => {
  if (hasDiagrams) void window.previewPlus?.reload();
});

// In-document links scroll (R8). Every other link goes to the shell, which opens it in the browser
// or in this app, or ignores it (R12, R21). The page itself never navigates.
document.addEventListener('click', (event) => {
  if (event.defaultPrevented || event.button !== 0) return;
  const link = (event.target as Element | null)?.closest?.('a[href]');
  if (!link) return;
  event.preventDefault();
  const href = link.getAttribute('href') ?? '';
  if (href.startsWith('#')) scrollToFragment(href.slice(1));
  else host.post({ type: 'openLink', href });
});

function scrollToFragment(fragment: string): void {
  let id = fragment;
  try {
    id = decodeURIComponent(fragment);
  } catch {
    // keep it as written
  }
  const target = document.getElementById(id) ?? document.getElementById(id.toLowerCase());
  if (target) target.scrollIntoView({ block: 'start' });
  else if (id === '' || id === 'top') window.scrollTo(0, 0);
}
