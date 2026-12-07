// Image sources. Relative paths load through viewer://resource (R11, R20). Remote images and
// paths that leave the document's folder become a visible placeholder (R19), so the reader knows
// something is missing.
import type { MarkdownIt } from 'markdown-it';

export type ImageSource =
  | { kind: 'local'; src: string }
  | { kind: 'inline'; src: string }
  | { kind: 'blocked'; reason: string };

const SCHEME = /^[a-z][a-z0-9+.-]*:/i;

/** `src` is the link as markdown-it normalized it (percent-encoded). */
export function classifyImage(src: string): ImageSource {
  if (/^data:/i.test(src)) return { kind: 'inline', src }; // markdown-it only lets data:image through
  if (SCHEME.test(src) || src.startsWith('//')) return { kind: 'blocked', reason: 'Remote image not loaded' };
  if (src.startsWith('/')) return { kind: 'blocked', reason: 'Image outside the document’s folder' };

  const path = src.split(/[?#]/, 1)[0];
  const parts: string[] = [];
  for (const part of path.split('/')) {
    const name = decodeSegment(part);
    if (name === '' || name === '.') continue;
    if (name === '..') {
      if (parts.length === 0) return { kind: 'blocked', reason: 'Image outside the document’s folder' };
      parts.pop();
      continue;
    }
    parts.push(part);
  }
  if (parts.length === 0) return { kind: 'blocked', reason: 'Image not found' };
  return { kind: 'local', src: `viewer://resource/${parts.join('/')}` };
}

function decodeSegment(part: string): string {
  try {
    return decodeURIComponent(part);
  } catch {
    return part;
  }
}

export function localImages(md: MarkdownIt): void {
  const original = md.renderer.rules.image!;
  md.renderer.rules.image = (tokens, idx, options, env, self) => {
    const token = tokens[idx];
    const originalSrc = String(token.attrGet('src') ?? '');
    const source = classifyImage(originalSrc);
    if (source.kind === 'blocked') {
      const alt = self.renderInlineAsText(token.children ?? [], options, env);
      const label = alt ? `${source.reason}: ${alt}` : source.reason;
      return `<span class="pp-image-blocked" title="${md.utils.escapeHtml(originalSrc)}">${md.utils.escapeHtml(label)}</span>`;
    }
    token.attrSet('src', source.src);
    if (source.kind === 'local') token.attrSet('loading', 'lazy');
    return original(tokens, idx, options, env, self);
  };
}
