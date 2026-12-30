#!/bin/bash
# Builds build/Use That Screen.app (menu bar app, ad-hoc signed) from the Swift package.
# Screen Recording and Accessibility permissions attach to the app's signature; an ad-hoc
# signature changes on every build, so macOS may ask again after rebuilding.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/usethatscreen"
APP='build/UTS Native Touch.app'
VERSION="${USETHATSCREEN_VERSION:-0.2.13}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/usethatscreen"
for b in "$(dirname "$BIN")"/*.bundle; do ditto "$b" "$APP/Contents/Resources/$(basename "$b")"; done
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.usethatscreen.host.nativetouch</string>
    <key>CFBundleName</key><string>UTS Native Touch</string>
    <key>CFBundleDisplayName</key><string>UTS Native Touch</string>
    <key>CFBundleExecutable</key><string>usethatscreen</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${VERSION}</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHumanReadableCopyright</key><string>MIT License</string>
    <key>NSLocalNetworkUsageDescription</key><string>Use That Screen finds and connects to devices on your local network.</string>
    <key>NSAudioCaptureUsageDescription</key><string>Use That Screen plays an app's sound on the device that shows its window.</string>
    <key>NSBonjourServices</key><array><string>_usethatscreen._tcp</string></array>
</dict>
</plist>
EOF
codesign --force --sign "${SIGN_IDENTITY:--}" --timestamp=none "$APP"
echo "built $APP"
