# previewPlus

A fast, read-only Markdown viewer for macOS. Spec: [docs/intend.md](docs/intend.md).

## Requirements

- macOS 14 or later, Apple silicon
- Command Line Tools (Xcode is not needed) and Node.js 24 or later (the web tests run TypeScript
  directly)

## Build, test, run

```sh
scripts/build-app.sh            # -> build/app.noindex/previewPlus.app (ad-hoc signed)
scripts/install.sh [--build]    # copies it to ~/Applications and registers it
scripts/test.sh                 # Swift unit tests, web unit tests, pp-check end-to-end checks, type check
scripts/snapshot.sh [files…]    # renders corpus/ to build/snapshots/*.{light,dark}.png
scripts/check-open.sh [--default]   # launches the installed app on each extension; times, R4
scripts/release.sh prepare|publish VERSION   # tag, build and publish a GitHub release
open -a previewPlus corpus/readme.md   # after install.sh
```

App name, bundle id and version live in `config/app.env`. Releases follow semantic versioning;
`scripts/release.sh` makes them (see [AGENTS.md](AGENTS.md) and [CHANGELOG.md](CHANGELOG.md)).

`install.sh` does not change which app opens Markdown files; use the app's menu (previewPlus >
Make previewPlus the Default for Markdown…). It leaves the installed copy as the only one Launch
Services knows, and fails if another copy stays registered. The build sits in a `.noindex`
folder so Spotlight does not register it as a second copy next to the installed one.

`check-open.sh` needs the app closed. It opens one file per extension with `open -a` (or, with
`--default`, with `open FILE` as Finder does), waits for the app's "first paint" log line, fails
if the Open panel appears instead, prints cold-start and warm-open times, and checks that no
file changed. It is not part of `test.sh` because it launches the real app.

## Status

M0 (skeleton), M1 (Markdown rendering), M2 (default app: R1 to R5) and M4 (code highlighting
and safety: R9, R18 to R21) are done; see the milestones in [docs/intend.md](docs/intend.md) §9.
Mermaid diagrams (R13) came early.

### M2 checks by hand

Automatic checks cover R1 to R5 (`M2Tests.swift`, `pp-check`'s M2 section, `check-open.sh`). These
need a person, since they go through macOS's own prompts and Finder:

1. Start the app from Applications with no file: the Open panel shows. Cancel: the app quits.
2. previewPlus > Make previewPlus the Default for Markdown…: the alert lists .md, .markdown,
   .mdown, .mkd and .mkdn. Confirm. macOS may ask once per file type; allow each.
3. Double-click a file of each extension in Finder: it opens in previewPlus.
4. Drop a file on the Dock icon; open one with File > Open (⌘O) and one from File > Open Recent.
5. Window > Merge All Windows: the documents become tabs.
6. Get Info on an opened file: modified date unchanged, no lock.
7. Close the last window: the app quits.

## Code highlighting (R9)

Fenced code with a language label is coloured by highlight.js in the theme colours (light and
dark, each at least 4.5:1 against the code background). Supported labels: bash/sh/zsh, c, cpp,
csharp, css, dart, diff/patch, dockerfile, elixir, go, graphql, haskell, ini/toml, java,
javascript/js/jsx, json, kotlin, lua, makefile, markdown/md, objectivec, perl, php, plaintext,
powershell, python/py, r, ruby, rust/rs, scala, scss, shell/console (a terminal session),
sql, swift, typescript/ts/tsx, xml/html/svg/plist and yaml/yml. `web/src/markdown/highlight.ts`
lists every alias. Other labels and unlabelled blocks stay plain. Past 1,000,000 characters of
code per document, the rest stays plain so huge files still open quickly.

highlight.js loads only for a document with labelled code, and each language only when a block
uses it. The first render shows the page at once with plain code and colours it right after
(about 100 ms later); colouring does not move text, since code is monospaced. Reloads colour
before the swap, so the page does not flicker.

## Reading tools

Picked from [docs/feature-ideas.md](docs/feature-ideas.md), which keeps the full list of ideas.

- **Copy on code blocks.** Hovering a code block shows Copy at its top right. A terminal session
  (`console`, `shell`, `terminal`) copies its commands without prompts or output ("Copy commands");
  a shell block whose every line starts with `$ ` loses the `$ `. One button serves all blocks.
- **Copy a heading link.** Clicking the # beside a heading copies `file.md#heading`; Option-click
  copies a Markdown link, `[Heading](file.md#heading)`. File names are percent-encoded.
- **Document stats.** The foot of the table of contents shows words, reading time (230 words a
  minute) and task progress, such as "1,583 words · 7 min · 2 of 5 tasks done"; while text is
  selected it counts the selection. Sections with tasks show their own count, such as 2/5, which
  turns the accent colour when all are done. Code, diagrams and front matter are not counted.
  Stats are worked out after the page shows, so first paint does not wait. Documents without a
  table of contents (fewer than two headings) show no stats.
- **Enlarge images and diagrams.** Clicking a picture or a Mermaid diagram shows it alone over the
  window, fitted to size. Pinch, ⌘-scroll or + and − zoom; dragging pans; double-click switches
  between fit and actual size; 0 fits; Esc or a click beside it closes. The toolbar copies the
  image file, a picture of the diagram, or the diagram's SVG. Images inside links open the link.
  Limit: Mermaid writes flowchart and mind-map labels as HTML inside the SVG. Browsers show them;
  drawing apps such as Keynote or Inkscape drop them. Copy Image works everywhere.

The page cannot reach the clipboard under the `viewer:` scheme, so it asks the shell
(`PageClipboard`), which caps text at 32 MB, reads image files again through `ResourcePolicy`
(R20), and copies a diagram's picture from a snapshot clipped to the view. Image files also go
on the clipboard as TIFF for apps that take only bitmaps, unless they are SVG or over 100
megapixels; Markdown link labels escape `*`, `_`, backticks and brackets. Tests and pp-check use
a private pasteboard, never the user's.

## Quick Look

Space on a Markdown file in Finder (.md, .markdown, .mdown, .mkd, .mkdn) shows it with
previewPlus's styles, code colours and properties table, in light and dark mode. The extension
(`Contents/PlugIns/previewPlusQuickLook.appex`) renders in JavaScriptCore with the same
markdown-it setup (`web/src/quicklook`) and returns finished HTML: no script, a policy that allows
no script and no network, raw HTML off (R18, R19). Images next to the file are attached if they
are image files inside the document's folder tree (R11, R20), up to 16 MB each and 64 MB in all;
others show as placeholders. Mermaid diagrams stay as code. Files over 512 KB show only their
first 512 KB, with a note; rendering 5 MB in JavaScriptCore took 7.5 s.

Quick Look loads only sandboxed extensions. The extension has a read-only exception for the whole
disk so it can find images next to a file (QLMarkdown does the same); its code reads only images
inside the document's folder (`ImageAccess.swift`, which mirrors `ResourcePolicy`). It also has
`allow-jit`, which makes rendering 2 to 5 times faster under the hardened runtime; only the bundled
renderer runs as script. It is ad-hoc signed like the app; QLMarkdown shipped that way for years,
but whether macOS loads it is confirmed only after install.

install.sh registers the app and with it the extension. Check with
`pluginkit -mv -p com.apple.quicklook.preview | grep previewplus` and System Settings › General ›
Login Items & Extensions › Quick Look. `qlmanage -p` does not use app extensions: test with Space
in Finder. If nothing shows, `log show --last 5m --predicate 'process == "pkd"' | grep -i previewplus`.

## Safety (R18 to R21)

Each guard works on its own and has its own checks, so one bug does not undo the rest:

- **No document script (R18).** markdown-it runs with `html: false`: raw HTML shows as text.
  markdown-it drops `javascript:`, `vbscript:`, `file:` and non-image `data:` links;
  an image with a scheme (remote, `data:`, …) is not loaded. Mermaid runs in strict security mode.
- **Content security policy (R19).** `script-src 'self'`: no inline script, no `eval`. Sent as
  a header by the `viewer:` scheme handler and as a `<meta>` in the page; a test checks they match.
- **No network (R19).** A `WKContentRuleList` blocks every load outside the `viewer:` scheme;
  DNS prefetch is off. The page loads only once the list is installed, and shows an error if it
  cannot be built.
- **Images from the document's folder only (R20).** `viewer://resource/` serves only regular
  files of image types, up to 64 MB each, whose real path (after `..` and symlinks) lies inside
  the document's folder tree.
- **No navigation (R21).** The web view cancels every navigation away from the page and routes
  it per R12: web links to the browser, Markdown files to this app, other local files revealed
  in Finder (never run), other schemes ignored.

`corpus/hostile/hostile.md` collects attacks on each guard: raw HTML vectors, obfuscated
`javascript:` links, remote, outside and symlinked images, an SVG with script, hostile Mermaid
labels and click handlers, a fence-label injection and DOM clobbering headings. Its folder holds
the companion files (`evil.svg`, `evil.command`, `other.md`, …). `pp-check` opens it in the real
view and checks that no payload ran, nothing reached a local canary server, crafted resource URLs
are refused, and every link went where R12 says. It also checks the rule list on its own: a web
view without it reaches the canary, one with it does not. For these checks the core exposes
three test hooks: `ViewerWebView.onRequest` (every `viewer:` request), `isNetworkGuarded`, and
`LinkRouter.opener` (records instead of opening).

## Layout

| Path | Content |
|---|---|
| `Sources/PreviewPlusCore/App` | App delegate, menus, default-app action |
| `Sources/PreviewPlusCore/Document` | Read-only `NSDocument`, window controller, file watcher |
| `Sources/PreviewPlusCore/Rendering` | `DocumentRenderer` protocol, registry, one renderer per format |
| `Sources/PreviewPlusCore/Web` | Shared web infrastructure: locked-down web view, `viewer:` scheme handler, link routing, find, zoom |
| `Sources/PreviewPlusApp` | Thin app entry point |
| `Sources/PreviewPlusQuickLook`, `Sources/PreviewPlusQuickLookCore` | Quick Look extension: entry point, and the JavaScriptCore renderer with image access rules (tested in `Tests/PreviewPlusQuickLookTests`) |
| `web/src/quicklook` | The renderer bundle for Quick Look and its extra CSS |
| `Sources/PPSnapshot` | `pp-snapshot` CLI: renders a file to PNG through the real renderer; `--eval` prints a JS expression's value |
| `Sources/PPCheck` | `pp-check` CLI: end-to-end checks against a real web view (focus, find, zoom, reload, anchors, light/dark); `M4Checks.swift` covers highlighting and the hostile corpus, `ReadingToolsChecks.swift` the reading tools |
| `web/` | TypeScript page scripts and CSS, bundled with esbuild into `web/dist` |
| `web/src/markdown` | Markdown renderer: markdown-it setup and plugins (`render.ts`), code highlighting (`highlight.ts`), page script, stylesheet; reading tools (`code-copy.ts`, `stats.ts`, `lightbox.ts`, `clipboard.ts`) |
| `web/src/shared/theme.css` | The one set of theme variables (R17) |
| `web/test` | Node tests for Markdown to HTML (`npm test`) |
| `corpus/` | Test documents; `code.md` for highlighting, `hostile/` for R18 to R21 |

## Deviations from the spec's guidance (§6)

- **No Xcode project.** SwiftPM builds the code and `scripts/build-app.sh` assembles the bundle,
  because Xcode is not installed. XcodeGen and `.pbxproj` are therefore not used.
- **Swift Testing instead of XCTest**, since XCTest ships only with Xcode. Checks that need a
  live web view run in `pp-check`, because `swift test` cannot host WebKit's run loop.
- **`DocumentRenderer.reload(fileURL:)`** instead of `reload()`: the watcher passes the file's
  current location, so a moved or renamed document keeps reloading. The protocol also has
  `fileExtensions` for extensions the system maps to no type (`mkd`).
- **Own stylesheet in the direction of Obsidian, not github-markdown-css.** The owner prefers
  Obsidian's look: calm greys, a purple accent, headings without rules, a quote bar in the
  accent colour, guide lines for nested lists, arrows after external links and struck-through
  done tasks. `markdown.css` takes every colour, font and size from `theme.css` (R17).
- **Front matter as properties.** Simple `key: value` front matter (text, lists, true/false)
  shows as a Properties table with tags as pills; anything richer falls back to the raw YAML.
  Both fold.
- **Wider reading column than R15.** R15 asks for about 70 characters per line; the owner chose
  a wider column with a cap: `--pp-measure: 60em` (960 px at the default size, scales with zoom).
- **View > Use Full Width** (⇧⌘L) lets content span the window. Wide tables and code blocks
  otherwise stay in the column and scroll sideways in their own box.
- **Table of contents sidebar** (View > Show Table of Contents, ⌃⌘S), built from h1–h4, with
  foldable sections and the current section highlighted. The spec put an outline sidebar after
  M6; the owner asked for it now. On by default; hidden for documents with fewer than two
  headings and in windows narrower than 720 px. Drag its right edge to resize it (160 px up to
  half the window); double-click the edge for the default width.
- **View controls overlay.** The content's top-right corner holds two buttons: Use Full Width
  and a light/dark switch. The switch sets View > Appearance (System, Light, Dark) for the
  whole app; R14 asks to follow the system, which stays the default and is one menu click away.
- View options are app-wide and remembered (UserDefaults `ViewerFullWidth`,
  `ViewerShowTableOfContents`, `ViewerTableOfContentsWidth`, `ViewerPageZoom`, `ViewerAppearance`). The shell only sets a class on the page
  (`pp-full-width`, `pp-show-toc`); the page's CSS and script decide what it means.
- **Mermaid diagrams now (R13), not in M6.** The owner asked for them early. ```` ```mermaid ````
  blocks draw with Mermaid 12 in strict security mode and redraw when the appearance changes.
  They use a print look the owner chose: black outlines on white (light on dark grey in dark
  mode), pale yellow notes, grey pie slices, all from `--pp-diagram-*` in `theme.css`. Gantt
  charts draw at the column's width; other wide diagrams shrink to fit, but not below 75%, and
  scroll sideways beyond that. The library is a separate chunk that loads only for documents with a
  diagram. A broken diagram shows Mermaid's error above its source. Mermaid 12's default ELK
  layout is left out for its licence; diagrams use the classic dagre layout. See THIRD_PARTY.md,
  which also records D3's ISC licence as a deviation.
- **Make Default pins every role and more than the Markdown type.** §6 names
  `setDefaultApplication(at:toOpenContentType:)`; the action uses it for
  `net.daringfireball.markdown` and also for the types macOS gives .mdown, .mkd and .mkdn, which
  do not conform to it. Like Finder's Change All, it sets the handler for all roles. It works
  only from an installed copy (Applications or ~/Applications), so the default never points at a
  build folder. macOS may ask the user to confirm each type.
- **Every claim at rank Alternate**, where §6's sample shows Default. Where no app is pinned as
  a type's opener, Launch Services picks by rank, so at Default installing alone could make
  previewPlus the opener, which R3 forbids. previewPlus still appears in Open With, and Make
  Default pins each type. .mdown, .mkd and .mkdn are claimed by extension as well (R1).
- **Make Default keeps the app running** until macOS's prompts are answered, even if the last
  window or the Open panel closes meanwhile (D7).
- **Unreadable files are refused at open** with AppKit's own error, instead of an empty window.
- **pp-check embeds Info.plist** (a linker section) so AppKit maps files to document types in
  the CLI as it does in the app.
- **Task list checkboxes** are drawn spans, not disabled `<input>`s: WebKit greys out disabled
  checkboxes until a ticked box is hard to see.
- **highlight.js instead of Shiki** for R9, the fallback §6 names. Measured in Node on the
  corpus: Shiki needed about 100 ms before it coloured the first block and 90 ms for 2,600 lines
  of code, with output 4x the size; highlight.js needed 8 to 10 ms. Shiki's colours come as
  inline styles from its own themes; highlight.js gives classes, which `markdown.css` maps to
  the theme variables (R17).

## Licence

MIT, see [LICENSE](LICENSE). The app bundles npm packages under MIT, BSD, ISC and Apache 2.0
licences, listed in [THIRD_PARTY.md](THIRD_PARTY.md). The web build collects their licence texts
and the license comments in their source files into `THIRD_PARTY_LICENSES.txt`, which
`build-app.sh` puts in the app's and the Quick Look extension's Resources. The build stops if a
bundled package ships no licence file.
