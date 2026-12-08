#!/bin/bash
# Builds previewPlus.app from the command line, without Xcode.
#   scripts/build-app.sh [release|debug]     -> build/app.noindex/<APP_NAME>.app
# The .noindex folder keeps Spotlight from finding the build, which would register it with Launch
# Services next to the installed copy (scripts/install.sh).
set -euo pipefail
cd "$(dirname "$0")/.."
source config/app.env
CONFIG="${1:-release}"
# macOS version strings take numbers only: 1.0.0-rc.1 shows as 1.0.0, told apart by BUILD_NUMBER.
SHORT_VERSION="$(node web/scripts/semver.ts core "$APP_VERSION")" \
  || { echo "build-app.sh: APP_VERSION=$APP_VERSION in config/app.env is not a semantic version" >&2; exit 1; }

echo "==> web assets"
# Reinstall when the lockfile is newer than the last install.
(cd web && { [ node_modules/.package-lock.json -nt package-lock.json ] || npm ci; } && npm run --silent build)

echo "==> swift ($CONFIG)"
swift build -c "$CONFIG" --product previewPlus
swift build -c "$CONFIG" --product previewPlusQuickLook
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

echo "==> bundle"
APP="build/app.noindex/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/previewPlus" "$APP/Contents/MacOS/$APP_NAME"
cp -R web/dist "$APP/Contents/Resources/web"
# Quick Look preview extension: its renderer script and stylesheet move out of the app's web folder.
QL_NAME=previewPlusQuickLook
APPEX="$APP/Contents/PlugIns/$QL_NAME.appex"
mkdir -p "$APPEX/Contents/MacOS"
cp "$BIN_DIR/$QL_NAME" "$APPEX/Contents/MacOS/$QL_NAME"
mv "$APP/Contents/Resources/web/quicklook" "$APPEX/Contents/Resources"
# Licences: previewPlus's own, and those of the npm packages in the bundles (MIT, BSD, ISC and
# Apache 2.0 ask that copies keep them). The extension bundles some of the same packages.
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"
mv "$APP/Contents/Resources/web/THIRD_PARTY_LICENSES.txt" "$APP/Contents/Resources/"
cp LICENSE "$APPEX/Contents/Resources/LICENSE.txt"
cp "$APP/Contents/Resources/THIRD_PARTY_LICENSES.txt" "$APPEX/Contents/Resources/"
# App icon: every size iconutil wants, scaled from the 1024 px master.
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    sips -z $size $size Resources/icon/AppIcon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) Resources/icon/AppIcon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$(dirname "$ICONSET")"
sed -e "s|@APP_NAME@|$APP_NAME|g" -e "s|@BUNDLE_ID@|$BUNDLE_ID|g" \
    -e "s|@APP_VERSION@|$SHORT_VERSION|g" -e "s|@BUILD_NUMBER@|$BUILD_NUMBER|g" \
    -e "s|@MIN_MACOS@|$MIN_MACOS|g" Resources/Info.plist.in > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
printf 'APPL????' > "$APP/Contents/PkgInfo"
sed -e "s|@APP_NAME@|$APP_NAME|g" -e "s|@BUNDLE_ID@|$BUNDLE_ID|g" -e "s|@QL_NAME@|$QL_NAME|g" \
    -e "s|@APP_VERSION@|$SHORT_VERSION|g" -e "s|@BUILD_NUMBER@|$BUILD_NUMBER|g" \
    -e "s|@MIN_MACOS@|$MIN_MACOS|g" Resources/QuickLook-Info.plist.in > "$APPEX/Contents/Info.plist"
plutil -lint "$APPEX/Contents/Info.plist" >/dev/null

echo "==> sign (ad-hoc)"
# Inside out, never --deep: the extension keeps its own entitlements (Quick Look loads only
# sandboxed extensions), then the app seals it.
codesign --force --sign - --options runtime --entitlements Resources/QuickLook.entitlements "$APPEX"
codesign --force --sign - --options runtime "$APP"
codesign --verify --strict --deep "$APP"
echo "built $APP"
