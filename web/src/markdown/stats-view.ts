// Shows document stats at the foot of the table of contents, and a task count per section.
// Counted after the page shows, never before, so first paint does not wait (R22).
import { countWords, formatStats, sectionTasks, type Item } from './stats.ts';
import { tocFooter, tocLink } from './toc.ts';

/** Parts of the page that are not text to read: code, diagrams, front matter, heading anchors,
 * footnote numbers and the placeholders of images that are not shown. */
const SKIP = 'pre, code, .pp-mermaid, .front-matter, .anchor, .footnote-ref, .footnote-backref, .pp-image-blocked';

/** The text a reader reads in `root`; with a range, only the part inside it. */
function prose(root: HTMLElement, range?: Range): string {
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
    acceptNode: (node) => (node.parentElement?.closest(SKIP) ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT),
  });
  const parts: string[] = [];
  while (walker.nextNode()) {
    const node = walker.currentNode as Text;
    if (!range) {
      parts.push(node.data);
    } else if (range.intersectsNode(node)) {
      const start = node === range.startContainer ? range.startOffset : 0;
      const end = node === range.endContainer ? range.endOffset : node.data.length;
      parts.push(node.data.slice(start, end));
    }
  }
  return parts.join(' ');
}

let summary = '';

/** Fills in the stats for the page now in `root`. Call after the table of contents is built. */
export function updateStats(root: HTMLElement): void {
  const footer = tocFooter();
  if (!footer) return;
  const items: Item[] = [];
  for (const element of root.querySelectorAll<HTMLElement>('h1[id], h2[id], h3[id], h4[id], .task-list-item-checkbox')) {
    if (element.closest('.front-matter')) continue; // true/false properties use the same checkbox
    items.push(element.classList.contains('task-list-item-checkbox')
      ? { kind: 'task', done: element.getAttribute('aria-checked') === 'true' }
      : { kind: 'heading', level: Number(element.tagName[1]), id: element.id });
  }
  const tasks = items.filter((item) => item.kind === 'task');
  const all = { done: tasks.filter((item) => item.kind === 'task' && item.done).length, total: tasks.length };
  summary = formatStats(countWords(prose(root)), all);
  footer.textContent = summary;
  for (const [id, counts] of sectionTasks(items)) {
    const link = tocLink(id);
    if (!link) continue;
    const badge = document.createElement('span');
    badge.className = 'pp-toc-tasks';
    badge.textContent = `${counts.done}/${counts.total}`;
    badge.title = `${counts.done} of ${counts.total} tasks done`;
    if (counts.done === counts.total) badge.classList.add('pp-toc-tasks-done');
    link.after(badge);
  }
}

/** While text is selected, the footer counts the selection instead. */
export function installSelectionCount(): void {
  let pending = false;
  document.addEventListener('selectionchange', () => {
    if (pending) return;
    pending = true;
    setTimeout(() => {
      pending = false;
      const footer = tocFooter();
      if (!footer) return;
      // Count only what is selected inside the document, not the sidebar or controls.
      const selection = document.getSelection();
      const root = document.querySelector<HTMLElement>('.markdown-body');
      let words = 0;
      if (root && selection && !selection.isCollapsed) {
        for (let i = 0; i < selection.rangeCount; i++) words += countWords(prose(root, selection.getRangeAt(i)));
      }
      footer.textContent = words > 0 ? `${words.toLocaleString('en-US')} ${words === 1 ? 'word' : 'words'} selected` : summary;
    }, 100);
  });
}
