#!/bin/bash
# Builds build/Notch.app for this Mac. UNIVERSAL=1 builds for Apple silicon and Intel.
set -euo pipefail
cd "$(dirname "$0")/.."
config=${1:-debug}
case "$config" in
    debug|release) ;;
    *) echo "Usage: $0 [debug|release]" >&2; exit 2 ;;
esac
scripts/build-adapter.sh
triples=("$(uname -m)")
if [[ -n "${UNIVERSAL:-}" ]]; then triples=(arm64 x86_64); fi
binaries=()
for arch in "${triples[@]}"; do
    options=(-j 2 -c "$config" --product NotchApp --triple "$arch-apple-macosx15.0")
    # A folder for each, as SwiftPM would otherwise start over on every change of architecture.
    if [[ "$arch" != "$(uname -m)" ]]; then options+=(--scratch-path ".build/$arch"); fi
    swift build "${options[@]}"
    binaries+=("$(swift build "${options[@]}" --show-bin-path)/NotchApp")
done
app=build/Notch.app
contents="$app/Contents"
adapter=vendor/mediaremote-adapter
framework="$contents/Frameworks/MediaRemoteAdapter.framework"
rm -rf "$app"
mkdir -p "$contents"/{MacOS,Resources,Frameworks}
lipo -create "${binaries[@]}" -output "$contents/MacOS/NotchApp"
cp Support/Info.plist "$contents/"
cp Support/AppIcon.icns LICENSE THIRD_PARTY_LICENSES.md "$contents/Resources/"
cp "$adapter/bin/mediaremote-adapter.pl" "$contents/Resources/"
ditto "$adapter/build/MediaRemoteAdapter.framework" "$framework"
identity=${SIGN_ID:-}
chain="$HOME/Library/Keychains/notch-signing.keychain-db"
if [[ -z "$identity" && -f "$chain" ]]; then
    identity=$(security find-identity -p codesigning "$chain" | awk '/"Notch Local Code Signing"/ && !found {print $2; found=1}')
fi
codesign --force --sign "${identity:--}" "$framework"
codesign --force --sign "${identity:--}" "$app"
codesign --verify --deep --strict "$app"
