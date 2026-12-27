#!/bin/bash
# Builds the download for Apple silicon and Intel into build/ and checks it for traces of this Mac.
set -euo pipefail
cd "$(dirname "$0")"
VERSION=$(sed -n 's/.*CFBundleShortVersionString<\/key><string>\(.*\)<\/string>.*/\1/p' build.sh)
OUT=build/GroovePilot; ZIP="build/GroovePilot-$VERSION-mac.zip"
rm -rf "$OUT" "$ZIP" build/work build/universal; mkdir -p "$OUT"  # older apps kept in build/ stay
grep -q "\"version\": \"$VERSION\"" docs/neues.json || { echo "docs/neues.json says nothing about $VERSION." >&2; exit 1; }
FLAGS=(-c release --arch arm64 --arch x86_64 --package-path app --scratch-path build/work --product GroovePilot)
swift build "${FLAGS[@]}"
cp "$(swift build "${FLAGS[@]}" --show-bin-path)/GroovePilot" build/universal
strip -S -x build/universal  # debug info names the folders of this Mac
BINARY=build/universal APP="$OUT/GroovePilot.app" ./build.sh
mkdir -p "$OUT/For Live"; cp -R ableton/GroovePilot "$OUT/For Live/GroovePilot"; rm -rf "$OUT/For Live/GroovePilot/__pycache__"
cp docs/READ-ME-FIRST.txt "$OUT/"
xattr -cr "$OUT"
codesign --verify --deep --strict "$OUT/GroovePilot.app"
if grep -rlaF -e "$HOME" -e "$(id -un)" -e "$PWD" "$OUT"; then echo "Traces of this Mac found, see above." >&2; exit 1; fi
(cd build && ditto -c -k --norsrc --noextattr --keepParent GroovePilot "$(basename "$ZIP")")
lipo -archs "$OUT/GroovePilot.app/Contents/MacOS/GroovePilot"
shasum -a 256 "$ZIP"
