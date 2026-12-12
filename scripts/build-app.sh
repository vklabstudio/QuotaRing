#!/bin/bash
# Builds QuotaRing.app (menu bar only, no Dock icon) into ./dist
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP="dist/QuotaRing.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/QuotaRing "$APP/Contents/MacOS/QuotaRing"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>QuotaRing</string>
  <key>CFBundleDisplayName</key><string>QuotaRing</string>
  <key>CFBundleIdentifier</key><string>io.quotaring.app</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleExecutable</key><string>QuotaRing</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP"
