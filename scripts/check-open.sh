#!/bin/bash
# Opens one file per Markdown extension the way Finder does, through Launch Services, and checks
# that each reaches first paint with no Open panel and leaves the file unchanged (R1, R2, R4).
# Prints cold-start and warm-open times. Not part of test.sh: it launches the real app.
#   scripts/check-open.sh [--default] [--app PATH]
#     --default   open each file with `open FILE`, as a Finder double-click does. Needs
#                 previewPlus to be the default app; otherwise another app opens the files.
#     --app PATH  the app to test (default: ~/Applications/previewPlus.app)
set -euo pipefail
cd "$(dirname "$0")/.."
source config/app.env
APP="$HOME/Applications/$APP_NAME.app"
VIA_DEFAULT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --default) VIA_DEFAULT=1 ;;
    --app) APP="$2"; shift ;;
    *) echo "usage: $0 [--default] [--app PATH]" >&2; exit 2 ;;
  esac
  shift
done
[ -d "$APP" ] || { echo "check-open.sh: $APP is missing; run scripts/install.sh --build" >&2; exit 1; }
# `open -a` registers the app it starts with Launch Services. A second registered copy of the
# bundle id competes with the installed one, so test installed copies only.
case "$(cd "$APP" && pwd -P)" in
  /Applications/*|"$HOME"/Applications/*) ;;
  *) echo "check-open.sh: $APP is not in an Applications folder; install it with scripts/install.sh" >&2; exit 1 ;;
esac
if pgrep -x "$APP_NAME" >/dev/null; then
  echo "check-open.sh: $APP_NAME is running; quit it first (a cold start needs it closed)" >&2
  exit 1
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/check-open.XXXXXX")"
LOG="$WORK/log.txt"
STREAM=""
cleanup() {
  if [ -n "$STREAM" ]; then kill "$STREAM" 2>/dev/null; wait "$STREAM" 2>/dev/null; fi
  pkill -TERM -x "$APP_NAME" 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
# Epoch milliseconds of a compact log line's "YYYY-MM-DD HH:MM:SS.mmm" time stamp.
line_ms() {
  perl -MTime::Local=timelocal -ne '
    /^(\d+)-(\d+)-(\d+) (\d+):(\d+):(\d+)\.(\d+)/ or next;
    printf "%d\n", timelocal($6, $5, $4, $3, $2 - 1, $1) * 1000 + substr("$7" . "000", 0, 3); last'
}
# What must stay the same: content, modification time (to the nanosecond), inode, mode, flags,
# extended attributes with their values, and the folder's listing. Not ctime: Launch Services
# adds com.apple.lastuseddate#PS when `open` hands a file to an app, which changes ctime; that
# attribute is left out for the same reason.
file_state() {
  local name
  shasum -a 256 "$1" | cut -d' ' -f1
  stat -f '%Fm %i %p %f' "$1"
  xattr "$1" | grep -v '^com.apple.lastuseddate#PS$' | while IFS= read -r name; do
    printf '%s=%s\n' "$name" "$(xattr -px "$name" "$1" | tr -d ' \n')"
  done
  ls -a "$(dirname "$1")" | grep -v '^log.txt$' | grep -v '\.before$'
}
quit_app() {
  pkill -TERM -x "$APP_NAME" 2>/dev/null || true
  for _ in $(seq 50); do pgrep -x "$APP_NAME" >/dev/null || return 0; sleep 0.1; done
  echo "check-open.sh: $APP_NAME did not quit" >&2; exit 1
}
open_file() {
  if [ "$VIA_DEFAULT" = 1 ]; then open "$1"; else open -a "$APP" "$1"; fi
}
# Waits for the next "first paint" after line $1 of the log and prints its time; fails on an
# Open panel or a failed open.
wait_paint() {
  local from=$1 line
  for _ in $(seq 100); do
    line="$(tail -n +"$from" "$LOG" | grep -m1 -E 'first paint|showing Open panel|open failed' || true)"
    case "$line" in
      *"first paint"*) printf '%s\n' "$line" | line_ms; return 0 ;;
      *"showing Open panel"*) echo "FAIL: the Open panel appeared instead of the file" >&2; return 1 ;;
      *"open failed"*) echo "FAIL: $line" >&2; return 1 ;;
    esac
    sleep 0.1
  done
  echo "FAIL: no first paint within 10 s" >&2
  [ "$VIA_DEFAULT" = 1 ] && echo "      is $APP_NAME the default app for this extension?" >&2
  return 1
}

/usr/bin/log stream --style compact --level default \
  --predicate "subsystem == \"$BUNDLE_ID\" AND category == \"lifecycle\"" > "$LOG" 2>&1 &
STREAM=$!
sleep 1 # log stream needs a moment before it delivers lines

EXTS=(md markdown mdown mkd mkdn)
for ext in "${EXTS[@]}"; do
  printf '# Check %s\n\nSome *text* and a [link](https://example.com).\n' "$ext" > "$WORK/x.$ext"
done
for ext in "${EXTS[@]}"; do file_state "$WORK/x.$ext" > "$WORK/x.$ext.before"; done

failures=0
echo "==> cold start: open each file with $APP_NAME closed ($([ "$VIA_DEFAULT" = 1 ] && echo "open FILE" || echo "open -a"))"
for ext in "${EXTS[@]}"; do
  from=$(($(wc -l < "$LOG") + 1))
  start=$(now_ms)
  if open_file "$WORK/x.$ext" && paint=$(wait_paint "$from"); then
    echo "    .$ext  first paint after $((paint - start)) ms"
  else
    echo "    .$ext  FAILED"; failures=$((failures + 1))
  fi
  quit_app
done

echo "==> warm: open each other file while the app shows x.md"
from=$(($(wc -l < "$LOG") + 1))
{ open_file "$WORK/x.md" && wait_paint "$from" >/dev/null; } \
  || { echo "    could not start with x.md"; failures=$((failures + 1)); }
for ext in "${EXTS[@]:1}"; do
  from=$(($(wc -l < "$LOG") + 1))
  start=$(now_ms)
  if open_file "$WORK/x.$ext" && paint=$(wait_paint "$from"); then
    echo "    .$ext  first paint after $((paint - start)) ms"
  else
    echo "    .$ext  FAILED"; failures=$((failures + 1))
  fi
done
quit_app

echo "==> files unchanged (R4)"
for ext in "${EXTS[@]}"; do
  if file_state "$WORK/x.$ext" | cmp -s - "$WORK/x.$ext.before"; then
    echo "    .$ext  unchanged"
  else
    echo "    .$ext  CHANGED"; diff <(file_state "$WORK/x.$ext") "$WORK/x.$ext.before" || true
    failures=$((failures + 1))
  fi
done

echo "Times include \`open\` itself and use small files; the R22 benchmark (M5) measures the spec's cases."
[ "$failures" = 0 ] && echo "check-open.sh: all checks passed" || { echo "check-open.sh: $failures failed"; exit 1; }
