// Bundles the web assets into dist/ for the app bundle (offline, D6).
import { build } from 'esbuild';
import { cp, mkdir, rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const dist = path.join(root, 'dist');
const watch = process.argv.includes('--dev');

await rm(dist, { recursive: true, force: true });
await mkdir(dist, { recursive: true });

await build({
  absWorkingDir: root,
  entryPoints: { 'markdown/viewer': 'src/markdown/main.ts' },
  outdir: 'dist',
  bundle: true,
  format: 'esm',
  splitting: true, // lazy chunks for highlighting, diagrams, math
  chunkNames: 'chunks/[name]-[hash]',
  target: 'safari17',
  minify: !watch,
  sourcemap: watch ? 'inline' : false,
  legalComments: 'none',
  logLevel: 'warning',
});

for (const [from, to] of [
  ['src/markdown/index.html', 'markdown/index.html'],
  ['src/markdown/markdown.css', 'markdown/markdown.css'],
  ['src/shared/theme.css', 'shared/theme.css'],
]) {
  await mkdir(path.dirname(path.join(dist, to)), { recursive: true });
  await cp(path.join(root, from), path.join(dist, to));
}
console.log('web assets built in', path.relative(process.cwd(), dist) || 'dist');
