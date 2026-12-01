#!/bin/bash
# Builds Dom Sorter: archive, sign with Developer ID, notarise, staple, zip.
# Usage: scripts/export-sorter.sh [prod|test]   (prod is the default)
# Team: DOM_TEAM_ID, else DEVELOPMENT_TEAM in Config/Local.xcconfig.
# Notarisation needs a keychain profile made once by the owner:
#   xcrun notarytool store-credentials dom-notary
set -euo pipefail

cd "$(dirname "$0")/.."

FLAVOR="${1:-prod}"
case "$FLAVOR" in
  prod) SCHEME="DomSorter"; NAME="Dom Sorter" ;;
  test) SCHEME="DomSorterTest"; NAME="Dom Sorter Test" ;;
  *) echo "Usage: $0 [prod|test]" >&2; exit 1 ;;
esac

PROFILE="dom-notary"
BUILD="build/export-$FLAVOR"
ARCHIVE="$BUILD/$SCHEME.xcarchive"
APP="$BUILD/app/$NAME.app"
ZIP="build/$SCHEME.zip"

TEAM="${DOM_TEAM_ID:-}"
if [[ -z "$TEAM" && -f Config/Local.xcconfig ]]; then
  TEAM="$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' Config/Local.xcconfig | head -1)"
fi
if [[ -z "$TEAM" ]]; then
  echo "No team ID. Copy Config/Local.xcconfig.example to Config/Local.xcconfig and fill it in, or set DOM_TEAM_ID." >&2
  exit 1
fi

rm -rf "$BUILD" "$ZIP"
mkdir -p "$BUILD"

xcodegen generate
xcodebuild -project Dom.xcodeproj -scheme "$SCHEME" -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$ARCHIVE" \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_IDENTITY="Apple Development" archive

cp Config/ExportOptions-DeveloperID.plist "$BUILD/ExportOptions.plist"
/usr/libexec/PlistBuddy -c "Add :teamID string $TEAM" "$BUILD/ExportOptions.plist"
xcodebuild -exportArchive -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$BUILD/ExportOptions.plist" -exportPath "$BUILD/app"

codesign --verify --strict --deep "$APP"

if ! xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "Signed, not notarised: the keychain profile \"$PROFILE\" is missing."
  echo "Make it once with: xcrun notarytool store-credentials $PROFILE"
  echo "Until then, the first open needs System Settings › Privacy & Security › Open Anyway."
  echo "$ZIP"
  exit 0
fi

ditto -c -k --keepParent "$APP" "$BUILD/notarise.zip"
xcrun notarytool submit "$BUILD/notarise.zip" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
spctl --assess --type execute "$APP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Signed and notarised: $ZIP"
