#!/bin/bash
# Makes a release in two steps; AGENTS.md says when to raise which number.
#
#   scripts/release.sh prepare VERSION   local only: checks, version bump, changelog, tests, app
#                                        build, release commit, tag vVERSION, zip and notes in
#                                        build/release/. Undo before publishing:
#                                        git tag -d vVERSION && git reset --hard HEAD~1
#   scripts/release.sh publish VERSION   pushes main and the tag, then creates the GitHub release
#                                        with the zip, its checksum and the notes
#
# VERSION is a semantic version without a leading v, such as 0.2.0 or 1.0.0-rc.1. A version
# with a pre-release part becomes a GitHub pre-release.
set -euo pipefail
cd "$(dirname "$0")/.."

die() { echo "release.sh: $*" >&2; exit 1; }
semver() { node web/scripts/semver.ts "$@"; }

[ $# -eq 2 ] || die "usage: scripts/release.sh prepare|publish VERSION"
COMMAND=$1
VERSION=$2
TAG="v$VERSION"
semver valid "$VERSION" || die "$VERSION is not a semantic version (MAJOR.MINOR.PATCH[-PRERELEASE], no leading v)"
source config/app.env
OUT=build/release
ZIP="$OUT/$APP_NAME-$VERSION.zip"
NOTES="$OUT/notes-$VERSION.md"

# The newest release tag by semver precedence, or nothing before the first release.
latest_tag() {
  local latest="" tag
  while IFS= read -r tag; do
    semver valid "${tag#v}" || continue
    if [ -z "$latest" ] || [ "$(semver compare "${tag#v}" "${latest#v}")" = 1 ]; then latest=$tag; fi
  done < <(git tag --list 'v*')
  echo "$latest"
}

# The changelog section of one version, without its heading.
changelog_section() {
  awk -v v="$1" '
    $0 ~ "^## \\[" { if (found) exit; found = (index($0, "## [" v "]") == 1); next }
    found' CHANGELOG.md
}

prepare() {
  [ "$(git branch --show-current)" = main ] || die "releases come from main"
  [ -z "$(git status --porcelain)" ] || die "the working tree has changes; commit or stash them first"
  git fetch --quiet origin main
  # main may be ahead (publish pushes it with the tag) but not behind or diverged.
  git merge-base --is-ancestor origin/main HEAD || die "main is behind or has diverged from origin/main; pull first"
  git rev-parse --quiet --verify "refs/tags/$TAG" >/dev/null && die "tag $TAG exists already"
  git ls-remote --exit-code --tags origin "refs/tags/$TAG" >/dev/null && die "tag $TAG exists on origin"

  local previous build
  previous=$(latest_tag)
  if [ -n "$previous" ]; then
    [ "$(semver compare "$VERSION" "${previous#v}")" = 1 ] || die "$VERSION is not above the last release, $previous"
    # One more than the last release's build number: the version alone cannot order pre-releases
    # for macOS, which sees only the numeric part of the version.
    build=$(( $(git show "$previous:config/app.env" | sed -n 's/^BUILD_NUMBER=//p') + 1 ))
  else
    build=$BUILD_NUMBER # the first release keeps the number it was developed with
  fi
  [ "$build" -ge "$BUILD_NUMBER" ] || die "build $build would be below BUILD_NUMBER=$BUILD_NUMBER in config/app.env"

  [ -n "$(changelog_section Unreleased | grep -v '^[[:space:]]*$')" ] \
    || die "CHANGELOG.md has nothing under [Unreleased]; describe the release there first"

  echo "==> $APP_NAME $VERSION (build $build), previous release: ${previous:-none}"
  # Until the release commit exists, a failure puts the version and changelog back.
  trap 'git checkout -- config/app.env CHANGELOG.md; echo "release.sh: failed; config/app.env and CHANGELOG.md restored" >&2' ERR
  sed -i '' -e "s/^APP_VERSION=.*/APP_VERSION=$VERSION/" -e "s/^BUILD_NUMBER=.*/BUILD_NUMBER=$build/" config/app.env
  local today
  today=$(date +%Y-%m-%d)
  awk -v v="$VERSION" -v d="$today" '
    !done && /^## \[Unreleased\]/ { print; print ""; print "## [" v "] - " d; done = 1; next }
    { print }' CHANGELOG.md > CHANGELOG.md.new && mv CHANGELOG.md.new CHANGELOG.md

  echo "==> test"
  scripts/test.sh
  echo "==> build"
  scripts/build-app.sh
  [ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "build/app.noindex/$APP_NAME.app/Contents/Info.plist")" = "$build" ] \
    || die "the built app does not carry build $build"

  echo "==> commit and tag"
  git add config/app.env CHANGELOG.md
  git commit --quiet -m "Release $VERSION"
  trap - ERR
  git tag --annotate "$TAG" -m "$APP_NAME $VERSION"

  echo "==> package"
  rm -rf "$OUT"
  mkdir -p "$OUT"
  # ditto keeps the bundle's symlinks, permissions and signature intact, as Finder's Compress does.
  ditto -c -k --sequesterRsrc --keepParent "build/app.noindex/$APP_NAME.app" "$ZIP"
  (cd "$OUT" && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")
  write_notes "$build"
  echo "prepared $TAG: $ZIP"
  echo "check it, then: scripts/release.sh publish $VERSION"
}

write_notes() {
  {
    changelog_section "$VERSION" | sed '/./,$!d'
    cat <<EOF

## Install

1. Download \`$APP_NAME-$VERSION.zip\` and open it. Move \`$APP_NAME.app\` to Applications (or
   \`~/Applications\`) before you open it: macOS runs apps from Downloads in a temporary place, and
   Quick Look then finds no extension.
2. The app is not notarized by Apple, so macOS stops the first launch. Open it once, then choose
   System Settings › Privacy & Security › Open Anyway. Or, in Terminal:
   \`xattr -dr com.apple.quarantine /Applications/$APP_NAME.app\`
3. To make it the default for Markdown: $APP_NAME › Make $APP_NAME the Default for Markdown…

Needs macOS $MIN_MACOS or later on Apple silicon. Version $VERSION, build $1.
SHA-256 of the zip: \`$(cut -d' ' -f1 "$ZIP.sha256")\`
EOF
  } > "$NOTES"
}

publish() {
  [ -f "$ZIP" ] && [ -f "$ZIP.sha256" ] && [ -f "$NOTES" ] || die "no prepared release for $VERSION; run prepare first"
  git rev-parse --quiet --verify "refs/tags/$TAG" >/dev/null || die "tag $TAG is missing"
  [ "$(git rev-parse "$TAG^{commit}")" = "$(git rev-parse HEAD)" ] || die "$TAG is not the current commit"
  [ "$(git branch --show-current)" = main ] || die "releases come from main"
  [ -z "$(git status --porcelain)" ] || die "the working tree has changes"
  (cd "$OUT" && shasum -a 256 -c "$(basename "$ZIP").sha256" >/dev/null) || die "the zip does not match its checksum"

  echo "==> push main and $TAG"
  git push --atomic origin main "refs/tags/$TAG"
  echo "==> GitHub release"
  local flags=()
  [ "$(semver core "$VERSION")" = "$VERSION" ] || flags+=(--prerelease)
  gh release create "$TAG" "$ZIP" "$ZIP.sha256" --verify-tag --title "$APP_NAME $VERSION" \
    --notes-file "$NOTES" "${flags[@]+"${flags[@]}"}"
}

case "$COMMAND" in
  prepare) prepare ;;
  publish) publish ;;
  *) die "usage: scripts/release.sh prepare|publish VERSION" ;;
esac
