#!/bin/bash
# Build for Apple silicon and pack build/Dockwood-<version>-arm64.dmg
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
APP=build/Dockwood.app
strip -S -x "$APP/Contents/MacOS/Dockwood"
codesign --force --sign - "$APP"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG=build/Dockwood-$VERSION-arm64.dmg
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Dockwood $VERSION" -srcfolder "$STAGE" -format UDZO -ov -quiet "$DMG"
echo "OK: $DMG"
