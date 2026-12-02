#!/bin/bash
# Takes the raw iPhone store screenshots on the sample letters (Samples/Dom), light and dark, in the iPhone 17 Pro Max
# Simulator: build/screenshots/iphone-6.9/<light|dark>/NN-<name>.png. Then scripts/store-assets.py frames them.
# `scripts/screenshots.sh duo`: the same on the iPhone Duo Simulator's big inner screen, into build/screenshots/iphone-duo.
# Open the Duo first (Simulator › Device › Posture › Open); no command line sets the fold.
# DOM_SHOT_DEVICE="<simulator name>" takes them on another Simulator of the same kind.
# Never the real Dom folder. Waits while another xcodebuild runs: one build at a time on this Mac.
set -euo pipefail

cd "$(dirname "$0")/.."

if [ "${1:-}" = duo ]; then
  DEVICE="${DOM_SHOT_DEVICE:-iPhone Duo}"
  OUT="$PWD/build/screenshots/iphone-duo"
else
  DEVICE="${DOM_SHOT_DEVICE:-iPhone 17 Pro Max}"
  OUT="$PWD/build/screenshots/iphone-6.9"
fi
DERIVED="${TMPDIR:-/tmp}/DomScreenshotsDerivedData"

while pgrep -x xcodebuild >/dev/null; do echo "Waiting for another xcodebuild…"; sleep 20; done

xcodegen generate
xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" -b >/dev/null
xcrun simctl status_bar "$DEVICE" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100

xcodebuild build-for-testing -project Dom.xcodeproj -scheme DomTest -destination "platform=iOS Simulator,name=$DEVICE" \
  -derivedDataPath "$DERIVED" -quiet

for mode in light dark; do
  rm -rf "${OUT:?}/$mode"
  xcrun simctl ui "$DEVICE" appearance "$mode"
  TEST_RUNNER_DOM_SHOTS="$OUT/$mode" xcodebuild test-without-building -project Dom.xcodeproj -scheme DomTest \
    -destination "platform=iOS Simulator,name=$DEVICE" -derivedDataPath "$DERIVED" -collect-test-diagnostics on-failure \
    -only-testing:DomUITests/StoreScreenshots -quiet
  count=$(find "$OUT/$mode" -name '*.png' | wc -l | tr -d ' ')
  [ "$count" -eq 5 ] || { echo "❌ $mode: $count of 5 screenshots"; exit 1; }
  if [ "${1:-}" = duo ]; then
    width=$(sips -g pixelWidth "$OUT/$mode/01-inbox.png" | awk '/pixelWidth/ { print $2 }')
    [ "$width" -gt 1500 ] || { echo "❌ Taken on the Duo's small outer screen. Open the Duo and run again."; exit 1; }
  fi
done

xcrun simctl ui "$DEVICE" appearance light
xcrun simctl status_bar "$DEVICE" clear
echo "✅ Raw screenshots in $OUT. Next: scripts/store-assets.py"
