// Markdown to HTML. Pure: no DOM, so Node tests can run it (docs/intend.md §7.3).
import MarkdownIt from 'markdown-it';
import type { MarkdownIt as Markdown, StateCore, Token } from 'markdown-it';
import footnote from 'markdown-it-footnote';
import { parseProperties, splitFrontMatter, type PropertyValue } from './front-matter.ts';
import { headingAnchors } from './heading-anchors.ts';
import { taskLists } from './task-lists.ts';
import { localImages } from './images.ts';
import { diagramBlocks, type DiagramEnv } from './diagram-blocks.ts';

/** Fenced code highlighter (R9). Returns HTML, or '' to fall back to escaped text. */
export type Highlight = (code: string, language: string) => string;

export function createMarkdown(): Markdown {
  const md = new MarkdownIt({
    html: false, // R18: raw HTML in a document shows as text
    linkify: true, // GFM autolinks
    typographer: false,
  });
  // linkify-it 6 finds www. addresses only with fuzzy matching on; gfmAutolinksOnly trims the rest.
  md.linkify.set({ fuzzyLink: true, fuzzyEmail: true });
  md.use(footnote).use(taskLists).use(headingAnchors).use(localImages).use(diagramBlocks);
  // A footnote cited twice reads [1] both times, as on GitHub, not [1] and [1:1].
  md.renderer.rules.footnote_caption = (tokens, idx) => `[${Number(tokens[idx].meta?.id ?? 0) + 1}]`;
  md.core.ruler.after('linkify', 'pp_gfm_autolinks', gfmAutolinksOnly);
  md.core.ruler.push('pp_table_cells', markShortCells);
  md.core.ruler.push('pp_table_wrap', wrapTables);
  return md;
}

/** `diagrams` holds the source of each Mermaid block, in order, for fillDiagrams. */
export type Rendered = { html: string; diagrams: string[] };

/** A parsed document, ready to render once the code languages it needs are loaded. */
export type Parsed = { head: string; tokens: Token[]; env: DiagramEnv };

export function parse(md: Markdown, source: string): Parsed {
  const { frontMatter, body } = splitFrontMatter(source);
  const head = frontMatter === null ? '' : renderFrontMatter(md, frontMatter);
  const env: DiagramEnv = {};
  return { head, tokens: md.parse(body, env), env };
}

/** The language labels of the document's fenced code blocks, without Mermaid's. */
export function codeLanguages(parsed: Parsed): Set<string> {
  const labels = new Set<string>();
  for (const token of parsed.tokens) {
    if (token.type !== 'fence') continue;
    const label = token.info.trim().split(/\s+/)[0]?.toLowerCase();
    if (label && label !== 'mermaid') labels.add(label);
  }
  return labels;
}

/** `highlight` colours fenced code (R9); without it, code shows as plain text. */
export function renderParsed(md: Markdown, parsed: Parsed, highlight?: Highlight): Rendered {
  const html = parsed.head + md.renderer.render(parsed.tokens, { ...md.options, highlight: highlight ?? null }, parsed.env);
  return { html, diagrams: parsed.env.diagrams ?? [] };
}

export function render(md: Markdown, source: string, highlight?: Highlight): Rendered {
  return renderParsed(md, parse(md, source), highlight);
}

/** R10: never body text. Simple pairs show as a properties table, anything else as raw text. */
function renderFrontMatter(md: Markdown, yaml: string): string {
  const escape = md.utils.escapeHtml;
  const properties = parseProperties(yaml);
  if (!properties) {
    return '<details class="front-matter"><summary>Front matter</summary>'
      + `<pre><code>${escape(yaml)}</code></pre></details>\n`;
  }
  const value = (v: PropertyValue): string => {
    switch (v.kind) {
      case 'text': return escape(v.text);
      case 'list': return v.items.map((item) => `<span class="pill">${escape(item)}</span>`).join('');
      case 'bool': return `<span class="task-list-item-checkbox" role="checkbox" aria-disabled="true" aria-checked="${v.value}"></span>`;
      case 'empty': return '<span class="property-empty">Empty</span>';
    }
  };
  const rows = properties
    .map((p) => `<tr><td>${escape(p.key)}</td><td>${value(p.value)}</td></tr>`)
    .join('');
  return `<details class="front-matter" open><summary>Properties</summary><table><tbody>${rows}</tbody></table></details>\n`;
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
