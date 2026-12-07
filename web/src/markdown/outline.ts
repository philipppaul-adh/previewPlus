// Table of contents: turns the document's headings into a nested outline. Pure, so Node tests
// can run it; toc.ts draws it.

export type Heading = { level: number; id: string; text: string };
export type OutlineNode = Heading & { children: OutlineNode[] };

/** Levels deeper than this stay out of the table of contents. */
export const MAX_LEVEL = 4;

/**
 * Nests each heading under the closest earlier heading of a higher level. Skipped levels
 * (an h3 straight after an h1) nest one step, as readers expect.
 */
export function buildOutline(headings: Heading[]): OutlineNode[] {
  const roots: OutlineNode[] = [];
  const stack: OutlineNode[] = [];
  for (const heading of headings) {
    if (heading.level > MAX_LEVEL || !heading.id) continue;
    const node: OutlineNode = { ...heading, children: [] };
    while (stack.length > 0 && stack[stack.length - 1].level >= node.level) stack.pop();
    (stack.length > 0 ? stack[stack.length - 1].children : roots).push(node);
    stack.push(node);
  }
  // A single top heading (the document title) adds a level without helping navigation.
  return roots.length === 1 && roots[0].children.length > 0 ? roots[0].children : roots;
}

export function countNodes(nodes: OutlineNode[]): number {
  return nodes.reduce((sum, node) => sum + 1 + countNodes(node.children), 0);
}
