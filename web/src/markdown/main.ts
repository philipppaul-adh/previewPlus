// Page script for the Markdown view: renders the document and handles link clicks.
import { host } from '../shared/host.ts';
import { copy, flash } from './clipboard.ts';
import { installCodeCopy } from './code-copy.ts';
import { fillDiagrams } from './diagram-blocks.ts';
import { codeLanguages, createMarkdown, parse, renderParsed, type Highlight } from './render.ts';
import { closeLightbox, installLightbox } from './lightbox.ts';
import { installSelectionCount, updateStats } from './stats-view.ts';
import { updateToc } from './toc.ts';
import { installViewControls } from './view-controls.ts';

const md = createMarkdown();
let hasDiagrams = false;

type Prepared = { html: string; colourLater: Set<string> | null };
/** highlight.ts, once a document with labelled code has loaded it (R9). */
let code: typeof import('./highlight.ts') | undefined;
/** Counts commits, so colouring for a page that has since been replaced is dropped. */
let generation = 0;

host.start({
  // Diagrams are drawn here, before the swap, so the page changes in one step and keeps its
  // place. Code is coloured here too once its languages are loaded (on a reload); the first
  // time, the page shows at once and the code is coloured right after, without waiting for
  // highlight.js to load. Colouring does not move text: code is monospaced.
  async prepare(source: string): Promise<Prepared> {
    const parsed = parse(md, source);
    const labels = codeLanguages(parsed);
    const now: Highlight | undefined = labels.size > 0 && code?.allLoaded(labels) ? code.highlighter() : undefined;
    const { html, diagrams } = renderParsed(md, parsed, now);
    const colourLater = labels.size > 0 && !now ? labels : null;
    hasDiagrams = diagrams.length > 0;
    if (!hasDiagrams) return { html, colourLater };
    try {
      const { renderDiagrams } = await import('./diagrams.ts'); // loads Mermaid only now (R13)
      return { html: fillDiagrams(html, await renderDiagrams(diagrams), md.utils.escapeHtml), colourLater };
    } catch {
      return { html, colourLater }; // the blocks stay readable as code
    }
  },
  commit(prepared) {
    const { html, colourLater } = prepared as Prepared;
    const root = document.querySelector<HTMLElement>('.markdown-body');
    if (!root) return;
    closeLightbox();
    root.innerHTML = html; // safe: html is off, and the CSP blocks inline script
    updateToc(root);
    const run = ++generation;
    // Stats wait until the page has shown, so a long document paints first.
    setTimeout(() => {
      if (run === generation) updateStats(root);
    }, 0);
    if (colourLater) void colour(root, colourLater, run);
    else delete document.documentElement.dataset.ppPending;
  },
});

/**
 * Loads highlight.js and the document's languages, then colours the page's code. While it runs
 * the page carries data-pp-pending, which pp-snapshot and pp-check wait for.
 */
async function colour(root: HTMLElement, labels: Set<string>, run: number): Promise<void> {
  document.documentElement.dataset.ppPending = 'highlight';
  try {
    code ??= await import('./highlight.ts');
    await code.loadLanguages(labels);
    if (run === generation) code.highlightBlocks(root);
  } catch {
    // the code stays readable as plain text
  } finally {
    if (run === generation) delete document.documentElement.dataset.ppPending;
  }
}

installViewControls();
installLightbox();
installSelectionCount();
const body = document.querySelector<HTMLElement>('.markdown-body');
if (body) installCodeCopy(body);

// Diagram colours are drawn into the SVG, so redraw when the appearance changes (R14).
matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => {
  if (hasDiagrams) void window.previewPlus?.reload();
});

// The # beside a heading explains itself on hover.
document.addEventListener('mouseover', (event) => {
  const anchor = (event.target as Element | null)?.closest?.('.markdown-body a.anchor');
  if (anchor && !anchor.hasAttribute('title')) anchor.setAttribute('title', 'Copy link to this heading (⌥-click: as Markdown)');
});

// In-document links scroll (R8). Every other link goes to the shell, which opens it in the browser
// or in this app, or ignores it (R12, R21). The page itself never navigates.
document.addEventListener('click', (event) => {
  if (event.defaultPrevented || event.button !== 0) return;
  const link = (event.target as Element | null)?.closest?.('a[href]');
  if (!link) return;
  event.preventDefault();
  const href = link.getAttribute('href') ?? '';
  if (link.classList.contains('anchor') && href.startsWith('#')) {
    // The # beside a heading copies a link to it; with Option, as a Markdown link.
    const heading = link.parentElement;
    copy.headingLink(heading?.id ?? href.slice(1), (heading?.textContent ?? '').trim(), event.altKey);
    flash(link, event.altKey ? 'Markdown link copied' : 'Link copied');
  }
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
