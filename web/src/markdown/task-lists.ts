// GFM task list items: `- [ ] todo` and `- [x] done` become read-only checkboxes.
import type { MarkdownIt } from 'markdown-it';
import type { StateCore, Token } from 'markdown-it';

const MARKER = /^\[([ xX])\](?=\s|$)\s*/;

function addClass(token: Token, name: string): void {
  const current = token.attrGet('class')?.toString();
  if (!current?.split(' ').includes(name)) token.attrSet('class', current ? `${current} ${name}` : name);
}

export function taskLists(md: MarkdownIt): void {
  md.core.ruler.after('inline', 'pp_task_lists', (state: StateCore) => {
    const tokens = state.tokens;
    for (let i = 2; i < tokens.length; i++) {
      const inline = tokens[i];
      if (inline.type !== 'inline' || tokens[i - 1].type !== 'paragraph_open' || tokens[i - 2].type !== 'list_item_open') continue;
      const first = inline.children?.[0];
      const match = first?.type === 'text' ? MARKER.exec(first.content) : null;
      if (!first || !match) continue;

      first.content = first.content.slice(match[0].length);
      inline.content = inline.content.slice(match[0].length);
      const checked = match[1] !== ' ';
      const box = new state.Token('pp_task_checkbox', 'span', 0);
      box.meta = { checked };
      // The item's own text gets a wrapper, so a done item can be struck through without
      // striking through the items nested under it.
      const open = new state.Token('pp_task_text_open', 'span', 1);
      const close = new state.Token('pp_task_text_close', 'span', -1);
      inline.children = [box, open, ...inline.children!, close];

      const item = tokens[i - 2];
      addClass(item, 'task-list-item');
      if (checked) addClass(item, 'checked');
      for (let j = i - 3; j >= 0; j--) {
        const list = tokens[j];
        if (list.level === item.level - 1 && (list.type === 'bullet_list_open' || list.type === 'ordered_list_open')) {
          addClass(list, 'contains-task-list');
          break;
        }
      }
    }
  });
  // A drawn box rather than a disabled <input>: WebKit greys those out until a ticked box is
  // hard to see. The mark is CSS, so copied text stays clean.
  md.renderer.rules.pp_task_text_open = () => '<span class="task-text">';
  md.renderer.rules.pp_task_text_close = () => '</span>';
  md.renderer.rules.pp_task_checkbox = (tokens, idx) => {
    const checked = tokens[idx].meta?.checked === true;
    return `<span class="task-list-item-checkbox" role="checkbox" aria-disabled="true" aria-checked="${checked}"></span>`;
  };
}
