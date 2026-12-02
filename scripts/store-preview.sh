#!/bin/bash
# Records the App Store preview videos from Dom Test on the sample letters (Samples/Dom), never the real Dom folder:
#   scripts/store-preview.sh ios   # iPhone 17 Pro Max Simulator → fastlane/previews/ios/en-US/01-preview.mp4 (886x1920)
#   scripts/store-preview.sh mac   # Dom Test on this Mac         → fastlane/previews/mac/en-US/01-preview.mp4 (1920x1080)
# A UI test taps through and marks each scene; scripts/store-preview.py cuts the recording and adds the captions.
# Waits while another xcodebuild runs: one build at a time on this Mac.
set -euo pipefail

cd "$(dirname "$0")/.."

PLATFORM="${1:?ios or mac}"
DERIVED="${TMPDIR:-/tmp}/DomPreviewDerivedData"
WORK="$(mktemp -d)"
OUT="$PWD/fastlane/previews/$PLATFORM/en-US"
mkdir -p "$OUT"

while pgrep -x xcodebuild >/dev/null; do echo "Waiting for another xcodebuild…"; sleep 20; done
xcodegen generate

record_ios() {
  # Its own simulator, so a run never fights over one another session has open.
  local device="Dom Preview"
  xcrun simctl list devices | grep -q "$device (" ||
    xcrun simctl create "$device" "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max" >/dev/null
  xcrun simctl boot "$device" 2>/dev/null || true
  xcrun simctl bootstatus "$device" -b >/dev/null
  xcrun simctl ui "$device" appearance light
  xcrun simctl status_bar "$device" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100

  xcodebuild build-for-testing -project Dom.xcodeproj -scheme DomTest -destination "platform=iOS Simulator,name=$device" \
    -derivedDataPath "$DERIVED" -quiet

  xcrun simctl io "$device" recordVideo --codec=h264 --force "$WORK/raw.mov" 2>"$WORK/record.log" &
  local recorder=$!
  until grep -q "Recording started" "$WORK/record.log" 2>/dev/null; do sleep 0.1; done
  python3 -I -c 'import time; print(time.time())' >"$WORK/started"

  TEST_RUNNER_DOM_PREVIEW="$WORK/marks.txt" xcodebuild test-without-building -project Dom.xcodeproj -scheme DomTest \
    -destination "platform=iOS Simulator,name=$device" -derivedDataPath "$DERIVED" -collect-test-diagnostics on-failure \
    -only-testing:DomUITests/StorePreview -quiet || { kill -INT $recorder; exit 1; }

  kill -INT $recorder
  wait $recorder || true
  xcrun simctl status_bar "$device" clear
}

record_mac() {
  # Recording the window needs Screen Recording allowed for the app that runs this script (System Settings › Privacy &
  # Security).
  local app="$DERIVED/Build/Products/Debug/Dom Test.app"
  xcodebuild build -project Dom.xcodeproj -scheme DomTest -destination 'platform=macOS' -configuration Debug \
    -derivedDataPath "$DERIVED" -quiet
  swiftc -O scripts/record-window.swift -o "$WORK/record-window"

  # The sandboxed app reaches only its own container: the letters and the marks live in its temporary folder.
  local bundle sandbox folder
  bundle="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$app/Contents/Info.plist")"
  sandbox="$HOME/Library/Containers/$bundle/Data/tmp/DomPreview"
  folder="$sandbox/Dom Test"
  rm -rf "${sandbox:?}"
  mkdir -p "$sandbox"
  cp -R Samples/Dom "$folder"

  "$app/Contents/MacOS/Dom Test" -DomFolderPath "$folder" -DomCalendarFixture YES -DomStoreLook YES \
    -DomPreviewTour "$sandbox/marks.txt" -firstRunDone YES -AppleLanguages "(en-US)" -AppleLocale en_US &
  local dom=$!
  # Only Dom Test's window is recorded, without the pointer: nothing else on screen can get in. It starts once the tour
  # has sized the window.
  until grep -q "^ready " "$sandbox/marks.txt" 2>/dev/null; do sleep 0.2; done
  "$WORK/record-window" "Dom Test" "$WORK/raw.mov" 2>"$WORK/record.log" &
  local recorder=$!
  until grep -q "Recording started" "$WORK/record.log" 2>/dev/null; do
    kill -0 $recorder 2>/dev/null || { cat "$WORK/record.log"; kill $dom; exit 1; }
    sleep 0.1
  done
  python3 -I -c 'import time; print(time.time())' >"$WORK/started"
  wait $dom
  kill -INT $recorder
  wait $recorder || true
  cp "$sandbox/marks.txt" "$WORK/marks.txt"
  rm -rf "${sandbox:?}"
}

case "$PLATFORM" in
  ios) record_ios ;;
  mac) record_mac ;;
  *) echo "❌ ios or mac"; exit 1 ;;
esac

python3 -I scripts/store-preview.py "$PLATFORM" "$WORK/raw.mov" "$WORK/marks.txt" "$(cat "$WORK/started")" "$OUT/01-preview.mp4"
rm -rf "$WORK"
