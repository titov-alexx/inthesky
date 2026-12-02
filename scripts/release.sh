#!/usr/bin/env bash
# Build a universal (arm64 + x86_64) app, sign with Developer ID, notarize, staple, and
# package as a .dmg in dist/.
#
#   TEAM_ID=ABCDE12345 scripts/release.sh            signed + notarized release
#   scripts/release.sh --unsigned                    universal build + unsigned dmg (for testing)
#   RESUME_SUBMISSION=<id> TEAM_ID=... scripts/release.sh
#       skip build and upload; wait for an existing app notarization submission, then continue
#
# One-time setup (see README "Releasing"):
#   1. A "Developer ID Application" certificate in your login keychain.
#   2. xcrun notarytool store-credentials "inthesky-notary" --apple-id <id> --team-id <TEAM_ID>
#      (it asks for an app-specific password; nothing is stored in this repo)
set -euo pipefail
cd "$(dirname "$0")/.."

UNSIGNED=0
[[ "${1:-}" == "--unsigned" ]] && UNSIGNED=1

APP_NAME="$(sed -n 's/^APP_NAME *= *//p' Resources/Base.xcconfig | head -1 | xargs)"   # single source: Resources/Base.xcconfig
SCHEME="MenuBarApp"
SLUG="$(sed -n 's/^PRODUCT_FILE *= *//p' Resources/Base.xcconfig | head -1 | xargs)"   # file name of the app and dmg, no spaces
NOTARY_PROFILE="${NOTARY_PROFILE:-inthesky-notary}"
VERSION="$(grep -E '^\s*MARKETING_VERSION:' project.yml | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
BUILD_DIR="build/release"
DIST="dist"
APP="$BUILD_DIR/Build/Products/Release/$SLUG.app"
DMG="$DIST/$SLUG-$VERSION.dmg"

if [[ $UNSIGNED -eq 0 ]]; then
  : "${TEAM_ID:?Set TEAM_ID to your 10-character Apple Developer Team ID}"
  IDENTITY="Developer ID Application"
  security find-identity -v -p codesigning | grep -q "Developer ID Application" \
    || { echo "No 'Developer ID Application' certificate in the keychain. See README > Releasing."; exit 1; }
fi

if [[ -z "${RESUME_SUBMISSION:-}" ]]; then
  echo "==> Generating project"
  scripts/generate.sh

  echo "==> Building universal Release ($VERSION)"
  rm -rf "$BUILD_DIR"
  if [[ $UNSIGNED -eq 1 ]]; then
    xcodebuild -project "$SCHEME.xcodeproj" -scheme "$SCHEME" -configuration Release \
      -derivedDataPath "$BUILD_DIR" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
      CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual build | tail -3
  else
    xcodebuild -project "$SCHEME.xcodeproj" -scheme "$SCHEME" -configuration Release \
      -derivedDataPath "$BUILD_DIR" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
      CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$IDENTITY" DEVELOPMENT_TEAM="$TEAM_ID" \
      OTHER_CODE_SIGN_FLAGS="--timestamp" ENABLE_HARDENED_RUNTIME=YES \
      CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO build | tail -3   # no get-task-allow: notarization rejects it
  fi

  echo "==> Architectures: $(lipo -archs "$APP/Contents/MacOS/$SLUG")"
  codesign --verify --deep --strict --verbose=1 "$APP"
fi

mkdir -p "$DIST"
if [[ $UNSIGNED -eq 0 ]]; then
  echo "==> Notarizing app"
  if [[ -n "${RESUME_SUBMISSION:-}" ]]; then
    SUB="$RESUME_SUBMISSION"
    xcrun notarytool wait "$SUB" --keychain-profile "$NOTARY_PROFILE"
  else
    ZIP="$BUILD_DIR/$SLUG.zip"
    ditto -c -k --keepParent "$APP" "$ZIP"
    SUB="$(xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait | tee /dev/stderr | sed -n 's/^  id: //p' | head -1)"
  fi
  status="$(xcrun notarytool info "$SUB" --keychain-profile "$NOTARY_PROFILE" | sed -n 's/^ *status: //p')"
  [[ "$status" == "Accepted" ]] || { echo "App notarization status: $status. Details: xcrun notarytool log $SUB --keychain-profile $NOTARY_PROFILE"; exit 1; }
  xcrun stapler staple "$APP"
fi

echo "==> Creating $DMG"
STAGE="$BUILD_DIR/dmg"
rm -rf "$STAGE" "$DMG"; mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG"

if [[ $UNSIGNED -eq 0 ]]; then
  codesign --force --timestamp --sign "$IDENTITY" "$DMG"
  echo "==> Notarizing dmg"
  DSUB="$(xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait | tee /dev/stderr | sed -n 's/^  id: //p' | head -1)"
  dstatus="$(xcrun notarytool info "$DSUB" --keychain-profile "$NOTARY_PROFILE" | sed -n 's/^ *status: //p')"
  [[ "$dstatus" == "Accepted" ]] || { echo "DMG notarization status: $dstatus. Details: xcrun notarytool log $DSUB --keychain-profile $NOTARY_PROFILE"; exit 1; }
  xcrun stapler staple "$DMG"
  echo "==> Gatekeeper check"
  spctl --assess --type open --context context:primary-signature -v "$DMG"
  spctl --assess --type execute -v "$APP"
fi

echo "==> Done: $DMG"
shasum -a 256 "$DMG"
