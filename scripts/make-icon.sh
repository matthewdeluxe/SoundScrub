#!/bin/bash
# Regenerates resources/AppIcon.icns from resources/AppIcon-source.svg.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(xcode-select -p 2>/dev/null)" == *CommandLineTools* && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
SET="$(mktemp -d)/AppIcon.iconset"
swift scripts/make-icon.swift resources/AppIcon-source.svg "$SET"
iconutil -c icns "$SET" -o resources/AppIcon.icns
echo "Wrote resources/AppIcon.icns"
