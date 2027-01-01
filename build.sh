#!/bin/bash
# Build and package build/AIScreen.app
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=build/AIScreen.app
mkdir -p "$APP/Contents/MacOS"
cp .build/release/AIScreen "$APP/Contents/MacOS/AIScreen"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.aiscreen</string>
<key>CFBundleName</key><string>AIScreen</string>
<key>CFBundleExecutable</key><string>AIScreen</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force --sign - "$APP"
echo "OK: $APP"
