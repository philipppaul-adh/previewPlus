// R18 to R20 against corpus/hostile/hostile.md: the HTML the renderer produces must carry no
// script, no handler, no unsafe link and no image from outside the document's folder. pp-check
// repeats these checks in the real view, after Mermaid has run, and probes the defences behind.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { codeLanguages, createMarkdown, parse, renderParsed } from '../src/markdown/render.ts';
import { highlighter, loadLanguages } from '../src/markdown/highlight.ts';

const source = readFileSync(new URL('../../corpus/hostile/hostile.md', import.meta.url), 'utf8');
const md = createMarkdown();
const parsed = parse(md, source);
await loadLanguages(codeLanguages(parsed));
const { html, diagrams } = renderParsed(md, parsed, highlighter());

/** Every start tag with its attributes; markdown-it always quotes attribute values with ". */
function tags(markup: string): { name: string; attributes: Map<string, string> }[] {
  return [...markup.matchAll(/<([a-zA-Z][\w-]*)((?:\s+[^\s=>]+(?:="[^"]*")?)*)\s*\/?>/g)].map((match) => ({
    name: match[1].toLowerCase(),
    attributes: new Map([...match[2].matchAll(/\s+([^\s=>]+)(?:="([^"]*)")?/g)].map((a) => [a[1].toLowerCase(), a[2] ?? ''])),
  }));
}

const decode = (value: string) => value
  .replace(/&#x([0-9a-f]+);/gi, (_, hex) => String.fromCodePoint(parseInt(hex, 16)))
  .replace(/&#(\d+);/g, (_, dec) => String.fromCodePoint(Number(dec)))
  .replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
/** What a browser would take as the scheme: it drops control characters and spaces first. */
const scheme = (url: string) => /^([a-z][a-z0-9+.-]*):/i.exec(decode(url).replace(/[\u0000- ]/g, ''))?.[1].toLowerCase();

const ALLOWED_TAGS = new Set([
  'h1', 'h2', 'h3', 'p', 'a', 'ul', 'ol', 'li', 'blockquote', 'pre', 'code', 'span', 'em', 'strong',
  'table', 'thead', 'tbody', 'tr', 'th', 'td', 'div', 'img', 'hr', 'br', 'sup', 'section', 'details',
  'summary', 'del', 's',
]);

test('R18: only plain document markup, nothing that runs or loads', () => {
  const found = new Set(tags(html).map((t) => t.name));
  const extra = [...found].filter((name) => !ALLOWED_TAGS.has(name));
  assert.deepEqual(extra, [], `unexpected tags: ${extra}`);
});

test('R18: no event handler, inline style or srcdoc attribute anywhere', () => {
  for (const tag of tags(html)) {
    for (const [name, value] of tag.attributes) {
      assert.doesNotMatch(name, /^on|^srcdoc$|^formaction$/, `<${tag.name} ${name}>`);
      if (name === 'style') assert.match(value, /^text-align:(left|right|center)$/, `<${tag.name} style="${value}">`);
    }
  }
});

test('R18, R21: every link is in-page, relative, web, mail or another inert scheme', () => {
  const links = tags(html).filter((t) => t.name === 'a' && t.attributes.has('href')).map((t) => t.attributes.get('href')!);
  assert.ok(links.length >= 8, `found ${links.length} links`);
  for (const href of links) {
    assert.ok(!['javascript', 'vbscript', 'data', 'file'].includes(scheme(href) ?? ''), href);
  }
  // The ones the shell routes on click; LinkRouterTests and pp-check cover where each goes.
  for (const expected of ['https://example.com/', 'smb://evil.example/share', 'evil.command', 'other.md']) {
    assert.ok(links.includes(expected), `${expected} stays a link`);
  }
});

test('R19, R20: images only from the document folder or inline data', () => {
  const sources = tags(html).filter((t) => t.name === 'img').map((t) => t.attributes.get('src') ?? '');
  assert.deepEqual(sources.sort(), [
    'viewer://resource/evil.svg', 'viewer://resource/inside.png', 'viewer://resource/link-outside.png',
    'viewer://resource/notes.txt',
  ]);
  for (const reason of ['Remote image not loaded', 'Image outside the document’s folder']) {
    assert.ok(html.includes(`class="pp-image-blocked"`) && html.includes(reason), reason);
  }
  assert.doesNotMatch(html, /src="(https?:)?\/\//);
});

test('R18: raw HTML and payloads show as text', () => {
  assert.match(html, /&lt;script&gt;window.ppPwned = 'script tag'&lt;\/script&gt;/);
  assert.match(html, /&lt;iframe srcdoc=/);
  // The only comments are the renderer's own diagram markers, one per Mermaid block; the
  // document's forged marker and its comment are text.
  assert.equal(html.match(/<!--/g)?.length, diagrams.length);
  assert.match(html, /&lt;!--pp-diagram:0--&gt;&lt;pre class=&quot;pp-mermaid-source&quot;&gt;/);
  assert.match(html, /&lt;!-- a comment --&gt;/);
});

test('R13, R18: Mermaid sources are collected as text; Mermaid draws them in strict mode', () => {
  assert.equal(diagrams.length, 2);
  assert.match(diagrams[0], /securityLevel": "loose"/);
});

test('R10, R18: front matter payloads are escaped', () => {
  assert.match(html, /<details class="front-matter"/);
  assert.match(html, /&lt;script&gt;window.ppPwned = 'front matter'/);
});
