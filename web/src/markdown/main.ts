// Page script for the Markdown view: renders the document and handles link clicks.
import { host } from '../shared/host.ts';
import { createMarkdown, render } from './render.ts';
import { updateToc } from './toc.ts';

const md = createMarkdown();

host.start({
  prepare: (source: string) => render(md, source).html,
  commit(prepared) {
    const root = document.querySelector<HTMLElement>('.markdown-body');
    if (!root) return;
    root.innerHTML = prepared as string; // safe: html is off, and the CSP blocks inline script
    updateToc(root);
  },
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
