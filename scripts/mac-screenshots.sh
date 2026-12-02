#!/bin/bash
# Takes the raw Mac store screenshots: Dom Test on a fresh copy of the sample letters (Samples/Dom) shows each scene
# (-DomWindowShots) and this script captures its window into build/screenshots/mac/<light|dark>/NN-<name>.png.
# Then scripts/store-assets.py frames them. Needs Screen Recording allowed for the app that runs it (Terminal).
# Never the real Dom folder. Waits while another xcodebuild runs: one build at a time on this Mac.
set -euo pipefail

cd "$(dirname "$0")/.."

OUT="$PWD/build/screenshots/mac"
DERIVED="${TMPDIR:-/tmp}/DomScreenshotsDerivedData"
APP="$DERIVED/Build/Products/Debug/Dom Test.app"
# The Mac app is sandboxed: the letters and the pictures live in its own container's temporary folder.

while pgrep -x xcodebuild >/dev/null; do echo "Waiting for another xcodebuild…"; sleep 20; done

xcodegen generate
xcodebuild build -project Dom.xcodeproj -scheme DomTest -destination 'platform=macOS' -configuration Debug \
  -derivedDataPath "$DERIVED" -quiet

BUNDLE_ID="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist")"
SANDBOX="$HOME/Library/Containers/$BUNDLE_ID/Data/tmp/DomMacShots"
FOLDER="$SANDBOX/Dom Test"
for mode in light dark; do
  rm -rf "${OUT:?}/$mode" "${SANDBOX:?}"
  mkdir -p "$SANDBOX" "$OUT"
  cp -R Samples/Dom "$FOLDER"
  # A reader seen just now, so the sidebar says "Reader: on".
  printf '{"heartbeat":"%s","hostName":"MacBook","lastReadAt":"%s"}' "$(date -u +%FT%TZ)" "$(date -u -v-4M +%FT%TZ)" > "$FOLDER/.dom/sorter.json"
  dark=NO; [ "$mode" = dark ] && dark=YES
  "$APP/Contents/MacOS/Dom Test" -DomFolderPath "$FOLDER" -DomCalendarFixture YES -DomStoreLook YES -DomWindowShots "$SANDBOX/shots" \
    -firstRunDone YES -AppleLanguages "(en-US)" -AppleLocale en_US -DomWindowShotsDark "$dark" &
  app=$!
  while kill -0 "$app" 2>/dev/null; do
    for ready in "$SANDBOX"/shots/*.window; do
      [ -e "$ready" ] || continue
      screencapture -x -o -l "$(cat "$ready")" "$SANDBOX/capture.png"
      mv "$SANDBOX/capture.png" "${ready%.window}.png"
      rm "$ready"
    done
    sleep 0.2
  done
  rm -f "$SANDBOX"/shots/*.window
  cp -R "$SANDBOX/shots" "$OUT/$mode"
  count=$(find "$OUT/$mode" -name '*.png' | wc -l | tr -d ' ')
  [ "$count" -eq 3 ] || { echo "❌ $mode: $count of 3 screenshots"; exit 1; }
done
rm -rf "${SANDBOX:?}"
echo "✅ Raw screenshots in $OUT. Next: scripts/store-assets.py"
