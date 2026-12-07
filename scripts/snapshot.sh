#!/bin/bash
# Renders corpus files to PNG in light and dark mode (docs/intend.md §7.2).
#   scripts/snapshot.sh [files...]   (default: every file in corpus/)  -> build/snapshots/
set -euo pipefail
cd "$(dirname "$0")/.."
(cd web && { [ node_modules/.package-lock.json -nt package-lock.json ] || npm ci; } && npm run --silent build)
swift build --product pp-snapshot
BIN="$(swift build --show-bin-path)/pp-snapshot"
OUT=build/snapshots
mkdir -p "$OUT"
if [ $# -eq 0 ]; then set -- corpus/*.md; fi
for f in "$@"; do "$BIN" "$f" --out "$OUT" --web-root web/dist; done
