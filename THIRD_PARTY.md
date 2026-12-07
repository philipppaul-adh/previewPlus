# Third-party components

Every dependency is pinned to an exact version and must be maintained and licensed MIT, BSD or
Apache 2.0 (docs/intend.md §7.5).

## Shipped in the app bundle

### Always loaded

Bundled into `web/dist/markdown/viewer.js`.

| Package | Version | License | Purpose |
|---|---|---|---|
| markdown-it | 15.0.3 | MIT | CommonMark and GFM parser |
| markdown-it-footnote | 4.0.0 | MIT | Footnotes |
| linkify-it | 6.1.0 | MIT | Autolinks (markdown-it dependency) |
| mdurl | 2.1.0 | MIT | URL parsing (markdown-it dependency) |
| uc.micro | 3.0.0 | MIT | Unicode classes (markdown-it dependency) |
| punycode.js | 2.3.1 | MIT | Domain names (markdown-it dependency) |
| entities | 8.1.0 | BSD-2-Clause | HTML entities (markdown-it dependency) |

### Code highlighting (loaded only for documents with labelled code, R9)

Bundled into `web/dist/chunks/`: the core in one chunk, each language in its own.

| Package | Version | License | Purpose |
|---|---|---|---|
| highlight.js | 11.12.0 | BSD-3-Clause | Syntax highlighting (no dependencies) |

### Diagrams (loaded only for documents with a Mermaid block, R13)

Bundled into `web/dist/chunks/`. Versions as resolved by `web/package-lock.json`.

| Package | Version | License | Purpose |
|---|---|---|---|
| mermaid | 12.4.1 | MIT | Diagrams |
| @mermaid-js/parser | 2.0.1 | MIT | Diagram grammars |
| chevrotain, @chevrotain/cst-dts-gen, gast, regexp-to-ast, utils | 13.2.0 | Apache-2.0 | Parser toolkit |
| d3 and its modules (d3-array, -axis, -brush, -chord, -color, -contour, -delaunay, -dispatch, -drag, -dsv, -fetch, -force, -format, -geo, -hierarchy, -interpolate, -path, -polygon, -quadtree, -random, -scale, -scale-chromatic, -selection, -shape, -time, -time-format, -timer, -transition, -zoom), internmap | 7.9.2 (modules 1.x–4.x) | ISC | Drawing |
| d3-array 2, d3-ease, d3-path 1, d3-shape 1, d3-sankey | various | BSD-3-Clause | Drawing (older majors used by d3-sankey) |
| dagre-d3-es | 7.0.14 | MIT | Graph layout |
| cytoscape, cytoscape-cose-bilkent, cytoscape-fcose, cose-base (1, 2), layout-base (1, 2) | 3.35.0 / 4.1.0 / 2.2.0 | MIT | Mind map and architecture layout |
| dompurify | 3.5.1 | Apache-2.0 (dual MPL-2.0 OR Apache-2.0; used under Apache-2.0) | Sanitises diagram labels |
| katex | 0.18.10 | MIT | Math in diagram labels |
| khroma | 2.1.0 | MIT (licence file; not declared in package.json) | Colour maths |
| @braintree/sanitize-url | 7.1.2 | MIT | Link sanitising |
| @iconify/utils | 3.1.8 | MIT | Icons in architecture diagrams |
| @upsetjs/venn.js | 2.0.0 | MIT | Venn diagrams |
| dayjs | 1.11.23 | MIT | Dates in Gantt charts |
| es-toolkit | 1.53.2 | MIT | Utilities |
| lodash-es | 4.18.1 | MIT | Utilities |
| marked | 16.4.2 | MIT | Markdown in diagram labels |
| roughjs | 4.6.6 | MIT | Hand-drawn look |
| stylis | 4.4.0 | MIT | Diagram CSS |
| ts-dedent | 2.3.0 | MIT | Text helper |

**ISC is not on the §7.5 list.** D3 is ISC-licensed and Mermaid cannot run without it. ISC is a
permissive licence equivalent to MIT; accepted as a deviation.

**elkjs is left out.** Mermaid 12 lays out diagrams with ELK by default, which needs elkjs
(EPL-2.0 OR GPL-3.0-or-later, 1.5 MB). `web/scripts/build.mjs` replaces it with a stub, and
`diagrams.ts` sets Mermaid's classic dagre layout (MIT) as the default instead. A diagram that
asks for `layout: elk` itself shows an error and its source.

To regenerate this list, read the packages at the top of `web/dist/THIRD_PARTY_LICENSES.txt`:
`web/scripts/build.mjs` writes it from esbuild's metafile, with each bundled package's licence
and notice files, and the app ships it (the bundles drop license comments).

markdown-it also depends on argparse (PSF-2.0) for its command-line tool. The bundle does not
include it; `scripts/test.sh` does not check this, so re-check after upgrading markdown-it.

## Build-time only

| Package | Version | License | Purpose |
|---|---|---|---|
| esbuild | 0.28.2 | MIT | Bundles the web assets |
| typescript | 7.0.2 | Apache-2.0 | Type checking |
| @types/node | 24.4.0 | MIT | Types for the Node tests (pulls in undici-types, MIT) |

## Rejected

| Package | Reason |
|---|---|
| Shiki | The spec's first choice; about 10x slower than highlight.js to colour a first block, with 4x larger output (see README) |
| markdown-it-anchor | Unlicense, not on the allowed list; heading anchors are written in-house |
| markdown-it-task-lists | Unmaintained since 2018; task lists are written in-house |
| markdown-it-front-matter | Small enough to write in-house (`web/src/markdown/front-matter.ts`) |
| github-markdown-css | Brings its own colour palette; R17 needs one variable set, so `markdown.css` follows its layout and uses the theme variables |
