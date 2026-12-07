#!/bin/bash
# Installs the built app to ~/Applications (no admin rights needed) and registers it with
# Launch Services. Does not change which app opens Markdown files by default.
#   scripts/install.sh [--build]     --build runs scripts/build-app.sh first
set -euo pipefail
cd "$(dirname "$0")/.."
source config/app.env
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
SRC="$PWD/build/app.noindex/$APP_NAME.app"
DEST="$HOME/Applications/$APP_NAME.app"

if [ "${1:-}" = "--build" ]; then scripts/build-app.sh; fi
[ -d "$SRC" ] || { echo "install.sh: $SRC is missing; run scripts/build-app.sh first" >&2; exit 1; }

if [ -d "$DEST" ] && diff -rq "$SRC" "$DEST" >/dev/null 2>&1; then
  echo "install.sh: $DEST is already this build; nothing to do"
  exit 0
fi

# Replacing the bundle under a running copy would leave it in an odd state.
if pgrep -f "$DEST/Contents/MacOS/" >/dev/null; then
  echo "install.sh: $APP_NAME is running from $DEST and is older than this build; quit it and run again" >&2
  exit 1
fi

echo "==> copy to $DEST"
mkdir -p "$HOME/Applications"
rm -rf "$DEST.new"
ditto "$SRC" "$DEST.new"
codesign --verify --strict "$DEST.new"
rm -rf "$DEST"
mv "$DEST.new" "$DEST"

echo "==> register with Launch Services"
"$LSREGISTER" -f "$DEST"
# Two bundles with the same id compete over which one opens files; keep only the installed one.
# (Older builds lived at build/<APP_NAME>.app.)
"$LSREGISTER" -u "$SRC" 2>/dev/null || true
"$LSREGISTER" -u "$PWD/build/$APP_NAME.app" 2>/dev/null || true

echo "installed $APP_NAME $APP_VERSION ($BUILD_NUMBER) at $DEST"
echo "To make it the default for Markdown, use its menu: $APP_NAME > Make $APP_NAME the Default for Markdown…"
