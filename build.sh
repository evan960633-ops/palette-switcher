#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -sm)" == "Darwin arm64" ]] || { echo "请使用 Apple Silicon Mac。" >&2; exit 1; }
mkdir -p build
out="$(mktemp -d "$PWD/build/local.XXXXXXXX")"
app="$out/Palette Switcher.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
plutil -lint Info.plist
python3 test.py
cp Info.plist "$app/Contents/"
cp Themes.json LICENSE THIRD_PARTY.md "$app/Contents/Resources/"
cp -R licenses "$app/Contents/Resources/"
xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 -O main.swift Switch.swift -o "$app/Contents/MacOS/PaletteSwitcher"
codesign --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
