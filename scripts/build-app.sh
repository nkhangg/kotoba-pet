#!/usr/bin/env bash
# Builds a release binary and wraps it into build/KotobaPet.app (ad-hoc signed).
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product KotobaPet
BIN="$(swift build -c release --show-bin-path)/KotobaPet"
APP=build/KotobaPet.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/KotobaPet"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/Pets/*.png "$APP/Contents/Resources/"
cp Resources/Icons/*.png "$APP/Contents/Resources/"
codesign --force --sign - "$APP" >/dev/null
echo "Built $APP"
