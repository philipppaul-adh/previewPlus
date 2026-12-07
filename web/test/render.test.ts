import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createMarkdown, render } from '../src/markdown/render.ts';
import { githubSlug, Slugger } from '../src/markdown/heading-anchors.ts';
import { parseProperties, splitFrontMatter } from '../src/markdown/front-matter.ts';
import { classifyImage } from '../src/markdown/images.ts';

const md = createMarkdown();
const html = (source: string) => render(md, source).html;

test('R7: GFM tables, wrapped so wide ones scroll', () => {
  const out = html('| a | b |\n|---|--:|\n| 1 | 2 |\n');
  assert.match(out, /<div class="table-wrap">\s*<table>/);
  assert.match(out, /<th>a<\/th>/);
  assert.match(out, /<td style="text-align:right" class="nowrap">2<\/td>/);
  assert.match(out, /<\/table>\s*<\/div>/);
});

test('R7: short cells without spaces do not wrap', () => {
  const out = html('| a | b |\n|---|---|\n| eu-central-1 | two words |\n');
  assert.match(out, /<td class="nowrap">eu-central-1<\/td>/);
  assert.match(out, /<td>two words<\/td>/);
});

test('R7: strikethrough', () => {
  assert.match(html('~~gone~~'), /<s>gone<\/s>/);
});

test('R7: autolinks for URLs, www. and email, not bare domain-like words', () => {
  assert.match(html('see https://example.com/a?b=1'), /<a href="https:\/\/example.com\/a\?b=1">/);
  assert.match(html('see www.example.com'), /<a href="http:\/\/www.example.com">www.example.com<\/a>/);
  assert.match(html('mail a@example.com'), /<a href="mailto:a@example.com">/);
  assert.doesNotMatch(html('the file config.md and node.js'), /<a /);
});

test('R7: task lists become read-only checkboxes', () => {
  const out = html('- [ ] open\n- [x] done\n- [X] also\n- plain\n');
  assert.match(out, /<ul class="contains-task-list">/);
  assert.match(out, /<li class="task-list-item"><span class="task-list-item-checkbox" role="checkbox" aria-disabled="true" aria-checked="false"><\/span><span class="task-text">open<\/span><\/li>/);
  assert.match(out, /<li class="task-list-item checked"><span class="task-list-item-checkbox"[^>]*aria-checked="true"><\/span><span class="task-text">done<\/span>/);
  assert.equal(out.match(/aria-checked="true"/g)?.length, 2);
  assert.match(out, /<li>plain<\/li>/);
  assert.doesNotMatch(out, /\[x\]/i);
});

test('R7: nested and loose task lists', () => {
  const out = html('1. [ ] top\n   - [x] child\n\n2. [ ] loose\n\n   more\n');
  assert.match(out, /<ol class="contains-task-list">/);
  assert.match(out, /<ul class="contains-task-list">/);
  assert.equal(out.match(/class="task-list-item( checked)?"/g)?.length, 3);
});

test('R7: brackets that are not task markers stay text', () => {
  assert.doesNotMatch(html('- [ ]x\n- [y] no\n- text [ ] later\n'), /checkbox/);
});

test('R7: footnotes', () => {
  const out = html('Claim.[^1]\n\n[^1]: Source.\n');
  assert.match(out, /<sup class="footnote-ref"><a href="#fn1" id="fnref1">\[1\]<\/a><\/sup>/);
  assert.match(out, /<section class="footnotes">/);
  assert.match(out, /<li id="fn1" class="footnote-item"><p>Source\./);
});

test('R7: a footnote cited twice shows the same number both times, as on GitHub', () => {
  const out = html('One.[^a] Two.[^a]\n\n[^a]: Source.\n');
  assert.match(out, /<a href="#fn1" id="fnref1">\[1\]<\/a>/);
  assert.match(out, /<a href="#fn1" id="fnref1:1">\[1\]<\/a>/, 'second citation: own id, same number');
  assert.doesNotMatch(out, /\[1:1\]/);
});

test('R8: headings get GitHub ids and an anchor link', () => {
  const out = html('## 11. Open Issues\n');
  assert.match(out, /<h2 id="11-open-issues"><a class="anchor" aria-hidden="true" tabindex="-1" href="#11-open-issues"><\/a>11. Open Issues<\/h2>/);
});

test('R8: slugs match github-slugger', () => {
  assert.equal(githubSlug('12. References'), '12-references');
  assert.equal(githubSlug('Grüße & Co.'), 'grüße--co');
  assert.equal(githubSlug('What’s new? (v2.0)'), 'whats-new-v20');
  assert.equal(githubSlug('snake_case Name'), 'snake_case-name');
  assert.equal(githubSlug('  lead'), '--lead');
  assert.equal(githubSlug('日本語 見出し'), '日本語-見出し');
});

test('R8: repeated headings get numbered ids', () => {
  const slugger = new Slugger();
  assert.deepEqual(['A', 'A', 'a-1', 'A'].map((t) => slugger.slug(t)), ['a', 'a-1', 'a-1-1', 'a-2']);
  const out = html('# Intro\n## Intro\n');
  assert.match(out, /id="intro"/);
  assert.match(out, /id="intro-1"/);
});

test('R8: slugs use the heading text without markup', () => {
  assert.match(html('## The `render()` *call*\n'), /id="the-render-call"/);
  assert.match(html('## [Link](https://x.y) text\n'), /id="link-text"/);
});

test('R8: in-document links keep their fragment', () => {
  assert.match(html('[go](#11-open-issues)'), /<a href="#11-open-issues">go<\/a>/);
});

test('R10: front matter is not body text', () => {
  const out = html('---\ntitle: Hello\ntags: [a]\n---\n# Body\n');
  assert.match(out, /^<details class="front-matter" open><summary>Properties<\/summary><table><tbody><tr><td>title<\/td><td>Hello<\/td><\/tr><tr><td>tags<\/td><td><span class="pill">a<\/span><\/td><\/tr><\/tbody><\/table><\/details>/);
  assert.match(out, /<h1 id="body">/);
  assert.doesNotMatch(out, /<hr>/);
  assert.doesNotMatch(out.replace(/<details[\s\S]*?<\/details>/, ''), /title/);
});

test('R10: front matter with CRLF and a ... close', () => {
  const { frontMatter, body } = splitFrontMatter('---\r\na: 1\r\n...\r\ntext');
  assert.equal(frontMatter, 'a: 1');
  assert.equal(body.trim(), 'text');
});

test('R10: front matter keeps body line numbers', () => {
  const { body } = splitFrontMatter('---\na: 1\nb: 2\n---\nline5');
  assert.equal(body.split('\n').indexOf('line5'), 4);
});

test('R10: an unclosed --- is a thematic break, not front matter', () => {
  assert.equal(splitFrontMatter('---\nno close\n').frontMatter, null);
  assert.equal(splitFrontMatter('text\n---\na\n---\n').frontMatter, null);
  assert.match(html('---\n\nafter\n'), /<hr>/);
});

test('R10: front matter is escaped', () => {
  assert.match(html('---\nx: <script>\n---\n'), /<td>&lt;script&gt;<\/td>/);
  assert.match(html('---\nx: |\n  <b>\n---\n'), /x: \|\n  &lt;b&gt;/);
});

test('R10: simple front matter becomes properties', () => {
  assert.deepEqual(parseProperties('title: "Release notes"\ndate: 2026-12-01\ntags: [release, notes]\ndraft: false\nurl: https://x.y/a\ntime: 12:30\naliases:\n  - one\n  - \'two\'\nempty:\n# comment'), [
    { key: 'title', value: { kind: 'text', text: 'Release notes' } },
    { key: 'date', value: { kind: 'text', text: '2026-12-01' } },
    { key: 'tags', value: { kind: 'list', items: ['release', 'notes'] } },
    { key: 'draft', value: { kind: 'bool', value: false } },
    { key: 'url', value: { kind: 'text', text: 'https://x.y/a' } },
    { key: 'time', value: { kind: 'text', text: '12:30' } },
    { key: 'aliases', value: { kind: 'list', items: ['one', 'two'] } },
    { key: 'empty', value: { kind: 'empty' } },
  ]);
});

test('R10: richer front matter stays raw text', () => {
  for (const yaml of ['parent:\n  child: x', 'text: |\n  line', 'a:b', 'map: {a: 1}', '- just a list']) {
    assert.equal(parseProperties(yaml), null, yaml);
  }
  assert.match(html('---\nparent:\n  child: x\n---\n'), /<summary>Front matter<\/summary><pre><code>parent:/);
});

test('R18: raw HTML shows as text', () => {
  const out = html('<script>alert(1)</script>\n\nhi <img src=x onerror=alert(1)>');
  assert.doesNotMatch(out, /<script|<img/);
  assert.match(out, /&lt;script&gt;/);
});

test('R18: javascript: and other unsafe links are not links', () => {
  const out = html('[a](javascript:alert(1)) [b](vbscript:x) [c](file:///etc/passwd) [d](data:text/html,x)');
  assert.doesNotMatch(out, /href=/);
});

test('R11: relative images load from the document folder', () => {
  assert.match(html('![logo](img/logo.png)'), /<img src="viewer:\/\/resource\/img\/logo.png" alt="logo" loading="lazy">/);
  assert.deepEqual(classifyImage('./a/../b.png'), { kind: 'local', src: 'viewer://resource/b.png' });
  assert.deepEqual(classifyImage('my%20pic.png?v=2#x'), { kind: 'local', src: 'viewer://resource/my%20pic.png' });
});

test('R19/R20: remote and outside images become placeholders', () => {
  const out = html('![chart](https://example.com/c.png)');
  assert.match(out, /<span class="pp-image-blocked" title="https:\/\/example.com\/c.png">Remote image not loaded: chart<\/span>/);
  for (const src of ['//cdn.example.com/x.png', 'http://x/y.png']) assert.equal(classifyImage(src).kind, 'blocked');
  for (const src of ['../up.png', 'a/../../up.png', '%2e%2e/up.png', '/etc/hosts']) {
    assert.deepEqual(classifyImage(src), { kind: 'blocked', reason: 'Image outside the document’s folder' }, src);
  }
});

test('R19: inline data images stay', () => {
  assert.match(html('![dot](data:image/png;base64,iVBORw0KGgo=)'), /src="data:image\/png;base64,iVBORw0KGgo="/);
});
