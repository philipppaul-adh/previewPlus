#!/bin/bash
# Runs all tests: Swift unit tests and the web (Node) tests.
set -euo pipefail
cd "$(dirname "$0")/.."
# Command Line Tools need the Swift Testing macro plugin path spelled out.
PLUGINS="$(dirname "$(xcrun --find swift)")/../lib/swift/host/plugins/testing"
swift test -Xswiftc -plugin-path -Xswiftc "$PLUGINS"
(cd web && npm run --silent typecheck && if ls test/*.test.ts >/dev/null 2>&1; then npm test --silent; fi)
