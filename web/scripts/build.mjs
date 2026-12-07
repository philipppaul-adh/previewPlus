// Bundles the web assets into dist/ for the app bundle (offline, D6).
import { build } from 'esbuild';
import { cp, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const dist = path.join(root, 'dist');
const watch = process.argv.includes('--dev');

await rm(dist, { recursive: true, force: true });
await mkdir(dist, { recursive: true });

// Mermaid's optional ELK layout (`layout: elk`) pulls in elkjs, which is EPL-2.0 / GPL-3.0 and
// 1.5 MB. It is left out: such diagrams show an error and their source instead.
const withoutElk = {
  name: 'without-elk',
  setup(b) {
    b.onResolve({ filter: /^elkjs(\/|$)/ }, (args) => ({ path: args.path, namespace: 'without-elk' }));
    b.onLoad({ filter: /.*/, namespace: 'without-elk' }, () => ({
      contents: 'export default class { constructor() { throw new Error('
        + '"The ELK layout is not included in previewPlus. Remove layout: elk to use the default layout."); } }',
      loader: 'js',
    }));
  },
};

await build({
  absWorkingDir: root,
  plugins: [withoutElk],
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

// Quick Look extension: one classic script for JavaScriptCore (no modules, no lazy chunks) and
// one stylesheet. scripts/build-app.sh moves dist/quicklook into the extension's Resources.
await build({
  absWorkingDir: root,
  entryPoints: { 'quicklook/render': 'src/quicklook/render-ql.ts' },
  outdir: 'dist',
  bundle: true,
  format: 'iife',
  target: 'safari17',
  minify: !watch,
  legalComments: 'none',
  logLevel: 'warning',
});
await writeFile(path.join(dist, 'quicklook/preview.css'), (await Promise.all(
  ['src/shared/theme.css', 'src/markdown/markdown.css', 'src/quicklook/quicklook.css']
    .map((file) => readFile(path.join(root, file), 'utf8')),
)).join('\n'));

for (const [from, to] of [
  ['src/markdown/index.html', 'markdown/index.html'],
  ['src/markdown/markdown.css', 'markdown/markdown.css'],
  ['src/shared/theme.css', 'shared/theme.css'],
]) {
  await mkdir(path.dirname(path.join(dist, to)), { recursive: true });
  await cp(path.join(root, from), path.join(dist, to));
}
console.log('web assets built in', path.relative(process.cwd(), dist) || 'dist');
