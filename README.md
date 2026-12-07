# previewPlus

A fast, read-only Markdown viewer for macOS. Spec: [docs/intend.md](docs/intend.md).

## Requirements

- macOS 14 or later, Apple silicon
- Command Line Tools (Xcode is not needed) and Node.js

## Build, test, run

```sh
scripts/build-app.sh            # -> build/app.noindex/previewPlus.app (ad-hoc signed)
scripts/install.sh [--build]    # copies it to ~/Applications and registers it
scripts/test.sh                 # Swift unit tests, web unit tests, pp-check end-to-end checks, type check
scripts/snapshot.sh [files…]    # renders corpus/ to build/snapshots/*.{light,dark}.png
scripts/check-open.sh [--default]   # launches the installed app on each extension; times, R4
open -a previewPlus corpus/readme.md   # after install.sh
```

App name, bundle id and version live in `config/app.env`.

`install.sh` does not change which app opens Markdown files; use the app's menu (previewPlus >
Make previewPlus the Default for Markdown…). It leaves the installed copy as the only one Launch
Services knows, and fails if another copy stays registered. The build sits in a `.noindex`
folder so Spotlight does not register it as a second copy next to the installed one.

`check-open.sh` needs the app closed. It opens one file per extension with `open -a` (or, with
`--default`, with `open FILE` as Finder does), waits for the app's "first paint" log line, fails
if the Open panel appears instead, prints cold-start and warm-open times, and checks that no
file changed. It is not part of `test.sh` because it launches the real app.

## Status

M0 (skeleton), M1 (Markdown rendering) and M2 (default app: R1 to R5) are done; see the
milestones in [docs/intend.md](docs/intend.md) §9. Mermaid diagrams (R13) came early.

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

## Layout

| Path | Content |
|---|---|
| `Sources/PreviewPlusCore/App` | App delegate, menus, default-app action |
| `Sources/PreviewPlusCore/Document` | Read-only `NSDocument`, window controller, file watcher |
| `Sources/PreviewPlusCore/Rendering` | `DocumentRenderer` protocol, registry, one renderer per format |
| `Sources/PreviewPlusCore/Web` | Shared web infrastructure: locked-down web view, `viewer:` scheme handler, link routing, find, zoom |
| `Sources/PreviewPlusApp` | Thin app entry point |
| `Sources/PPSnapshot` | `pp-snapshot` CLI: renders a file to PNG through the real renderer; `--eval` prints a JS expression's value |
| `Sources/PPCheck` | `pp-check` CLI: end-to-end checks against a real web view (focus, find, zoom, reload, anchors, light/dark) |
| `web/` | TypeScript page scripts and CSS, bundled with esbuild into `web/dist` |
| `web/src/markdown` | Markdown renderer: markdown-it setup and plugins (`render.ts`), page script, stylesheet |
| `web/src/shared/theme.css` | The one set of theme variables (R17) |
| `web/test` | Node tests for Markdown to HTML (`npm test`) |
| `corpus/` | Test documents |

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
  blocks draw with Mermaid 12 in strict security mode, in the theme colours, and redraw when
  the appearance changes. The library is a separate chunk that loads only for documents with a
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
