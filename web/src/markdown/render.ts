// Markdown to HTML. Pure: no DOM, so Node tests can run it (docs/intend.md §7.3).
import MarkdownIt from 'markdown-it';
import type { MarkdownIt as Markdown, StateCore, Token } from 'markdown-it';
import footnote from 'markdown-it-footnote';
import { splitFrontMatter } from './front-matter.ts';
import { headingAnchors } from './heading-anchors.ts';
import { taskLists } from './task-lists.ts';
import { localImages } from './images.ts';

export type RenderOptions = {
  /** Fenced code highlighter (R9, M4). Returns HTML, or '' to fall back to escaped text. */
  highlight?: (code: string, language: string) => string;
};

export function createMarkdown(options: RenderOptions = {}): Markdown {
  const md = new MarkdownIt({
    html: false, // R18: raw HTML in a document shows as text
    linkify: true, // GFM autolinks
    typographer: false,
    highlight: options.highlight ?? null,
  });
  // linkify-it 6 finds www. addresses only with fuzzy matching on; gfmAutolinksOnly trims the rest.
  md.linkify.set({ fuzzyLink: true, fuzzyEmail: true });
  md.use(footnote).use(taskLists).use(headingAnchors).use(localImages);
  md.core.ruler.after('linkify', 'pp_gfm_autolinks', gfmAutolinksOnly);
  md.core.ruler.push('pp_table_cells', markShortCells);
  md.core.ruler.push('pp_table_wrap', wrapTables);
  return md;
}

export type Rendered = { html: string };

export function render(md: Markdown, source: string): Rendered {
  const { frontMatter, body } = splitFrontMatter(source);
  let html = '';
  if (frontMatter !== null) {
    // R10: a subdued, collapsed block, never body text.
    html += '<details class="front-matter"><summary>Front matter</summary>'
      + `<pre><code>${md.utils.escapeHtml(frontMatter)}</code></pre></details>\n`;
  }
  return { html: html + md.render(body) };
}

/**
 * GFM autolinks URLs with a scheme, `www.` addresses and email addresses. linkify-it also links
 * bare names with a known top-level domain, such as `config.md` or `node.sh`; turn those back
 * into text.
 */
function gfmAutolinksOnly(state: StateCore): void {
  for (const block of state.tokens) {
    const children = block.type === 'inline' ? block.children : null;
    if (!children) continue;
    for (let i = 0; i + 2 < children.length; i++) {
      const [open, text, close] = [children[i], children[i + 1], children[i + 2]];
      if (open.type !== 'link_open' || open.markup !== 'linkify' || close.type !== 'link_close') continue;
      const shown = text.content.toLowerCase();
      if (/^[a-z][a-z0-9+.-]*:/.test(shown) || shown.startsWith('www.') || shown.includes('@')) continue;
      children.splice(i, 3, text);
    }
  }
}

/** Short cells without spaces (IDs, dates, version numbers) should not break at their hyphens. */
function markShortCells(state: StateCore): void {
  const tokens = state.tokens;
  for (let i = 0; i + 1 < tokens.length; i++) {
    if (tokens[i].type !== 'td_open' || tokens[i + 1].type !== 'inline') continue;
    const text = tokens[i + 1].content.trim();
    if (text.length > 0 && text.length <= 32 && !/\s/.test(text)) tokens[i].attrJoin('class', 'nowrap');
  }
}

/** Wide tables scroll sideways inside their own box instead of widening the page. */
function wrapTables(state: StateCore): void {
  const out: Token[] = [];
  for (const token of state.tokens) {
    if (token.type === 'table_open') {
      const open = new state.Token('html_block', '', 0);
      open.content = '<div class="table-wrap">';
      out.push(open);
    }
    out.push(token);
    if (token.type === 'table_close') {
      const close = new state.Token('html_block', '', 0);
      close.content = '</div>\n';
      out.push(close);
    }
  }
  state.tokens = out;
}
