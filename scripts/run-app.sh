#!/bin/bash
# Runs Dom Test in the iPhone simulator on a fresh copy of the made-up letters in Samples/Dom (the sample letters).
# Never the real Dom folder. Usage: scripts/run-app.sh ["iPhone 17 Pro Max"] [launch arguments, e.g. -DomCalendarFixture YES]
set -euo pipefail

cd "$(dirname "$0")/.."

DEVICE="${1:-iPhone 17 Pro Max}"
if [ $# -gt 0 ]; then shift; fi
FIXTURE="${TMPDIR:-/tmp}/DomFixture"
APP="build/Build/Products/Debug-iphonesimulator/Dom Test.app"

xcodegen generate
xcodebuild -project Dom.xcodeproj -scheme DomTest -configuration Debug -destination "platform=iOS Simulator,name=$DEVICE" -derivedDataPath build build -quiet
rm -rf "$FIXTURE"
cp -R Samples/Dom "$FIXTURE"
xcrun simctl boot "$DEVICE" 2>/dev/null || true
open -a Simulator 2>/dev/null || true
xcrun simctl install "$DEVICE" "$APP"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")"
xcrun simctl launch "$DEVICE" "$BUNDLE_ID" -DomFolderPath "$FIXTURE" ${1+"$@"}
