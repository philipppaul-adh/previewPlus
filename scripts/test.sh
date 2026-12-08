#!/bin/bash
# Runs all tests: Swift unit tests and the web (Node) tests.
set -euo pipefail
cd "$(dirname "$0")/.."
# The lockfile records the registry each package came from. It must name only the public npm
# registry: a private mirror's host does not belong in a public repo, and others cannot reach it.
FOREIGN="$(grep -o '"resolved": *"[^"]*"' web/package-lock.json | grep -v '"https://registry\.npmjs\.org/' || true)"
if [ -n "$FOREIGN" ]; then
  echo "test.sh: web/package-lock.json resolves packages from a registry other than registry.npmjs.org:" >&2
  echo "$FOREIGN" | head -3 >&2
  echo "Point the \"resolved\" URLs at https://registry.npmjs.org/ (same paths; the integrity hashes stay valid)." >&2
  exit 1
fi
source config/app.env
node web/scripts/semver.ts valid "$APP_VERSION" \
  || { echo "test.sh: APP_VERSION=$APP_VERSION in config/app.env is not a semantic version" >&2; exit 1; }
# Command Line Tools need the Swift Testing macro plugin path spelled out.
PLUGINS="$(dirname "$(xcrun --find swift)")/../lib/swift/host/plugins/testing"
# Web assets first: the Quick Look tests render with web/dist/quicklook.
(cd web && { [ node_modules/.package-lock.json -nt package-lock.json ] || npm ci; } && npm run --silent build)
swift test -Xswiftc -plugin-path -Xswiftc "$PLUGINS"
# pp-check embeds Info.plist.in through a linker flag, which SwiftPM does not track: relink it.
PPCHECK="$(swift build --show-bin-path)/pp-check"
[ ! -e "$PPCHECK" ] || [ Resources/Info.plist.in -ot "$PPCHECK" ] || rm "$PPCHECK"
swift build --product pp-check
"$(swift build --show-bin-path)/pp-check" --web-root web/dist
(cd web && npm run --silent typecheck \
  && if find test -name '*.test.ts' 2>/dev/null | grep -q .; then npm test --silent; fi)
echo "test.sh: all tests passed"
