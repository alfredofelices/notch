#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
revision=ca788dc4375c50433e64c7891a8002eda2018a3d
src=vendor/mediaremote-adapter
if [[ ! -d "$src" ]]; then
    git clone https://github.com/ungive/mediaremote-adapter "$src"
fi
cd "$src"
[[ -e .git ]] || exit 1
if [[ $(git rev-parse HEAD) != "$revision" ]]; then
    git checkout --detach "$revision"
fi
[[ $(git rev-parse HEAD) == "$revision" ]]
git diff --quiet HEAD -- || { echo "Modified adapter sources" >&2; exit 1; }
if [[ -f build/MediaRemoteAdapter.framework/MediaRemoteAdapter && $(cat build/.revision 2>/dev/null) == "$revision" ]]; then
    exit 0
fi
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release --target MediaRemoteAdapter -j 2
echo "$revision" > build/.revision
