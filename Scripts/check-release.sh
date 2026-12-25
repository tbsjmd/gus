#!/bin/sh
# Safety rule 2: release builds must not contain the debug 2-minute failsafe, or the exception that lets test
# builds open the local test page.
# Builds Debug and Release, then searches every file in each app bundle for the failsafe.
# Debug must contain it (proves this check can find it); Release must not.
set -eu
cd "$(dirname "$0")/.."
DD=build/release-check

contains_failsafe() {
    grep -rqa -e GUS_DEBUG_FAILSAFE -e DebugFailsafe "$1"
}

sh Scripts/build.sh Debug "$DD/Debug" & DEBUG_BUILD=$!
sh Scripts/build.sh Release "$DD/Release" & RELEASE_BUILD=$!
wait "$DEBUG_BUILD"
wait "$RELEASE_BUILD"
DEBUG_APP="$DD/Debug/Gus.app"
RELEASE_APP="$DD/Release/Gus.app"

if ! contains_failsafe "$DEBUG_APP"; then
    echo "FAIL: the Debug build has no failsafe, so this check can't be trusted"
    exit 1
fi
if contains_failsafe "$RELEASE_APP"; then
    echo "FAIL: the Release build contains the debug failsafe"
    exit 1
fi
if ! grep -rqa localhost:8765 "$DEBUG_APP"; then
    echo "FAIL: the Debug build has no test page exception, so this check can't be trusted"
    exit 1
fi
if grep -rqa localhost:8765 "$RELEASE_APP"; then
    echo "FAIL: the Release build can open the local test page"
    exit 1
fi
echo "PASS: Debug has the 2-minute failsafe and the test page exception; Release has neither"
