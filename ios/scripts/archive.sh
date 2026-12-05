#!/bin/bash
# Builds Najwa.xcarchive without any certificate, then gives the app and its widgets their entitlements with an
# ad-hoc signature, so Apple's export step (or Xcode's Organizer) can re-sign it for TestFlight.
set -eo pipefail
cd "$(dirname "$0")/.."
BUILD="${1:-1}"
xcodegen generate
rm -rf Najwa.xcarchive
xcodebuild archive -project Najwa.xcodeproj -scheme Najwa -configuration Release -destination 'generic/platform=iOS' \
  -archivePath Najwa.xcarchive -derivedDataPath device CURRENT_PROJECT_VERSION="$BUILD" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" > device.log 2>&1 || true
grep -E "error:|ARCHIVE (SUCCEEDED|FAILED)" device.log | sort -u | head -30
APP=Najwa.xcarchive/Products/Applications/Najwa.app
grep -q "ARCHIVE SUCCEEDED" device.log
test -d "$APP/PlugIns/NajwaWidget.appex"
test -f "$APP/adhan1.caf" && test -f "$APP/adhan2.caf"
test -d "$APP/PlugIns/NajwaNotify.appex"
test -f "$APP/PrivacyInfo.xcprivacy"
codesign --force --sign - --entitlements NajwaNotify/NajwaNotify.entitlements "$APP/PlugIns/NajwaNotify.appex"
codesign --force --sign - --entitlements NajwaWidget/NajwaWidget.entitlements "$APP/PlugIns/NajwaWidget.appex"
codesign --force --sign - --entitlements Najwa/Najwa.entitlements "$APP"
codesign -d --entitlements - "$APP" 2>/dev/null | head -20
for x in "$APP/PlugIns/"*.appex; do codesign -d --entitlements - "$x" 2>/dev/null | grep -q "group.org.najwa.app" || { echo "no app group in $x"; exit 1; }; done
/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' -c 'Print :CFBundleVersion' -c 'Print :MinimumOSVersion' -c 'Print :DTXcode' "$APP/Info.plist"
