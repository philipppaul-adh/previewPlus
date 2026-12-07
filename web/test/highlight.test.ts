import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import hljs from 'highlight.js/lib/core';
import { codeLanguages, createMarkdown, parse, render } from '../src/markdown/render.ts';
import {
  ALIASES, DEFAULT_BUDGET, EMBEDS, LANGUAGES, allLoaded, highlighter, loadLanguages, resolveLanguage,
} from '../src/markdown/highlight.ts';

const md = createMarkdown();
const fence = (label: string, code: string) => '```' + label + '\n' + code + '\n```\n';

test('R9: the labels of fenced code are collected, without Mermaid and unlabelled blocks', () => {
  const source = fence('JS', 'x') + fence('python title="a.py"', 'y') + fence('mermaid', 'graph LR')
    + fence('', 'plain') + '    indented\n' + fence('js', 'again');
  assert.deepEqual([...codeLanguages(parse(md, source))], ['js', 'python']);
});

test('R9: labelled code is highlighted once its language is loaded', async () => {
  await loadLanguages(['js', 'py']);
  const highlight = highlighter();
  const js = render(md, fence('js', 'const answer = 42; // why'), highlight).html;
  assert.match(js, /^<pre><code class="language-js"><span class="hljs-keyword">const<\/span>/);
  assert.match(js, /<span class="hljs-number">42<\/span>/);
  assert.match(js, /<span class="hljs-comment">\/\/ why<\/span>/);
  const py = render(md, fence('Python', 'def f():\n    return "s"'), highlight).html;
  assert.match(py, /<span class="hljs-keyword">def<\/span>/);
  assert.match(py, /<span class="hljs-string">&quot;s&quot;<\/span>/);
});

test('R9: unknown and unloaded languages stay plain, escaped text', async () => {
  const highlight = highlighter();
  for (const label of ['klingon', 'cobol']) {
    assert.equal(render(md, fence(label, 'a < b'), highlight).html,
      `<pre><code class="language-${label}">a &lt; b\n</code></pre>\n`);
  }
});

test('R9, R18: code is escaped, so it cannot close its block or add markup', async () => {
  await loadLanguages(['html', 'js']);
  const highlight = highlighter();
  for (const label of ['html', 'js', 'unknown']) {
    const out = render(md, fence(label, '</code></pre><script>alert(1)</script><img src=x onerror=alert(1)>'), highlight).html;
    assert.doesNotMatch(out, /<script|<img|<\/pre><script/, label);
    assert.equal(out.match(/<\/pre>/g)?.length, 1, label);
  }
  // A label is escaped where markdown-it puts it in the class.
  const label = render(md, '```"><script>x</script>\ncode\n```\n', highlight).html;
  assert.doesNotMatch(label, /<script/);
});

test('R9: HTML blocks colour their embedded CSS and JavaScript', async () => {
  await loadLanguages(['html']);
  const out = render(md, fence('html', '<style>p { color: red }</style>\n<script>let x = 1</script>'), highlighter()).html;
  assert.match(out, /<span class="hljs-attribute">color<\/span>/);
  assert.match(out, /<span class="hljs-keyword">let<\/span>/);
});

test('R9: every alias a language declares resolves to it, and every alias names a supported language', () => {
  for (const [name, load] of Object.entries(LANGUAGES)) {
    assert.equal(resolveLanguage(name), name);
    assert.equal(typeof load, 'function');
  }
  for (const [alias, name] of Object.entries(ALIASES)) assert.ok(name in LANGUAGES, `${alias} -> ${name}`);
  for (const [name, embedded] of Object.entries(EMBEDS)) {
    for (const e of [name, ...embedded]) assert.ok(e in LANGUAGES, e);
  }
  assert.equal(resolveLanguage('constructor'), undefined, 'no prototype keys');
  assert.equal(resolveLanguage('toString'), undefined);
});

test('R9: the aliases match the ones the languages declare themselves', async () => {
  for (const [name, load] of Object.entries(LANGUAGES)) {
    const definition = (await load()).default(hljs);
    for (const alias of definition.aliases ?? []) {
      assert.equal(ALIASES[alias.toLowerCase()], name, `${name} declares ${alias}`);
    }
  }
});

test('R9: only the languages a document uses are registered', async () => {
  const before = new Set(hljs.listLanguages());
  await loadLanguages(['rs', 'klingon']);
  const added = hljs.listLanguages().filter((name) => !before.has(name));
  assert.ok(added.length <= 1 && hljs.getLanguage('rust'), `added ${added}`);
  assert.equal(hljs.getLanguage('swift'), undefined);
});

test('R9: allLoaded tells whether a render can colour code without waiting', async () => {
  assert.equal(allLoaded(['klingon']), true, 'unknown labels need nothing');
  assert.equal(allLoaded(['scala']), false);
  await loadLanguages(['scala']);
  assert.equal(allLoaded(['scala', 'klingon']), true);
  assert.equal(allLoaded(['md']), false, 'Markdown embeds HTML, which embeds CSS and JavaScript');
  await loadLanguages(['md']);
  assert.equal(allLoaded(['md']), true);
});

test('R9: code past the budget stays plain, so huge files render quickly', async () => {
  await loadLanguages(['js']);
  const highlight = highlighter(30);
  assert.match(highlight('let a = 1', 'js'), /hljs-keyword/);
  assert.equal(highlight('let b = 2; let c = 3; let d = 4', 'js'), '', 'over the remaining budget');
  assert.match(highlight('let e', 'js'), /hljs-keyword/, 'a small block still fits');
  assert.ok(DEFAULT_BUDGET >= 500_000);
});

test('R9: highlight.js is not in the main bundle; each language is its own chunk', () => {
  const viewer = readFileSync(new URL('../dist/markdown/viewer.js', import.meta.url), 'utf8');
  assert.doesNotMatch(viewer, /registerLanguage|ignoreIllegals/);
  const dir = new URL('../dist/chunks/', import.meta.url);
  const chunks = readdirSync(dir).map((name) => readFileSync(new URL(name, dir), 'utf8'));
  assert.ok(chunks.some((text) => text.includes('ignoreIllegals')), 'the highlighter chunk exists');
  // One chunk per language: no chunk holds both Swift's and Rust's keywords.
  const swift = chunks.filter((text) => text.includes('fileprivate'));
  const rust = chunks.filter((text) => text.includes('macro_rules!'));
  assert.ok(swift.length > 0 && rust.length > 0 && !swift.some((text) => rust.includes(text)));
});
