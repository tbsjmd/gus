#!/bin/sh
# Safety rule 2: release builds must not contain the debug 2-minute failsafe.
# Builds Debug and Release, then searches every file in each app bundle for the failsafe.
# Debug must contain it (proves this check can find it); Release must not.
set -eu
cd "$(dirname "$0")/.."
DD=build/release-check

build() {
    xcodebuild -project App/Gus.xcodeproj -scheme Gus -configuration "$1" -derivedDataPath "$DD" build -quiet
}

contains_failsafe() {
    grep -rqa -e GUS_DEBUG_FAILSAFE -e DebugFailsafe "$1"
}

build Debug
build Release
DEBUG_APP="$DD/Build/Products/Debug/Gus.app"
RELEASE_APP="$DD/Build/Products/Release/Gus.app"

if ! contains_failsafe "$DEBUG_APP"; then
    echo "FAIL: the Debug build has no failsafe, so this check can't be trusted"
    exit 1
fi
if contains_failsafe "$RELEASE_APP"; then
    echo "FAIL: the Release build contains the debug failsafe"
    exit 1
fi
echo "PASS: Debug has the 2-minute failsafe; Release has none"
