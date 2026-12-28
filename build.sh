#!/bin/zsh
# Builds VoiceType.app in ./build. Run: ./build.sh
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/VoiceType"

APP="build/VoiceType.app"
# Update the bundle in place instead of deleting it: a fresh bundle on every build makes
# Spotlight and Launchpad list a new "VoiceType" each time.
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/VoiceType"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"  # regenerate with: swift scripts/make_icon.swift

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.voicetype.app</string>
    <key>CFBundleName</key><string>VoiceType</string>
    <key>CFBundleExecutable</key><string>VoiceType</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSMicrophoneUsageDescription</key><string>VoiceType listens while you hold the hotkey so it can type what you say.</string>
</dict>
</plist>
PLIST

# Sign with a real identity when one exists: macOS ties the mic and Accessibility permissions
# to the signature, and an ad-hoc signature changes on every build, which drops them.
IDENTITY="$(security find-identity -v -p codesigning | grep -m1 'Apple Development' | awk '{print $2}' || true)"
xattr -cr "$APP"  # codesign rejects Finder metadata left on the bundle
codesign --force --deep --sign "${IDENTITY:--}" "$APP"
echo "Signed with ${IDENTITY:-ad-hoc signature}"
echo "Built $APP"
