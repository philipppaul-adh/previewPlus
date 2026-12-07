# Feature ideas

Ideas for previewPlus beyond the spec's milestones, gathered on 2026-12-07. Four agents looked at
the spec and the code from one angle each (peer apps, macOS integration, document content,
navigation); a fifth merged duplicates, dropped what already exists or breaks the spec, and ranked
the rest by value to someone who opens Markdown files daily (many written by AI agents), divided
by effort and risk.

Effort: S small, M medium, L large. Status: **chosen** means the owner picked it on 2026-12-07.

## Ranked

| # | Feature | Effort | Group | Spec | Status |
|---|---|---|---|---|---|
| 1 | [GitHub alerts and Obsidian callouts](#1-github-alerts-and-obsidian-callouts) | S | Content formats | Planned: R13 (GitHub-style alerts), M6 |  |
| 2 | [Copy button on code blocks](#2-copy-button-on-code-blocks) | S | Output | New | **chosen** |
| 3 | [Links to other files land on their heading](#3-links-to-other-files-land-on-their-heading) | S | Navigation | Planned in part: R12 and M3 (link routing). Fragment handling is the missing piece. |  |
| 4 | [Open in Editor and Show in Finder](#4-open-in-editor-and-show-in-finder) | S | Mac integration | New (keeps the editing non-goal: the app itself never writes, R4) |  |
| 5 | [Show what changed on live reload](#5-show-what-changed-on-live-reload) | M | Reading | New; builds on R6 / M3 |  |
| 6 | [Copy link to heading](#6-copy-link-to-heading) | S | Output | New | **chosen** |
| 7 | [Back after in-page jumps](#7-back-after-in-page-jumps) | S | Navigation | New |  |
| 8 | [Print and Export as PDF](#8-print-and-export-as-pdf) | M | Output | Planned: section 10 ('print and PDF export', after M6) |  |
| 9 | [Document stats with task progress](#9-document-stats-with-task-progress) | S | Reading | New | **chosen** |
| 10 | [Reopen at last reading position](#10-reopen-at-last-reading-position) | S | Reading | New (made necessary by D7) |  |
| 11 | [Enlarge images and diagrams](#11-enlarge-images-and-diagrams) | S | Reading | New | **chosen** |
| 12 | [Jump-to-heading palette](#12-jump-to-heading-palette) | S | Navigation | New |  |
| 13 | [Raw source view](#13-raw-source-view) | M | Reading | New |  |
| 14 | [Math with KaTeX, loaded on demand](#14-math-with-katex-loaded-on-demand) | M | Content formats | Planned: R13 (math), M6 |  |
| 15 | [Footnote and anchor hover previews](#15-footnote-and-anchor-hover-previews) | S | Reading | New |  |
| 16 | [Emoji shortcodes](#16-emoji-shortcodes) | S | Content formats | New |  |
| 17 | [Fold sections, and `<details>` blocks](#17-fold-sections-and-details-blocks) | M | Reading | Heading folding new. `<details>` depends on section 10's 'later a sanitised allow-list' for raw HTML. |  |
| 18 | [Quick Look preview extension](#18-quick-look-preview-extension) | L | Mac integration | New (§8 mentions Quick Look only as a fallback for other formats) | **chosen** |
| 19 | [Accessibility: diagram labels, contrast, focus](#19-accessibility-diagram-labels-contrast-focus) | S | Reading | New |  |
| 20 | [Preview Markdown from the clipboard and Services](#20-preview-markdown-from-the-clipboard-and-services) | M | Mac integration | New |  |

## Details

### 1. GitHub alerts and Obsidian callouts

**What.** > [!NOTE], [!TIP], [!IMPORTANT], [!WARNING], [!CAUTION] render as coloured boxes with icon and title, as on GitHub. Obsidian callouts (> [!info] Custom title, any type, foldable with - / +) work too. Today they show as a plain quote that starts with the literal text [!NOTE].

**Why.** AI agents put these in nearly every plan, spec and CLAUDE.md, so the reader sees raw markup many times a day. render.ts has no such rule.

**Risk.** Low. A markdown-it core rule plus CSS with no library, so R13's lazy-load rule does not apply. Colours go in new --pp-alert-* variables (R17). Each needs a light and dark contrast check.

### 2. Copy button on code blocks

**What.** Hovering a fenced block shows Copy at its top right. It copies the raw code (not highlight markup) and shows 'Copied' briefly. console/shell-session blocks can copy commands without the $ prompts. Mermaid blocks get 'Copy source'.

**Why.** READMEs, runbooks and agent instructions tell readers to run commands. Today they must drag-select inside a block that may scroll sideways. No copy handling exists in web/src or the shell.

**Risk.** Low. navigator.clipboard may be missing under the viewer: scheme. Post {type:'copy', text} to the shell, which writes NSPasteboard. That needs a new case in ViewerWebView.handleMessage, with a size cap. The page only sends text out, so R18-R21 hold.

### 3. Links to other files land on their heading

**What.** Clicking setup.md#install opens setup.md scrolled to the Install heading. If setup.md is already open, its window comes forward and scrolls there.

**Why.** Doc folders and agent-written specs link to sections of other files. LinkRouter.destination(forHref:) drops the fragment (it says so in a comment), so the reader lands at the top and has to hunt.

**Risk.** Low. The fragment only picks a heading id in a page the app renders itself. Destination.document needs a fragment field. The new view scrolls after its first 'rendered' message. Routing still goes through LinkRouter (R21).

### 4. Open in Editor and Show in Finder

**What.** File > Open in Editor (Cmd-E) hands the file to a chosen editor (default: the system's text editor). File > Open With lists editors from NSWorkspace.urlsForApplications(toOpen:). File > Show in Finder reveals the file. Live reload then shows saved edits.

**Why.** The read-then-fix-a-typo loop happens daily, and editing is a non-goal. The File menu has only Open and Close today. The title-bar proxy icon already gives a hidden way to reveal the file.

**Risk.** Low. It launches another app through NSWorkspace; nothing touches the web view. The editor choice lives in UserDefaults.

### 5. Show what changed on live reload

**What.** After a reload, new or changed blocks get an accent bar in the left margin, removed blocks a small marker, and matching TOC entries a dot. Next Change (Opt-Cmd-Down) jumps between changes. An opt-in View > Follow Changes scrolls to the first one. Marks clear on the next reload or on Esc.

**Why.** People watch a plan or spec while an agent rewrites it. host.ts swaps the page in silence and keeps the scroll spot, so readers cannot see which paragraphs changed among 400 lines.

**Risk.** Performance on the 5 MB file: diff block hashes (from token.map ranges) with an LCS over blocks, and skip it above a size cap. Auto-scroll must stay off by default so it does not undo R6's 'keep the scroll position'. Page-only, so no security impact.

### 6. Copy link to heading

**What.** Clicking the hover # next to a heading (heading-anchors.ts draws it) copies a link to that heading, with a 'Copied' tooltip. Option-click or right-click offers 'Copy Link' (file.md#slug) and 'Copy Markdown Link' ([Heading](file.md#slug)). Right-clicking a TOC entry offers the same.

**Why.** People paste section links into prompts, tickets and other notes. The code comment says the anchor is 'for copying the heading's address', but a click only scrolls. Slugs already match GitHub's.

**Risk.** Low. It shares the copy message with the code-block button. Choose one link form as the default, since paths relative to what are not obvious.

### 7. Back after in-page jumps

**What.** A TOC click, #anchor link or footnote jump saves the current scroll spot. Cmd-[ (or a back swipe) returns to it and Cmd-] goes forward again. The stack is per window and lives in the page.

**Why.** After a jump to footnote 12 or a far section, the reader loses their place. The footnote back-arrow only returns to the first citation. scrollToFragment in main.ts keeps no history.

**Risk.** Low. No web view navigation takes place (allowsBackForwardNavigationGestures stays false; swipes are caught as events), so R21 holds. Swipe handling must not fight sideways scrolling in wide tables.

### 8. Print and Export as PDF

**What.** File > Print (Cmd-P) and File > Export as PDF… use a print stylesheet: TOC and view controls hidden, light palette, no page breaks inside code blocks, tables or diagrams, and headings kept with the text after them. Export writes a new file through a Save panel.

**Why.** People hand specs to colleagues without a Markdown tool, attach them to tickets, or read on paper. No print item exists today.

**Risk.** WKWebView.printOperation can print blank pages unless the view has a frame and the print info is set up. Wait until data-pp-pending clears (highlighting and Mermaid done). Mermaid must redraw in light colours for print. Export writes only a new file, so R4 holds.

### 9. Document stats with task progress

**What.** A quiet line at the foot of the TOC shows, for example, '3,240 words · 14 min · 12 of 31 tasks done', leaving out code and front matter. TOC entries for sections with task lists show their own '3/7'. A selection shows its word count.

**Why.** Agent plans are checklists, so the reader sees how far the work has got without scrolling. Reading time helps decide whether to read a long generated doc now.

**Risk.** Low. Count from the parsed token stream after first paint, never before, so the 500 ms target holds. Cap it for 5 MB files.

### 10. Reopen at last reading position

**What.** Reopening a file restores the heading and offset where the reader left it, even after a quit. Entries are kept per path (capped at about 500, oldest dropped) and ignored if the heading is gone. View > Clear Reading History empties them.

**Why.** D7 quits the app on last close and DocumentWindowController sets isRestorable = false, so every reopen starts at the top. Long specs and notes get read over several sittings.

**Risk.** Low. It stores only paths and heading slugs or offsets in UserDefaults, with no contents and nothing sent anywhere. The page needs a new message to report its scroll spot. Restoring whole window sets is a separate, riskier step (see dropped).

### 11. Enlarge images and diagrams

**What.** Clicking an image or Mermaid diagram opens it alone over the window, fitted to size. Pinch or Cmd-scroll zooms, drag pans, double-click fits, Esc closes. The overlay offers Copy Image (PNG) and Copy SVG.

**Why.** Agents draw large flowcharts and architecture graphs. The README says wide diagrams shrink to 75% and then scroll sideways, and screenshots shrink to the column.

**Risk.** Low. It reuses the SVG and the already loaded viewer://resource image, with no new loads. Copy as PNG uses a canvas in the page and hands the result to the shell. allowsMagnification is off, so pinch must be handled inside the overlay.

### 12. Jump-to-heading palette

**What.** Cmd-Shift-O (or Cmd-J) shows a small field over the page that fuzzy-filters the headings. Arrow keys move through matches and Return scrolls to the chosen one. It works when the TOC is hidden or the window is under 720 px.

**Why.** Specs and runbooks with 50+ headings: faster than scrolling the TOC, and it fills the gap where the TOC hides in narrow windows.

**Risk.** Low. It reuses the heading list toc.ts builds. The key must not clash with find (Cmd-F).

### 13. Raw source view

**What.** View > Show Source (Cmd-U) swaps the page for the file's text: monospaced, line numbers, Markdown colours (highlight.js markdown is already bundled), front matter included, read-only. Toggling keeps about the same place by mapping the top block to its source line via token.map.

**Why.** Shows why something renders oddly and the exact table or front-matter syntax. Lets the reader copy one section's Markdown into a prompt without opening an editor.

**Risk.** Colouring 5 MB: reuse the 1,000,000-character cap in highlight.ts. Find must search whichever view shows. It stays a view, never an editor, so no non-goal is crossed.

### 14. Math with KaTeX, loaded on demand

**What.** $...$, $$...$$ and ```math blocks render as formulas. A broken formula shows its source in red with KaTeX's message. KaTeX and its fonts load only when the document contains math.

**Why.** Research, ML and Obsidian notes use LaTeX. The spec asks for it, though few everyday agent-written docs contain math.

**Risk.** About 280 KB JS plus about 1 MB fonts, all bundled (D6) and lazy (R13). Run with trust:false and maxExpand/maxSize limits. Follow GitHub's $ rules so '$5 and $10' stays prose. Record it in THIRD_PARTY.md.

### 15. Footnote and anchor hover previews

**What.** Hovering a footnote marker shows its text in a popover. Hovering a #anchor link shows the target heading and its first paragraph. A click still jumps.

**Why.** Specs and notes with many footnotes or 'see section 4.2' links: the reader checks the target without losing their line.

**Risk.** Low. Clone nodes from the rendered DOM; never reparse them as HTML. It covers the current document only.

### 16. Emoji shortcodes

**What.** :rocket:, :white_check_mark: and :warning: render as emoji using GitHub's list. Unknown codes stay as text.

**Why.** GitHub READMEs, changelogs and agent status reports use shortcodes. heading-anchors.ts already reads 'emoji' tokens, so slugs stay right.

**Risk.** markdown-it-emoji (MIT) adds about 40 KB. Load it only when the source matches :[a-z0-9_+-]+:, and make sure times like 10:30:45 do not match. Pin it and record it in THIRD_PARTY.md.

### 17. Fold sections, and `<details>` blocks

**What.** A chevron appears when hovering an h1-h4 in the body. A click folds the section up to the next heading of the same level. View > Fold All / Unfold All works by level. Separately, `<details>`<summary> renders as a disclosure block once the HTML allow-list exists.

**Why.** Long agent plans are easier to scan folded. Many READMEs hide install steps or logs in `<details>`, which shows as raw tags today because html is false.

**Risk.** Find must unfold a section that holds a match, or matches will look missing. The `<details>` part must stay inside the allow-list with no attributes beyond 'open', and must pass the hostile corpus (R18).

### 18. Quick Look preview extension

**What.** Space on a .md file in Finder, Mail or Open panels shows it rendered with previewPlus's styles, highlighting and properties table, from the same web bundle.

**Why.** Most glances at a file never need a window. It also helps users who have not made previewPlus their default.

**Risk.** High. The .appex must be sandboxed and signed, which is hard to build without Xcode (README: SwiftPM only). Its sandbox grants only the file, so relative images (R11) fail without extra grants. It needs its own web view setup with the same CSP and rule list (R19). Quick Look memory limits are tight, so leave Mermaid off.

### 19. Accessibility: diagram labels, contrast, focus

**What.** Mermaid SVGs get an accessible name (diagram type plus title), so VoiceOver does not read SVG fragments. The page adds main and complementary landmarks. CSS honours Increase Contrast (prefers-contrast: more) with stronger borders and text, and shows focus rings in the TOC and view controls.

**Why.** diagrams.ts sets no aria labels, and neither CSS file has prefers-contrast rules. Small effort for VoiceOver users and low-vision readers.

**Risk.** Low. Contrast variants must keep the 4.5:1 code colour check passing.

### 20. Preview Markdown from the clipboard and Services

**What.** File > Open Clipboard (Shift-Cmd-V) and a Service 'Open Selection in previewPlus' render Markdown text from any app in a read-only window titled 'Clipboard' or 'Selection'. These windows have no live reload, no relative images, and no Open Recent entry.

**Why.** People copy Markdown from LLM chat replies, Slack or a terminal and want it formatted without saving a file first.

**Risk.** The shell assumes every document has a fileURL (scheme handler, FileWatcher, LinkRouter, D7 idle logic), so it needs a file-less content source. Relative links and images must resolve to nothing. The text stays untrusted input under the same html:false and CSP rules.

## Dropped

| Idea | Reason |
|---|---|
| Native tabs, full screen, title-bar proxy (and Cmd-click link as tab) | Already exists: Merge All Windows, Enter Full Screen in MainMenu.swift, NSDocument proxy icon. The Cmd-click-as-tab extra is too minor to rank. |
| Back/forward between Markdown files in one window | Conflicts with R5 (each file in its own window) and NSDocument's one-document-per-window model. L effort, and it needs the scheme handler's R20 root to switch per document. Needs the owner's approval first. |
| Shortcuts actions and AppleScript | L effort. App Intents metadata needs Xcode, which the project does not use. Headless export adds memory and fights D7. Few users, and it depends on Print/Export. |
| State restoration of windows and tabs | Restoring many web views at launch threatens the 500 ms cold start and 200 MB targets. The per-file reading position (rank 10) gives most of the value without that risk. |
| Wiki links and ![[embeds]] for Obsidian vaults | Below the cut. It needs a Swift-side vault index, and embeds from a vault root above the document folder would widen R20, a security rule change that needs sign-off. Vault users mostly read inside Obsidian. |
| ==highlight==, definition lists, abbreviations, sub/superscript | Below the cut. Rare in daily and agent-written docs. Single ~ subscript clashes with GFM strikethrough. |
| Keyboard reading keys (j/k, [/], g/G) | Below the cut. Space, arrows and Page keys already scroll through WebKit. Single-letter keys need a setting. The heading palette and back stack cover section moves. |
| Curated context menu | Below the cut. It depends on WebKit menu item identifiers that change between macOS releases. Its useful parts (copy code, copy heading link) come with ranks 2 and 6. 'Open Link in New Window' is already routed through createWebViewWith to LinkRouter. |
| Folder sidebar | Below the cut. M effort with tree-size risks (caps, background listing). Finder and the title-bar proxy cover most uses. |
| Open Quickly over recent and nearby files | Below the cut. Overlaps File > Open Recent. Same tree-scan risks as the folder sidebar. |
| Previous/next file in folder | Below the cut. Without one-window history (dropped for R5) each step opens a new window. Narrow use (numbered chapter files). |
| Search across the folder | L effort with CPU and memory risk on big trees. It turns a viewer into a notes app, and grep, Spotlight or the editor cover it. |
| Settings window with reading options | Below the cut. Zoom, full width, appearance and TOC already live in the View menu and persist. Font choice alone does not justify a new window. |
| Built-in reading styles | Below the cut. M effort plus light/dark contrast checks per style. Few readers switch styles, and the owner chose one look. |
| Copy as clean rich text and Copy Markdown Source | Below the cut. M effort, and data-source-line on every block grows HTML for 5 MB files (M5). The raw source view (rank 13) covers copying Markdown. |
| Share menu | Below the cut. The title-bar proxy and Finder already share the file. Low daily use. |
