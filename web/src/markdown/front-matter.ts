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
