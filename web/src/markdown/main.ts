// Page script for the Markdown view. M0: shows the file's raw text.
import { host } from '../shared/host.ts';

host.start({
  prepare: (source: string) => source,
  commit(prepared) {
    const root = document.querySelector<HTMLElement>('.markdown-body');
    if (!root) return;
    const pre = document.createElement('pre');
    pre.className = 'raw';
    pre.textContent = prepared as string;
    root.replaceChildren(pre);
  },
});
