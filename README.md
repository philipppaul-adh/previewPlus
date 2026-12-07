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
open -a previewPlus corpus/readme.md   # after install.sh
```

App name, bundle id and version live in `config/app.env`.

`install.sh` does not change which app opens Markdown files; use the app's menu (previewPlus >
Make previewPlus the Default for Markdown…). The build sits in a `.noindex` folder so Spotlight
does not register it as a second copy next to the installed one.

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
- **Own stylesheet instead of github-markdown-css.** That stylesheet carries its own colour
  palette and would bypass R17's single variable set. `markdown.css` keeps its layout and
  spacing and takes every colour, font and size from `theme.css`.
- **Wide tables and code blocks** may grow into the free space right of the reading column
  before they scroll, so prose keeps about 70 characters per line (R15) without squeezing tables.
- **Task list checkboxes** are drawn spans, not disabled `<input>`s: WebKit greys out disabled
  checkboxes until a ticked box is hard to see.
