import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { createMarkdown, render } from '../src/markdown/render.ts';
import { fillDiagrams } from '../src/markdown/diagram-blocks.ts';

const md = createMarkdown();
const escape = md.utils.escapeHtml;

test('R13: mermaid blocks are collected in order and kept as code until drawn', () => {
  const out = render(md, '```mermaid\ngraph LR\n  A-->B\n```\n\ntext\n\n``` Mermaid\nsequenceDiagram\n```\n\n```js\nx\n```\n');
  assert.deepEqual(out.diagrams, ['graph LR\n  A-->B\n', 'sequenceDiagram\n']);
  assert.equal(out.html.match(/<div class="pp-mermaid">/g)?.length, 2);
  assert.match(out.html, /<pre class="pp-mermaid-source"><code>graph LR\n {2}A--&gt;B\n<\/code><\/pre>/);
  assert.match(out.html, /<code class="language-js">x\n<\/code>/);
  assert.deepEqual(render(md, '# none\n').diagrams, []);
});

test('R13: drawn diagrams replace their code; failures keep it under an escaped error', () => {
  const { html, diagrams } = render(md, '```mermaid\nA\n```\n\n```mermaid\nB\n```\n');
  assert.equal(diagrams.length, 2);
  const out = fillDiagrams(html, [{ svg: '<svg id="d0"></svg>' }, { error: 'bad <b>' }], escape);
  assert.match(out, /<div class="pp-mermaid"><svg id="d0"><\/svg><\/div>/);
  assert.match(out, /Diagram error: bad &lt;b&gt;<\/p><pre class="pp-mermaid-source"><code>B\n/);
  assert.doesNotMatch(out, /pp-diagram:/);
  // A result that never came keeps the code block.
  assert.match(fillDiagrams(html, [], escape), /<pre class="pp-mermaid-source"><code>A\n/);
});

test('R18: a document cannot forge the diagram marker', () => {
  const { html, diagrams } = render(md, '<!--pp-diagram:0--><pre class="pp-mermaid-source">x</pre>\n');
  assert.deepEqual(diagrams, []);
  assert.equal(fillDiagrams(html, [{ svg: '<svg>' }], escape), html);
});

test('R13: Mermaid is not in the main bundle; it loads as a separate chunk', () => {
  const viewer = new URL('../dist/markdown/viewer.js', import.meta.url);
  assert.ok(statSync(viewer).size < 300_000, `viewer.js is ${statSync(viewer).size} bytes`);
  const source = readFileSync(viewer, 'utf8');
  assert.match(source, /import\("\.\.\/chunks\/diagrams-[\w-]+\.js"\)/);
  assert.doesNotMatch(source, /securityLevel/);
});

test('licence: the EPL/GPL elkjs layout engine is not bundled', () => {
  const dir = new URL('../dist/chunks/', import.meta.url);
  const chunks = readdirSync(dir).map((name) => readFileSync(new URL(name, dir), 'utf8'));
  assert.ok(chunks.some((code) => code.includes('The ELK layout is not included in previewPlus')));
  assert.ok(!chunks.some((code) => code.includes('org.eclipse.elk')));
});
