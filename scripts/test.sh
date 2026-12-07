#!/bin/bash
# Runs all tests: Swift unit tests and the web (Node) tests.
set -euo pipefail
cd "$(dirname "$0")/.."
# Command Line Tools need the Swift Testing macro plugin path spelled out.
PLUGINS="$(dirname "$(xcrun --find swift)")/../lib/swift/host/plugins/testing"
swift test -Xswiftc -plugin-path -Xswiftc "$PLUGINS"
(cd web && { [ node_modules/.package-lock.json -nt package-lock.json ] || npm ci; } && npm run --silent build)
# pp-check embeds Info.plist.in through a linker flag, which SwiftPM does not track: relink it.
PPCHECK="$(swift build --show-bin-path)/pp-check"
[ ! -e "$PPCHECK" ] || [ Resources/Info.plist.in -ot "$PPCHECK" ] || rm "$PPCHECK"
swift build --product pp-check
"$(swift build --show-bin-path)/pp-check" --web-root web/dist
(cd web && npm run --silent typecheck \
  && if find test -name '*.test.ts' 2>/dev/null | grep -q .; then npm test --silent; fi)
echo "test.sh: all tests passed"
