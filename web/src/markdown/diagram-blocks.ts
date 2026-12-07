// Mermaid code blocks (R13). The Markdown pass marks each ```mermaid block and keeps its source as
// an ordinary code block; after Mermaid has drawn the diagrams, fillDiagrams swaps them in. A
// block Mermaid never reaches (library failed to load) stays readable as code.
import type { MarkdownIt } from 'markdown-it';

export type DiagramEnv = { diagrams?: string[] };
export type DiagramResult = { svg: string } | { error: string };

// html is off (R18), so the document cannot produce an HTML comment: the marker is unforgeable.
const MARKER = /<!--pp-diagram:(\d+)-->(<pre class="pp-mermaid-source">[\s\S]*?<\/pre>)/g;

export function diagramBlocks(md: MarkdownIt): void {
  const fence = md.renderer.rules.fence!;
  md.renderer.rules.fence = (tokens, idx, options, env, self) => {
    const token = tokens[idx];
    const language = token.info.trim().split(/\s+/)[0]?.toLowerCase();
    if (language !== 'mermaid') return fence(tokens, idx, options, env, self);
    const diagrams = ((env as DiagramEnv).diagrams ??= []);
    const index = diagrams.push(token.content) - 1;
    return `<div class="pp-mermaid"><!--pp-diagram:${index}-->`
      + `<pre class="pp-mermaid-source"><code>${md.utils.escapeHtml(token.content)}</code></pre></div>\n`;
  };
}

/** Puts each drawn diagram in place of its code block; a failed one keeps its code under the error. */
export function fillDiagrams(html: string, results: DiagramResult[], escape: (text: string) => string): string {
  return html.replace(MARKER, (marker: string, index: string, source: string) => {
    const result = results[Number(index)];
    if (!result) return marker;
    if ('svg' in result) return result.svg;
    return `<p class="pp-mermaid-error" role="alert">Diagram error: ${escape(result.error)}</p>${source}`;
  });
}
