# Intent: previewPlus, a read-only document viewer for macOS (Markdown first)

Status: draft for implementation. App name: previewPlus.

## 1. Purpose

A native macOS app that opens Markdown files in a read-only, good-looking view and can be set as
the default app for Markdown. It must open fast and use as little memory as the chosen design
allows. CSV and further formats follow later, so phase 1 must not block them.

The app is built by AI agents only. That constraint shapes the stack and the working rules below.

## 2. Scope

| | Content |
|---|---|
| Phase 1 (this document) | Markdown viewing, file association, default-app handling, live reload |
| Later | CSV/TSV on the owner's own JS data grid; further formats (JSON, YAML, logs, code, PDF, images) |
| Non-goals | Editing of any kind, Windows/Linux, Electron or Tauri, cloud sync, a plugin system, accounts or telemetry |

## 3. Decisions

These are settled. Do not revisit them without asking.

| # | Decision | Reason |
|---|---|---|
| D1 | App shell in Swift + AppKit, `NSDocument`-based | Fast start, built-in document handling, AI handles these stable APIs well |
| D2 | Markdown is rendered in a `WKWebView` (Markdown to HTML + CSS) | Best visual quality for AI-written code; CSV will need a web view anyway |
| D3 | One renderer per format behind a common protocol | New formats must not touch the shell or other renderers |
| D4 | Parser: `markdown-it` with plugins, running in the web view | Large plugin ecosystem, safe defaults |
| D5 | The web view is created only when a format needs it | Keeps the door open for native renderers and a lean shell |
| D6 | Everything runs offline from the app bundle | Speed, privacy, no CDN dependency |
| D7 | The app quits when its last window closes | Zero memory when not in use; cost is a cold start per session |

Accepted tradeoff of D2: roughly 100 MB or more of extra memory and a short start-up delay
compared with a native text view. A native Markdown renderer stays possible later behind D3 if the
targets in section 4.5 are missed.

## 4. Requirements (normative)

MUST, SHOULD and MAY are used as in RFC 2119.

### 4.1 App and file handling

- R1. The app MUST register as a viewer for `net.daringfireball.markdown` with the extensions
  `md` and `markdown`, and SHOULD also cover `mdown` and `mkd`.
- R2. The app MUST open files from Finder, from `open -a`, by drag and drop onto the Dock icon,
  and via File > Open.
- R3. The app MUST offer a "Make default Markdown app" action. It MUST NOT change the default
  silently.
- R4. The app MUST never write to, rename, or lock an opened file.
- R5. Each file opens in its own window; native window tabs and Open Recent MUST work.
- R6. The view MUST re-render when the file changes on disk and SHOULD keep the scroll position.

### 4.2 Markdown rendering

- R7. MUST support CommonMark plus GitHub-flavoured tables, task lists, strikethrough, autolinks
  and footnotes.
- R8. MUST render headings with anchors, and in-document links MUST scroll to their target.
- R9. MUST syntax-highlight fenced code blocks for common languages.
- R10. YAML front matter MUST NOT be rendered as body text (hide it, or show it as a subdued
  metadata block).
- R11. Relative image paths MUST resolve against the document's folder.
- R12. Links to other Markdown files SHOULD open in this app; `http(s)` links MUST open in the
  default browser, never inside the view.
- R13. Mermaid diagrams, math and GitHub-style alerts are SHOULD for a later milestone. Their
  libraries MUST load only when a document contains such a block.

### 4.3 Look and feel

- R14. MUST follow the system light/dark setting and switch live.
- R15. Body text MUST have a comfortable reading width (about 70 characters) that stays centred
  when the window is wide.
- R16. MUST support zoom (Cmd +, Cmd -, Cmd 0), find in page (Cmd F) and text selection with copy.
- R17. All colours, fonts and spacing MUST come from one set of CSS variables, so later renderers
  (the data grid) can share the theme.

### 4.4 Security

The app is the default opener, so every file is untrusted input.

- R18. Script from a document MUST never execute. Raw HTML in Markdown is disabled in phase 1.
- R19. The web view MUST run under a strict content security policy and MUST NOT make network
  requests. Remote images are blocked by default.
- R20. The document-resource handler MUST serve only files inside the document's folder tree and
  only image types.
- R21. Navigation away from the rendered document MUST be cancelled and routed per R12.

### 4.5 Performance targets

Proposed starting values, to be measured on Apple silicon and adjusted with the owner.

| Metric | Target |
|---|---|
| Cold start to first paint, 100 KB Markdown file | under 500 ms |
| Opening a second file while the app runs | under 150 ms |
| Memory with one document open (app plus WebKit helper processes) | under 200 MB |
| Memory of the shell before any web view exists | under 40 MB |
| 5 MB Markdown file | opens without freezing the UI |

- R22. A scripted benchmark MUST report these numbers on every release build.

## 5. Architecture

```
Finder / open
     |
NSDocument (shell, Swift/AppKit)
     |  picks renderer by content type
DocumentRenderer protocol
     |-- MarkdownRenderer  -> WKWebView + bundled web assets   (phase 1)
     |-- CSVRenderer       -> WKWebView + owner's data grid    (later)
     |-- others            -> native views or Quick Look       (later)
```

```swift
protocol DocumentRenderer {
    static var contentTypes: [UTType] { get }
    func makeView(for fileURL: URL) throws -> NSView
    func reload()            // called by the file watcher
}
```

The shell and the web content talk through one custom URL scheme served by a
`WKURLSchemeHandler`:

| URL | Returns |
|---|---|
| `viewer://app/...` | Bundled HTML, CSS and JS |
| `viewer://document` | Raw text of the opened file |
| `viewer://resource/<relative path>` | Images next to the document (R20) |
| `viewer://rows?start=..&end=..` | Reserved for CSV (section 8) |

## 6. Implementation guidance (non-normative)

Use these unless you find a concrete reason not to, and say so if you deviate.

- **Project layout:** nearly all Swift code in a Swift package, with a thin app target. Generate
  the Xcode project (XcodeGen or Tuist); never hand-edit `.pbxproj`.
- **Web assets:** a small TypeScript project bundled into one offline bundle (esbuild or Vite)
  and copied into the app resources.
- **Styles:** start from `github-markdown-css`, then tune typography for R15 and map its colours
  to the variables in R17.
- **Highlighting:** Shiki with its JavaScript regex engine and a small language set, loaded
  lazily; `highlight.js` is the fallback if Shiki costs too much start-up time.
- **Rendering core:**

  ```js
  const md = new MarkdownIt({ html: false, linkify: true, highlight })
    .use(footnotes).use(taskLists).use(headingAnchors).use(frontMatter);

  const source = await (await fetch('viewer://document')).text();
  document.querySelector('.markdown-body').innerHTML = md.render(source);
  ```

- **Live reload:** a `DispatchSource` file watcher in Swift triggers a re-fetch and re-render in
  the page. Handle editors that save by replacing the file.
- **Document type declaration:**

  ```xml
  <key>CFBundleDocumentTypes</key>
  <array><dict>
    <key>CFBundleTypeName</key><string>Markdown</string>
    <key>CFBundleTypeRole</key><string>Viewer</string>
    <key>LSHandlerRank</key><string>Default</string>
    <key>LSItemContentTypes</key>
    <array><string>net.daringfireball.markdown</string></array>
  </dict></array>
  ```

  Add a matching `UTImportedTypeDeclarations` entry conforming to `public.plain-text`.
- **Default-app action (R3):** `NSWorkspace.shared.setDefaultApplication(at:toOpenContentType:)`.

## 7. Working rules for the agent

1. Build and test from the command line only (`swift build`, `swift test`, `xcodebuild`). The work
   must run on a Mac.
2. Verify visuals by looking at them: render the corpus in section 9 to PNG in light and dark mode
   (`WKWebView.takeSnapshot`) and inspect the images before calling a visual task done.
3. Test the Markdown-to-HTML step in Node as well, for fast feedback without the app.
4. Pin every dependency version. Fix the Swift language mode at project start and do not change it.
5. Before adding a dependency, check that it is maintained and permissively licensed (MIT, BSD,
   Apache 2.0), and record it in `THIRD_PARTY.md`.
6. Verify an API in current documentation before using it if you are not certain it exists.
7. Stop and ask when a requirement conflicts with a decision in section 3, or when a target in
   section 4.5 looks unreachable.

## 8. Later: CSV and other formats

Not part of phase 1, but phase 1 must leave room for it.

- CSV/TSV will be shown with the owner's own JS data grid (framework-free core; the Angular
  wrapper is not loaded in this app).
- File data stays on the Swift side (memory-mapped file plus row-offset index). The grid requests
  only the visible rows through `viewer://rows`, so memory stays flat for large files.
- Other formats get their own renderer: native views where that is cheaper, Quick Look as a
  fallback for anything not worth building.

Constraints on phase 1 that follow from this:

- The shell must contain no Markdown-specific logic outside `MarkdownRenderer`.
- The scheme handler and the theme variables (R17) must be shared infrastructure.
- Adding a format must need only a new renderer type and a new `Info.plist` entry.

## 9. Verification

Milestones, each with a demo and updated benchmark numbers:

| # | Milestone | Done when |
|---|---|---|
| M0 | Skeleton | App builds from the CLI and opens a `.md` file showing its raw text |
| M1 | Rendering | R7, R8, R10, R14 to R17 pass on the corpus |
| M2 | Default app | R1 to R5 pass; double-click in Finder opens the app |
| M3 | Living documents | R6, R11, R12 pass |
| M4 | Code and safety | R9, R18 to R21 pass, including the hostile test files |
| M5 | Performance | Benchmark (R22) meets section 4.5, or the gaps are reported |
| M6 | Extras | R13 |

Test corpus (keep in the repo): a long prose document, a GitHub-style README, wide and long
tables, nested lists with task items, code blocks in ten languages, footnotes, front matter,
relative and missing images, a 5 MB file, and hostile files (script tags, `javascript:` links,
remote images, paths pointing outside the folder).

## 10. Open questions

Proceed on the default until the owner answers.

| Question | Default |
|---|---|
| Bundle identifier | Not decided; keep it and the app name (previewPlus) in one config value |
| Minimum macOS version | macOS 14 |
| Distribution | Outside the App Store, not sandboxed, signed and notarised. A sandboxed build would need extra work for R11 |
| Raw HTML in Markdown (common in READMEs) | Off in phase 1; later a sanitised allow-list |
| Remote images | Blocked, with a per-document "load remote images" action later |
| Outline sidebar, print and PDF export | After M6 |
