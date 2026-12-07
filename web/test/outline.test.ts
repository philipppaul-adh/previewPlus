import { test } from 'node:test';
import assert from 'node:assert/strict';
import { buildOutline, countNodes, type Heading, type OutlineNode } from '../src/markdown/outline.ts';

const h = (level: number, id: string): Heading => ({ level, id, text: id });
const shape = (nodes: OutlineNode[]): unknown => nodes.map((n) => (n.children.length ? [n.id, shape(n.children)] : n.id));

test('TOC: nests headings by level', () => {
  const outline = buildOutline([h(2, 'a'), h(3, 'a1'), h(3, 'a2'), h(4, 'a2x'), h(2, 'b')]);
  assert.deepEqual(shape(outline), [['a', ['a1', ['a2', ['a2x']]]], 'b']);
});

test('TOC: a single title heading is dropped as a level', () => {
  const outline = buildOutline([h(1, 'title'), h(2, 'a'), h(2, 'b')]);
  assert.deepEqual(shape(outline), ['a', 'b']);
});

test('TOC: several h1s stay as roots', () => {
  assert.deepEqual(shape(buildOutline([h(1, 'x'), h(2, 'x1'), h(1, 'y')])), [['x', ['x1']], 'y']);
});

test('TOC: skipped levels nest one step', () => {
  assert.deepEqual(shape(buildOutline([h(2, 'a'), h(4, 'deep'), h(3, 'mid'), h(2, 'b')])), [['a', ['deep', 'mid']], 'b']);
});

test('TOC: h5 and h6 and headings without ids are left out', () => {
  const outline = buildOutline([h(2, 'a'), h(5, 'five'), h(6, 'six'), h(3, '')]);
  assert.deepEqual(shape(outline), ['a']);
  assert.equal(countNodes(outline), 1);
});
