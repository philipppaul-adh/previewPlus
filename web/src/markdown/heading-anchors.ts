// Heading ids as GitHub makes them, so `[x](#11-open-issues)` links copied from GitHub work (R8).
import type { MarkdownIt } from 'markdown-it';
import type { StateCore, Token } from 'markdown-it';

// github-slugger: drop everything but letters, marks, numbers, connector punctuation, spaces
// and hyphens, then turn spaces into hyphens. Lower-casing comes first.
const STRIP = /[^\p{L}\p{M}\p{N}\p{Pc} -]/gu;

export function githubSlug(text: string): string {
  return text.toLowerCase().replace(STRIP, '').replace(/ /g, '-');
}

/** Gives repeated slugs a -1, -2 … suffix, as GitHub does. */
export class Slugger {
  private seen = new Map<string, number>();

  slug(text: string): string {
    const base = githubSlug(text);
    let slug = base;
    let count = this.seen.get(base) ?? 0;
    while (this.seen.has(slug)) slug = `${base}-${++count}`;
    this.seen.set(base, count);
    this.seen.set(slug, 0);
    return slug;
  }
}

function plainText(inline: Token): string {
  return (inline.children ?? [])
    .filter((t) => t.type === 'text' || t.type === 'code_inline' || t.type === 'emoji')
    .map((t) => t.content)
    .join('');
}

export function headingAnchors(md: MarkdownIt): void {
  md.core.ruler.push('pp_heading_anchors', (state: StateCore) => {
    const slugger = new Slugger();
    const tokens = state.tokens;
    for (let i = 0; i < tokens.length; i++) {
      const open = tokens[i];
      const inline = tokens[i + 1];
      if (open.type !== 'heading_open' || inline?.type !== 'inline') continue;
      const slug = slugger.slug(plainText(inline));
      if (!slug) continue;
      open.attrSet('id', slug);
      // A link that appears on hover; a click copies the heading's address (main.ts).
      const link = new state.Token('pp_heading_anchor', '', 0);
      link.attrSet('href', `#${slug}`);
      inline.children = [link, ...(inline.children ?? [])];
    }
  });
  md.renderer.rules.pp_heading_anchor = (tokens, idx) =>
    `<a class="anchor" aria-hidden="true" tabindex="-1" href="${md.utils.escapeHtml(String(tokens[idx].attrGet('href') ?? ''))}"></a>`;
}
