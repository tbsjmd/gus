#!/bin/sh
# Builds Gus for Apple silicon and Intel and packs it into build/Gus.dmg. Needs uv (brew install uv).
# With a "Developer ID Application" certificate in the keychain, it also signs Gus and has Apple check
# (notarize) him, using the login saved once with: xcrun notarytool store-credentials gus
# Without one, Gus is only signed for local use, and macOS warns people who download him.
set -eu
cd "$(dirname "$0")/.."
ARCHS="arm64 x86_64" sh Scripts/build.sh Release build/Release
ID=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)
if [ -n "$ID" ]; then
    codesign --force --options runtime --timestamp --sign "$ID" build/Release/Gus.app
else
    echo "No Developer ID certificate: this DMG is for testing only."
fi
codesign --verify --strict build/Release/Gus.app
rm -f build/Gus.dmg
uvx --from dmgbuild==2.0.0 dmgbuild -s Scripts/dmg-settings.py -D app=build/Release/Gus.app Gus build/Gus.dmg
if [ -n "$ID" ]; then
    codesign --timestamp --sign "$ID" build/Gus.dmg
    xcrun notarytool submit build/Gus.dmg --keychain-profile gus --wait
    xcrun stapler staple build/Gus.dmg # fails, and stops here, if Apple said no
fi
hdiutil verify -quiet build/Gus.dmg
MOUNT=$(mktemp -d)
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$MOUNT" build/Gus.dmg
trap 'hdiutil detach -quiet "$MOUNT"' EXIT
codesign --verify --strict "$MOUNT/Gus.app"
[ -z "$ID" ] || spctl --assess --verbose "$MOUNT/Gus.app"
ls -lh build/Gus.dmg | awk '{ print "Made", $NF, "(" $5 ")" }'
shasum -a 256 build/Gus.dmg
