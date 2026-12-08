# Changelog

Every release of previewPlus, newest first. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) as AGENTS.md defines it for this app.
`scripts/release.sh prepare` turns the Unreleased section into the new version's section.

## [Unreleased]

## [0.1.0] - 2026-12-08

The first release: a fast, read-only Markdown viewer for macOS 14 or later on Apple silicon.

### Added

- Opens `.md`, `.markdown`, `.mdown`, `.mkd` and `.mkdn` files from Finder, the Dock, `open -a`
  and File > Open, each in its own window, with native tabs and Open Recent. It never writes to,
  renames or locks a file.
- Renders CommonMark with GitHub tables, task lists, strikethrough, autolinks and footnotes.
  Headings get anchors, and front matter shows as a properties table.
- Re-renders in place when the file changes on disk, also after it moves or is renamed.
- Code highlighting for common languages, and Mermaid diagrams in a print look. Both load only
  for documents that need them.
- A resizable table of contents, full-width and light/dark controls, find (⌘F) and zoom.
- previewPlus > Make previewPlus the Default for Markdown… asks before it changes anything.
- Reading tools: Copy on code blocks (commands only, for terminal sessions), copy a link to a
  heading, word count, reading time and task progress, and enlarged images and diagrams.
- A Quick Look extension: press Space on a Markdown file in Finder to see it rendered.

### Security

- No scripts from documents and no network access. Images load only from the document's folder
  and its subfolders; `javascript:` links and remote images are blocked.
