import { test } from 'node:test';
import assert from 'node:assert/strict';
import { copyable, leavesCommandOpen } from '../src/markdown/code-copy.ts';
import { COUNT_LIMIT, countWords, formatStats, readingMinutes, sectionTasks, type Item } from '../src/markdown/stats.ts';
import { MAX_ZOOM, MIN_ZOOM, clampZoom, fitZoom } from '../src/markdown/lightbox.ts';

test('copy: code is copied as written, without the fence\'s final newline', () => {
  assert.deepEqual(copyable('let a = 1\nlet b = 2\n', 'js'), { text: 'let a = 1\nlet b = 2', commands: false });
  assert.deepEqual(copyable('  indented\n\n  kept\n', ''), { text: '  indented\n\n  kept', commands: false });
});

test('copy: a terminal session gives its commands, without prompts or output', () => {
  const session = '$ station-status\nanemo-2  ok\n$ station-sync --since yesterday\nsynced 144 readings\n';
  for (const label of ['console', 'shellsession', 'terminal', 'shell', 'Console']) {
    assert.deepEqual(copyable(session, label), { text: 'station-status\nstation-sync --since yesterday', commands: true }, label);
  }
  assert.equal(copyable('% brew install x \\\n> --cask\n', 'console').text, 'brew install x \\\n--cask');
  // A session without prompts is copied as it stands.
  assert.deepEqual(copyable('just output\n', 'console'), { text: 'just output', commands: false });
});

test('copy: multi-line commands keep their continuation lines, and output stays out', () => {
  // Continued with a backslash, the next line indented and without a prompt.
  assert.equal(copyable('$ docker run \\\n    --rm -it alpine\nOutput line\n', 'console').text,
    'docker run \\\n    --rm -it alpine');
  // npm prints "> " lines as output; they follow a complete command, so they are not commands.
  assert.equal(copyable('$ npm run build\n\n> app@1.0.0 build\n> esbuild src\n\ndone\n', 'console').text, 'npm run build');
  // A pipe, && or an open quote carries on to the next line.
  assert.equal(copyable('$ cat log |\n> grep error\nmatch\n', 'console').text, 'cat log |\ngrep error');
  assert.equal(copyable('$ make &&\n  make install\nok\n', 'console').text, 'make &&\n  make install');
  assert.equal(copyable('$ echo "two\nlines"\ntwo\nlines\n', 'console').text, 'echo "two\nlines"');
  // A heredoc runs to its end marker; the terminal shows "> " before each of its lines.
  assert.equal(copyable('$ cat <<EOF > out.txt\n> hello\n> EOF\nwritten\n', 'console').text, 'cat <<EOF > out.txt\nhello\nEOF');
  assert.equal(leavesCommandOpen('cat <<EOF'), true);
  assert.equal(leavesCommandOpen("echo 'it''s'"), false);
  assert.equal(leavesCommandOpen('echo \\"quoted'), false, 'an escaped quote does not open one');
});

test('copy: a shell block whose every line starts with "$ " loses the prompt', () => {
  assert.deepEqual(copyable('$ npm ci\n\n$ npm test\n', 'sh'), { text: 'npm ci\n\nnpm test', commands: true });
  // Mixed lines are kept: "$" may be part of the code.
  assert.equal(copyable('$ npm ci\necho $HOME\n', 'bash').text, '$ npm ci\necho $HOME');
  assert.equal(copyable('price = $5\n', 'python').commands, false);
});

test('stats: words are counted as the system segments them, also in Chinese and Japanese', () => {
  assert.equal(countWords(''), 0);
  assert.equal(countWords('The station logs wind, rain and tide.'), 7);
  assert.equal(countWords('  spaced   out\n\nwords  '), 3);
  assert.ok(countWords('港の気象観測所') >= 2, 'CJK text counts as more than one word');
  assert.equal(countWords('— · → ✓'), 0, 'punctuation and symbols are not words');
});

test('stats: very long text is sampled and scaled, not counted word by word', () => {
  const text = 'word '.repeat(COUNT_LIMIT / 5 * 3); // three times the limit
  const words = countWords(text);
  assert.ok(Math.abs(words - COUNT_LIMIT / 5 * 3) / words < 0.01, `${words}`);
});

test('stats: reading time rounds to whole minutes, at least one for any text', () => {
  assert.equal(readingMinutes(0), 0);
  assert.equal(readingMinutes(10), 1);
  assert.equal(readingMinutes(3240), 14);
});

test('stats: tasks count toward every section that contains them, subsections included', () => {
  const h = (level: number, id: string): Item => ({ kind: 'heading', level, id });
  const t = (done: boolean): Item => ({ kind: 'task', done });
  const items = [h(1, 'plan'), h(2, 'week-1'), t(true), t(true), h(3, 'details'), t(false),
    h(2, 'week-2'), t(false), h(2, 'notes'), h(1, 'appendix'), t(true)];
  const counts = sectionTasks(items);
  assert.deepEqual(counts.get('plan'), { done: 2, total: 4 });
  assert.deepEqual(counts.get('week-1'), { done: 2, total: 3 });
  assert.deepEqual(counts.get('details'), { done: 0, total: 1 });
  assert.deepEqual(counts.get('week-2'), { done: 0, total: 1 });
  assert.equal(counts.has('notes'), false, 'sections without tasks get no count');
  assert.deepEqual(counts.get('appendix'), { done: 1, total: 1 });
});

test('stats: the summary line', () => {
  assert.equal(formatStats(3240, { done: 12, total: 31 }), '3,240 words · 14 min · 12 of 31 tasks done');
  assert.equal(formatStats(1, { done: 0, total: 0 }), '1 word · 1 min');
  assert.equal(formatStats(0, { done: 0, total: 0 }), '0 words');
});

test('enlarge: pictures fit the space but never grow past actual size', () => {
  assert.equal(fitZoom(400, 300, 800, 600), 1);
  assert.equal(fitZoom(1600, 600, 800, 600), 0.5);
  assert.equal(fitZoom(800, 1200, 800, 600), 0.5);
  assert.equal(fitZoom(0, 0, 800, 600), 1);
  assert.equal(clampZoom(100), MAX_ZOOM);
  assert.equal(clampZoom(0), MIN_ZOOM);
});
