# Third-party components

Every dependency is pinned to an exact version and must be maintained and licensed MIT, BSD or
Apache 2.0 (docs/intend.md §7.5).

## Shipped in the app bundle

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
| markdown-it-anchor | Unlicense, not on the allowed list; heading anchors are written in-house |
| markdown-it-task-lists | Unmaintained since 2018; task lists are written in-house |
| markdown-it-front-matter | Small enough to write in-house (`web/src/markdown/front-matter.ts`) |
| github-markdown-css | Brings its own colour palette; R17 needs one variable set, so `markdown.css` follows its layout and uses the theme variables |
