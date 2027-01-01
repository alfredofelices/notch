#!/bin/bash
# Builds the universal release app and packs it into build/Notch-<version>.dmg, with its checksum.
set -euo pipefail
cd "$(dirname "$0")/.."
UNIVERSAL=1 scripts/build-app.sh release
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Support/Info.plist)
name="Notch-$version.dmg"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
ditto build/Notch.app "$root/Notch.app"
ln -s /Applications "$root/Applications"
hdiutil create -quiet -ov -format UDZO -volname Notch -srcfolder "$root" "build/$name"
cd build
shasum -a 256 "$name" | tee "$name.sha256"
