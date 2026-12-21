#!/bin/bash
# Builds a release SoundScrubApp and assembles dist/SoundScrub.app (ad-hoc signed, not notarized).
# Usage: scripts/package-app.sh            -> dist/SoundScrub.app
#        scripts/package-app.sh --zip      -> also dist/SoundScrub-<version>.zip
#        scripts/package-app.sh --install  -> also copies it to ~/Applications
set -euo pipefail
cd "$(dirname "$0")/.."

# SwiftUI macros need full Xcode; fall back to it if xcode-select points at the Command Line Tools.
if [[ "$(xcode-select -p 2>/dev/null)" == *CommandLineTools* && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

swift build -c release --product SoundScrubApp
BIN="$(swift build -c release --show-bin-path)/SoundScrubApp"
[[ -x "$BIN" ]] || { echo "build product not found: $BIN" >&2; exit 1; }

APP="dist/SoundScrub.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/SoundScrub"

# Future app icon: drop an AppIcon.icns in Resources/ and it is picked up here.
ICON_KEY=""
if [[ -f resources/AppIcon.icns ]]; then
  cp resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
  ICON_KEY="<key>CFBundleIconFile</key><string>AppIcon</string>"
fi

VERSION="0.1.0"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>SoundScrub</string>
  <key>CFBundleDisplayName</key><string>SoundScrub</string>
  <key>CFBundleIdentifier</key><string>app.soundscrub.SoundScrub</string>
  <key>CFBundleExecutable</key><string>SoundScrub</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.music</string>
  ${ICON_KEY}
  <key>CFBundleDocumentTypes</key>
  <array><dict>
    <key>CFBundleTypeName</key><string>Audio</string>
    <key>CFBundleTypeRole</key><string>Viewer</string>
    <key>LSHandlerRank</key><string>Alternate</string>
    <key>LSItemContentTypes</key><array><string>public.audio</string></array>
  </dict></array>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
codesign --verify --verbose "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--zip" ]]; then
  ditto -c -k --keepParent "$APP" "dist/SoundScrub-${VERSION}.zip"
  echo "Wrote dist/SoundScrub-${VERSION}.zip"
fi

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/SoundScrub.app"
  cp -R "$APP" "$HOME/Applications/"
  echo "Installed to $HOME/Applications/SoundScrub.app"
fi
