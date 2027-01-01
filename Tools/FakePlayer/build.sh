#!/bin/bash
# Builds an ad hoc signed FakePlayer.app into build/tools/.
set -euo pipefail

source_dir="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$source_dir/../.." && pwd)"
app="$root/build/tools/FakePlayer.app"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$source_dir/Info.plist" "$app/Contents/Info.plist"
swiftc -swift-version 6 -warnings-as-errors -o "$app/Contents/MacOS/FakePlayer" "$source_dir/main.swift"
codesign --force --sign - "$app"
echo "Built $app"
