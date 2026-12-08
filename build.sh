#!/bin/bash
# Builds Bao.app (a menu-bar app with no Dock icon) into ./build
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=build/Bao.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Bao" "$APP/Contents/MacOS/Bao"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Bao</string>
  <key>CFBundleDisplayName</key><string>Bao</string>
  <key>CFBundleIdentifier</key><string>com.local.bao-companion</string>
  <key>CFBundleExecutable</key><string>Bao</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP. Run it with: open $APP"
