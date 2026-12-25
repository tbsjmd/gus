#!/bin/sh
# Builds Gus.app without opening it: sh Scripts/build.sh Debug|Release <output folder>
# Uses Xcode when it's installed, otherwise Apple's command line tools.
set -eu
cd "$(dirname "$0")/.."
CONFIG=${1:-Debug}
OUT=${2:-build/$CONFIG}
APP="$OUT/Gus.app"
mkdir -p "$OUT"
rm -rf "$APP"

if xcodebuild -version >/dev/null 2>&1; then
    xcodebuild -project App/Gus.xcodeproj -scheme Gus -configuration "$CONFIG" -derivedDataPath "$OUT/dd" build -quiet
    cp -R "$OUT/dd/Build/Products/$CONFIG/Gus.app" "$APP"
    exit 0
fi

case "$CONFIG" in
    Debug) FLAGS="-D DEBUG -Onone" ;;
    Release) FLAGS="-O -wmo" ;;
    *) echo "Use Debug or Release"; exit 1 ;;
esac
FLAGS="$FLAGS -swift-version 6 -target $(uname -m)-apple-macosx15.0"
TMP="$OUT/objects"
mkdir -p "$TMP" "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc $FLAGS -parse-as-library -module-name GusKit -emit-module -emit-module-path "$TMP/GusKit.swiftmodule" \
    -emit-library -static -o "$TMP/libGusKit.a" App/GusKit/Sources/GusKit/*.swift
swiftc $FLAGS -module-name Gus -I "$TMP" -L "$TMP" -lGusKit App/Gus/*.swift -o "$APP/Contents/MacOS/Gus"

cp App/Gus/Gus.icns "$APP/Contents/Resources/"
# The same values Xcode generates from the project's build settings.
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleDisplayName</key><string>Gus</string>
<key>CFBundleExecutable</key><string>Gus</string>
<key>CFBundleIconFile</key><string>Gus</string>
<key>CFBundleIdentifier</key><string>com.benfriedman.gus</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleName</key><string>Gus</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
<key>CFBundleVersion</key><string>1</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP" 2>/dev/null
