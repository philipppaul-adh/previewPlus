// Page script for the Markdown view. M0: shows the file's raw text.
import { host } from '../shared/host.ts';

const body = document.querySelector<HTMLElement>('.markdown-body')!;

async function render(): Promise<void> {
  const source = await host.fetchDocument();
  const pre = document.createElement('pre');
  pre.className = 'raw';
  pre.textContent = source;
  body.replaceChildren(pre);
}

host.start(render);
