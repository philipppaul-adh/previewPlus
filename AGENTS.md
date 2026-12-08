# AGENTS.md

previewPlus is a fast, read-only Markdown viewer for macOS 14+ on Apple silicon: Swift 6 and
AppKit around a locked-down WKWebView, with markdown-it, highlight.js and Mermaid bundled by
esbuild. It is a private project.

Read first:

- `README.md`: build commands, code layout, design notes, deviations from the spec.
- `docs/intend.md`: the spec. Requirements R1 to R22, milestones M0 to M6, and working rules (§7).
- `THIRD_PARTY.md`: every dependency, its version and licence.
- `CHANGELOG.md`: released versions and the changes not yet released.

## Commands

```sh
scripts/test.sh                  # everything: lockfile check, Swift tests, pp-check, web tests, type check
scripts/build-app.sh             # build/app.noindex/previewPlus.app, ad-hoc signed
scripts/snapshot.sh [files…]     # corpus/ to build/snapshots/*.{light,dark}.png; look at them
scripts/release.sh prepare|publish VERSION   # see Releasing
cd web && npm test               # web tests only, fast
```

`swift test` needs the Swift Testing plugin path when only the Command Line Tools are installed;
`test.sh` passes it. Run `test.sh` before every commit.

## Rules

- Build and test from the command line. There is no Xcode project.
- Check visual changes by rendering snapshots and looking at the images, in light and dark.
- Never change the default app for Markdown. Only the owner does that, through the app's menu
  (R3).
- Install only with `scripts/install.sh`. It is the only thing that registers the app with
  Launch Services, and it refuses while the app runs. Never quit, kill or relaunch the owner's
  running previewPlus.
- Treat every document as hostile (R18 to R21). Check every new message from the page to the app
  for type and size, and send file access through `ResourcePolicy`.
- Dependencies: pin exact versions; only MIT, BSD, ISC or Apache 2.0, maintained; record each in
  `THIRD_PARTY.md`. The web build fails if a bundled package ships no licence file.
- Keep the Swift language mode at 6.

## Privacy

This is a private project with no relation to any employer. Code, docs, test files, commit
messages and the lockfile must not name a company, its internal hosts, package registries,
tickets, systems or colleagues.

- `web/package-lock.json` must resolve every package from `https://registry.npmjs.org/`;
  `test.sh` fails otherwise. If a local npm setup writes another registry into the lockfile,
  change those URLs back before committing.
- Files that `.git/info/exclude` ignores are private. Never add them, not even with `git add -f`.
- Corpus and test documents are made up. Never paste in real documents.

## Commits

- One topic per commit. Write an imperative subject of at most 72 characters, and a body that
  says what changed and why.
- Add a line under `## [Unreleased]` in `CHANGELOG.md` for every change users can notice, in
  the same commit. Use the Keep a Changelog headings: Added, Changed, Deprecated, Removed,
  Fixed, Security.
- Push, tag, release or publish only when the owner asks. `release.sh prepare` tags locally,
  so it too waits for the owner's request.

## Versioning

previewPlus follows [Semantic Versioning 2.0.0](https://semver.org). The version lives in
`config/app.env`:

- `APP_VERSION` is the semantic version, such as `0.2.0` or `1.0.0-rc.1`. macOS shows only the
  numbers, so `1.0.0-rc.1` appears as 1.0.0.
- `BUILD_NUMBER` is the bundle version. It grows by one with each release and is never lowered or
  reused. `release.sh` sets both; do not edit them by hand.

An app has no API, so the "public interface" is what users rely on: the file types it opens,
how it renders valid Markdown, its documented features, its saved settings, the minimum macOS
version, its safety guarantees, the Quick Look extension and the bundle id.

| Change | Examples |
|---|---|
| **MAJOR**: breaks something users rely on | drop a file type or feature; raise the minimum macOS; change the bundle id (users lose the default-app setting and preferences); rename or reset saved settings; render valid Markdown differently in a way users must work around |
| **MINOR**: adds something, breaks nothing | a new format (CSV), math or GitHub alerts, a new reading tool, a new setting |
| **PATCH**: fixes without new features | bug and security fixes, speed, dependency updates with no visible change, docs |

- Supporting more (a lower minimum macOS, Intel Macs, another file extension) is MINOR.
  Claiming fewer file types is MAJOR, like dropping a feature.
- A security fix that stops unsafe behaviour some documents relied on stays PATCH. Say what
  stopped working under Security in the changelog.

- Judge a dependency update by what users see, not by the dependency's version number.
- Before 1.0.0, MINOR may also carry breaking changes (raising the minimum macOS gives 0.N+1.0).
  PATCH stays fixes only. 1.0.0 comes when the owner says so, at the earliest when milestones
  M0 to M6 are done.
- Pre-releases use `X.Y.Z-beta.N` or `X.Y.Z-rc.N` (any valid semver pre-release is accepted) and
  become GitHub pre-releases. The final `X.Y.Z` may follow with an empty `[Unreleased]`; its
  release notes then list the changes of its pre-releases.

## Releasing

1. Make sure `## [Unreleased]` in `CHANGELOG.md` describes the release, and pick the version by
   the table above.
2. `scripts/release.sh prepare X.Y.Z`. It needs a clean `main` that contains `origin/main`. It checks
   that the version is above the last tag, sets `APP_VERSION` and `BUILD_NUMBER`, dates the
   changelog section, and runs `test.sh` and `build-app.sh`. Then it commits "Release X.Y.Z",
   tags `vX.Y.Z`, and writes the zip, its SHA-256 and the release notes to `build/release/`.
   If it stops before the commit (a failure, Ctrl-C), it restores `config/app.env` and
   `CHANGELOG.md`; after the commit, it prints how to undo.
3. The owner checks the build: closes previewPlus, runs `scripts/install.sh`, tries it, and runs
   `scripts/check-open.sh` for the timing numbers R22 asks for at each release.
4. `scripts/release.sh publish X.Y.Z`, only when the owner asks. It pushes `main` and the tag
   together, then creates the GitHub release with the zip, the checksum and the notes. It
   checks first that `gh` is logged in and that the release does not exist. If it stops after
   the push, run it again.

To undo before publishing: `git tag -d vX.Y.Z && git reset --hard HEAD~1`. Never move or delete
a published tag; fix a bad release with a new PATCH release.

The app is ad-hoc signed, not notarized, so macOS blocks its first launch after a download. The
release notes explain System Settings › Privacy & Security › Open Anyway.
