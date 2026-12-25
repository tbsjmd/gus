#!/bin/sh
# Builds Gus for Apple silicon and Intel and packs it into build/Gus.dmg. Needs uv (brew install uv).
# The app is only signed for local use, not notarized, so macOS asks people to confirm it once.
set -eu
cd "$(dirname "$0")/.."
ARCHS="arm64 x86_64" sh Scripts/build.sh Release build/Release
codesign --verify --strict build/Release/Gus.app
rm -f build/Gus.dmg
uvx --from dmgbuild==2.0.0 dmgbuild -s Scripts/dmg-settings.py -D app=build/Release/Gus.app Gus build/Gus.dmg
hdiutil verify -quiet build/Gus.dmg
MOUNT=$(mktemp -d)
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$MOUNT" build/Gus.dmg
trap 'hdiutil detach -quiet "$MOUNT"' EXIT
codesign --verify --strict "$MOUNT/Gus.app"
ls -lh build/Gus.dmg | awk '{ print "Made", $NF, "(" $5 ")" }'
shasum -a 256 build/Gus.dmg
