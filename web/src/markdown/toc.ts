// Draws the table of contents sidebar and keeps it in step with the document. The shell's View >
// Show Table of Contents sets `html.pp-show-toc`; CSS shows or hides the sidebar from that class.
import { host } from '../shared/host.ts';
import { buildOutline, countNodes, type Heading, type OutlineNode } from './outline.ts';

const collapsed = new Set<string>(); // heading ids whose entries are folded; kept across reloads
let links = new Map<string, HTMLAnchorElement>();
let headings: HTMLElement[] = [];

function sidebar(): HTMLElement {
  let nav = document.querySelector<HTMLElement>('nav.pp-toc');
  if (!nav) {
    nav = document.createElement('nav');
    nav.className = 'pp-toc';
    nav.setAttribute('aria-label', 'Table of contents');
    nav.addEventListener('click', onToggleClick);
    document.body.prepend(nav);
    nav.after(resizer());
  }
  return nav;
}

// Sidebar width: dragged on the handle, kept app-wide by the shell (it sets --pp-sidebar-width on
// <html> before the page loads). Double-click the handle to return to the default width.
const MIN_WIDTH = 160;
const MAX_WIDTH = 640;

/** At least 160 px; at most 640 px or half the window, so the text keeps room. */
function clampSidebarWidth(width: number, viewWidth: number): number {
  const max = Math.max(MIN_WIDTH, Math.min(MAX_WIDTH, viewWidth / 2));
  return Math.round(Math.min(Math.max(width, MIN_WIDTH), max));
}

function resizer(): HTMLElement {
  const handle = document.createElement('div');
  handle.className = 'pp-toc-resizer';
  handle.setAttribute('role', 'separator');
  handle.setAttribute('aria-orientation', 'vertical');
  handle.setAttribute('aria-label', 'Resize table of contents');
  const root = document.documentElement;
  let dragging = false;
  handle.addEventListener('pointerdown', (event) => {
    if (event.button !== 0) return;
    event.preventDefault();
    dragging = true;
    try {
      handle.setPointerCapture(event.pointerId);
    } catch {
      // synthetic events have no live pointer to capture
    }
    root.classList.add('pp-resizing');
  });
  handle.addEventListener('pointermove', (event) => {
    if (!dragging) return;
    root.style.setProperty('--pp-sidebar-width', `${clampSidebarWidth(event.clientX, innerWidth)}px`);
  });
  const finish = () => {
    if (!dragging) return;
    dragging = false;
    root.classList.remove('pp-resizing');
    const width = parseFloat(root.style.getPropertyValue('--pp-sidebar-width'));
    if (width > 0) host.post({ type: 'tocWidth', width });
  };
  handle.addEventListener('pointerup', finish);
  handle.addEventListener('pointercancel', finish);
  handle.addEventListener('dblclick', () => {
    root.style.removeProperty('--pp-sidebar-width');
    host.post({ type: 'tocWidth', width: 0 });
  });
  return handle;
}

/** Rebuilds the sidebar from the headings now in `root`. Call after every render. */
export function updateToc(root: HTMLElement): void {
  headings = [...root.querySelectorAll<HTMLElement>('h1[id], h2[id], h3[id], h4[id]')];
  const items: Heading[] = headings.map((h) => ({
    level: Number(h.tagName[1]),
    id: h.id,
    text: (h.textContent ?? '').trim(),
  }));
  const outline = buildOutline(items);
  const nav = sidebar();
  links = new Map();
  const hasToc = countNodes(outline) >= 2;
  document.documentElement.classList.toggle('pp-has-toc', hasToc);
  if (!hasToc) {
    nav.replaceChildren();
    return;
  }
  const title = document.createElement('div');
  title.className = 'pp-toc-title';
  title.textContent = 'Contents';
  footer = document.createElement('div');
  footer.className = 'pp-toc-stats';
  nav.replaceChildren(title, list(outline), footer);
  highlightCurrent();
}

let footer: HTMLElement | null = null;

/** The line at the foot of the sidebar (stats-view.ts fills it), or null without a sidebar. */
export function tocFooter(): HTMLElement | null {
  return footer?.isConnected ? footer : null;
}

/** The sidebar entry for a heading id. */
export function tocLink(id: string): HTMLAnchorElement | undefined {
  return links.get(id);
}

function list(nodes: OutlineNode[]): HTMLUListElement {
  const ul = document.createElement('ul');
  for (const node of nodes) {
    const li = document.createElement('li');
    const row = document.createElement('div');
    row.className = 'pp-toc-row';
    if (node.children.length > 0) {
      const open = !collapsed.has(node.id);
      const button = document.createElement('button');
      button.className = 'pp-toc-toggle';
      button.type = 'button';
      button.dataset.id = node.id;
      button.setAttribute('aria-expanded', String(open));
      button.setAttribute('aria-label', open ? 'Collapse section' : 'Expand section');
      row.append(button);
      if (!open) li.classList.add('collapsed');
    } else {
      const spacer = document.createElement('span');
      spacer.className = 'pp-toc-spacer';
      row.append(spacer);
    }
    const link = document.createElement('a');
    link.href = `#${encodeURIComponent(node.id)}`;
    link.textContent = node.text;
    link.title = node.text;
    links.set(node.id, link);
    row.append(link);
    li.append(row);
    if (node.children.length > 0) li.append(list(node.children));
    ul.append(li);
  }
  return ul;
}

function onToggleClick(event: MouseEvent): void {
  const button = (event.target as Element | null)?.closest<HTMLButtonElement>('button.pp-toc-toggle');
  if (!button) return;
  const id = button.dataset.id ?? '';
  const li = button.closest('li');
  const open = collapsed.has(id); // it was closed, so this click opens it
  if (open) collapsed.delete(id);
  else collapsed.add(id);
  li?.classList.toggle('collapsed', !open);
  button.setAttribute('aria-expanded', String(open));
  button.setAttribute('aria-label', open ? 'Collapse section' : 'Expand section');
  highlightCurrent();
}

/** Marks the entry of the section being read: the last heading above the top quarter of the view. */
function highlightCurrent(): void {
  const line = innerHeight / 4;
  let current: HTMLElement | undefined;
  for (const heading of headings) {
    if (heading.getBoundingClientRect().top > line) break;
    current = heading;
  }
  for (const link of links.values()) link.removeAttribute('aria-current');
  // Inside a folded section, mark the visible entry that contains it.
  let link = current ? links.get(current.id) : undefined;
  while (link && link.closest('li.collapsed > ul')) {
    link = link.closest('li.collapsed')?.querySelector<HTMLAnchorElement>(':scope > .pp-toc-row > a') ?? undefined;
  }
  if (link) {
    link.setAttribute('aria-current', 'location');
    link.scrollIntoView({ block: 'nearest' });
  }
}

let pending = false;
addEventListener('scroll', () => {
  if (pending) return;
  pending = true;
  requestAnimationFrame(() => {
    pending = false;
    highlightCurrent();
  });
}, { passive: true });
