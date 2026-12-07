// YAML front matter (R10): a `---` line at the very start, closed by a `---` or `...` line.
// Without a closing line the opening `---` is ordinary Markdown (a thematic break).

const OPEN = /^---[ \t]*\r?\n/;
const CLOSE = /^(?:---|\.\.\.)[ \t]*(?:\r?\n|$)/m;

export function splitFrontMatter(source: string): { frontMatter: string | null; body: string } {
  const open = OPEN.exec(source);
  if (!open) return { frontMatter: null, body: source };
  const rest = source.slice(open[0].length);
  const close = CLOSE.exec(rest);
  if (!close) return { frontMatter: null, body: source };
  const frontMatter = rest.slice(0, close.index).replace(/\r?\n$/, '');
  // Keep the line count of the body so later source-line features stay aligned.
  const lines = (open[0] + rest.slice(0, close.index + close[0].length)).split('\n').length - 1;
  return { frontMatter, body: '\n'.repeat(lines) + rest.slice(close.index + close[0].length) };
}

export type PropertyValue =
  | { kind: 'text'; text: string }
  | { kind: 'list'; items: string[] }
  | { kind: 'bool'; value: boolean }
  | { kind: 'empty' };
export type Property = { key: string; value: PropertyValue };

const KEY_LINE = /^([^\s#:][^:]*?):(?:\s+(.*?))?\s*$/;
const LIST_ITEM = /^\s+-\s+(.*?)\s*$/;

function unquote(text: string): string {
  const quoted = /^(["'])(.*)\1$/.exec(text);
  return quoted ? quoted[2] : text;
}

/**
 * Reads front matter made of simple pairs: `key: value`, `key: [a, b]`, `key:` followed by
 * `- item` lines, and true/false. Returns null for anything richer (nested maps, multi-line
 * blocks), which the caller then shows as raw text.
 */
export function parseProperties(yaml: string): Property[] | null {
  const lines = yaml.split(/\r?\n/);
  const properties: Property[] = [];
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (line.trim() === '' || /^\s*#/.test(line)) continue;
    const match = KEY_LINE.exec(line);
    if (!match) return null;
    const key = match[1].trim();
    const rest = (match[2] ?? '').trim();
    if (rest === '') {
      const items: string[] = [];
      while (i + 1 < lines.length && LIST_ITEM.test(lines[i + 1])) items.push(unquote(LIST_ITEM.exec(lines[++i])![1]));
      properties.push({ key, value: items.length > 0 ? { kind: 'list', items } : { kind: 'empty' } });
    } else if (/^[|>{&*!]/.test(rest)) {
      return null;
    } else if (rest.startsWith('[')) {
      if (!rest.endsWith(']')) return null;
      const inner = rest.slice(1, -1).trim();
      const items = inner === '' ? [] : inner.split(',').map((item) => unquote(item.trim()));
      properties.push({ key, value: items.length > 0 ? { kind: 'list', items } : { kind: 'empty' } });
    } else if (/^(true|false)$/i.test(rest)) {
      properties.push({ key, value: { kind: 'bool', value: rest.toLowerCase() === 'true' } });
    } else {
      properties.push({ key, value: { kind: 'text', text: unquote(rest) } });
    }
  }
  return properties.length > 0 ? properties : null;
}
