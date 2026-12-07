#!/bin/bash
# Installs the built app to ~/Applications (no admin rights needed) and registers it with
# Launch Services, as the only registered copy of its bundle id. It sets no default handler:
# that is the app's own Make Default action (R3).
#   scripts/install.sh [--build]     --build runs scripts/build-app.sh first
set -euo pipefail
cd "$(dirname "$0")/.."
source config/app.env
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
SRC="$PWD/build/app.noindex/$APP_NAME.app"
DEST="$HOME/Applications/$APP_NAME.app"

if [ "${1:-}" = "--build" ]; then scripts/build-app.sh; fi
[ -d "$SRC" ] || { echo "install.sh: $SRC is missing; run scripts/build-app.sh first" >&2; exit 1; }

# Paths of every bundle Launch Services knows with this bundle id.
registered_copies() {
  "$LSREGISTER" -dump | awk -v id="$BUNDLE_ID" '
    /^path:/ { sub(/^path: */, ""); sub(/ \(0x[0-9a-f]+\)$/, ""); path = $0 }
    /^identifier:/ { if ($2 == id) print path }' | sort -u
}

# Registers $DEST and unregisters every other copy: two bundles with the same id compete over
# which one opens files, and a stale one (an old build folder) can win.
register() {
  echo "==> register with Launch Services"
  "$LSREGISTER" -f "$DEST"
  while IFS= read -r copy; do
    [ -n "$copy" ] && [ "$copy" != "$DEST" ] || continue
    echo "    unregistering stale copy: $copy"
    "$LSREGISTER" -u "$copy" || echo "install.sh: could not unregister $copy" >&2
  done < <(registered_copies)
  local left
  left="$(registered_copies)"
  if [ "$left" != "$DEST" ]; then
    echo "install.sh: expected exactly one registered copy of $BUNDLE_ID at $DEST, found:" >&2
    echo "${left:-<none>}" >&2
    exit 1
  fi
}

if [ -d "$DEST" ] && diff -rq "$SRC" "$DEST" >/dev/null 2>&1; then
  echo "install.sh: $DEST is already this build"
  register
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

register

echo "installed $APP_NAME $APP_VERSION ($BUILD_NUMBER) at $DEST"
echo "To make it the default for Markdown, use its menu: $APP_NAME > Make $APP_NAME the Default for Markdown…"
