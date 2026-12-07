# previewPlus

A fast, read-only Markdown viewer for macOS. Spec: [docs/intend.md](docs/intend.md).

## Requirements

- macOS 14 or later, Apple silicon
- Command Line Tools (Xcode is not needed) and Node.js

## Build, test, run

```sh
scripts/build-app.sh            # -> build/previewPlus.app (ad-hoc signed)
scripts/test.sh                 # Swift unit tests, pp-check end-to-end checks, web type check
scripts/snapshot.sh [files…]    # renders corpus/ to build/snapshots/*.{light,dark}.png
open -a build/previewPlus.app corpus/m0-smoke.md
```

App name, bundle id and version live in `config/app.env`.

## Layout

| Path | Content |
|---|---|
| `Sources/PreviewPlusCore/App` | App delegate, menus, default-app action |
| `Sources/PreviewPlusCore/Document` | Read-only `NSDocument`, window controller, file watcher |
| `Sources/PreviewPlusCore/Rendering` | `DocumentRenderer` protocol, registry, one renderer per format |
| `Sources/PreviewPlusCore/Web` | Shared web infrastructure: locked-down web view, `viewer:` scheme handler, link routing, find, zoom |
| `Sources/PreviewPlusApp` | Thin app entry point |
| `Sources/PPSnapshot` | `pp-snapshot` CLI: renders a file to PNG through the real renderer |
| `Sources/PPCheck` | `pp-check` CLI: end-to-end checks against a real web view (focus, find, zoom, reload) |
| `web/` | TypeScript page scripts and CSS, bundled with esbuild into `web/dist` |
| `web/src/shared/theme.css` | The one set of theme variables (R17) |
| `corpus/` | Test documents |

## Deviations from the spec's guidance (§6)

- **No Xcode project.** SwiftPM builds the code and `scripts/build-app.sh` assembles the bundle,
  because Xcode is not installed. XcodeGen and `.pbxproj` are therefore not used.
- **Swift Testing instead of XCTest**, since XCTest ships only with Xcode. Checks that need a
  live web view run in `pp-check`, because `swift test` cannot host WebKit's run loop.
- **`DocumentRenderer.reload(fileURL:)`** instead of `reload()`: the watcher passes the file's
  current location, so a moved or renamed document keeps reloading. The protocol also has
  `fileExtensions` for extensions the system maps to no type (`mkd`).
