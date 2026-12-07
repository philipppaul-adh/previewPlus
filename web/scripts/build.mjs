// Bundles the web assets into dist/ for the app bundle (offline, D6).
import { build } from 'esbuild';
import { cp, mkdir, readFile, readdir, rm, writeFile } from 'node:fs/promises';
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

const viewer = await build({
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
  legalComments: 'external', // collected into THIRD_PARTY_LICENSES.txt below
  metafile: true,
  logLevel: 'warning',
});

// Quick Look extension: one classic script for JavaScriptCore (no modules, no lazy chunks) and
// one stylesheet. scripts/build-app.sh moves dist/quicklook into the extension's Resources.
const quickLook = await build({
  absWorkingDir: root,
  entryPoints: { 'quicklook/render': 'src/quicklook/render-ql.ts' },
  outdir: 'dist',
  bundle: true,
  format: 'iife',
  target: 'safari17',
  minify: !watch,
  legalComments: 'external', // collected into THIRD_PARTY_LICENSES.txt below
  metafile: true,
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
await writeFile(path.join(dist, 'THIRD_PARTY_LICENSES.txt'),
  await thirdPartyLicenses([viewer.metafile, quickLook.metafile]) + await sourceNotices(dist));

/**
 * The license comments esbuild found in the bundled source files (legalComments: 'external'),
 * merged and with the .LEGAL.txt files removed. They carry notices that a package's own licence
 * file can miss, such as code it copied from another project with its copyright line.
 */
async function sourceNotices(dir) {
  const entries = new Set();
  for (const name of await readdir(dir, { recursive: true })) {
    if (!name.endsWith('.LEGAL.txt')) continue;
    const file = path.join(dir, name);
    const text = (await readFile(file, 'utf8')).replace(/^Bundled license information:\s*/, '');
    for (const entry of text.split(/\n\s*\n(?=\S)/)) if (entry.trim()) entries.add(entry.trim());
    await rm(file);
  }
  if (entries.size === 0) return '';
  return `\n${'='.repeat(72)}\n\nNotices in the bundled source files\n${'-'.repeat(72)}\n\n`
    + `${[...entries].sort().join('\n\n')}\n`;
}

/**
 * The licence texts of every npm package whose code went into a bundle. MIT, BSD, ISC and Apache
 * 2.0 all ask that copies keep the copyright notice and licence; the bundles drop their comments,
 * so the app ships this file. A package without a licence file stops the build.
 */
async function thirdPartyLicenses(metafiles) {
  const packages = new Set();
  for (const metafile of metafiles) {
    for (const input of Object.keys(metafile.inputs)) {
      const match = /^(.*node_modules\/(?:@[^/]+\/)?[^/]+)\//.exec(input);
      if (match) packages.add(match[1]);
    }
  }
  const sections = [];
  const missing = [];
  for (const dir of [...packages].sort()) {
    const info = JSON.parse(await readFile(path.join(root, dir, 'package.json'), 'utf8'));
    const files = (await readdir(path.join(root, dir)))
      .filter((name) => /^(licen[sc]e|copying|notice)(\b|[._-]|$)/i.test(name)).sort();
    if (!files.some((name) => !/^notice/i.test(name))) missing.push(`${info.name}@${info.version}`);
    const texts = await Promise.all(files.map((name) => readFile(path.join(root, dir, name), 'utf8')));
    const license = typeof info.license === 'string' ? info.license : info.license?.type ?? 'not declared; see the licence file';
    sections.push(`${info.name} ${info.version} (${license})\n${'-'.repeat(72)}\n\n${texts.map((t) => t.trim()).join('\n\n')}\n`);
  }
  if (missing.length > 0) {
    throw new Error(`no licence file in: ${missing.join(', ')}. Add its licence text to web/scripts/build.mjs.`);
  }
  return `previewPlus includes the following third-party software. Each is listed with its version,
its licence, and the licence and notice files its package ships.

${'='.repeat(72)}

${sections.join(`\n${'='.repeat(72)}\n\n`)}`;
}

console.log('web assets built in', path.relative(process.cwd(), dist) || 'dist');
