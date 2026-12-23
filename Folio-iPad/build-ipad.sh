#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
flutter pub get --enforce-lockfile
flutter build ios --release --no-codesign --no-pub
app=build/ios/iphoneos/Runner.app
test -f "$app/Runner"
test ! -e "$app/embedded.mobileprovision"
test "$(/usr/libexec/PlistBuddy -c 'Print :UIDeviceFamily:0' "$app/Info.plist")" = 2
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")" = com.awsrazin.folio.ipad
lipo -verify_arch arm64 "$app/Runner"
lipo -verify_arch arm64 "$app/Frameworks/App.framework/App"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/Payload" dist
ditto "$app" "$stage/Payload/Folio.app"
(cd "$stage" && COPYFILE_DISABLE=1 /usr/bin/zip -qry Folio-iPad.ipa Payload)
mv "$stage/Folio-iPad.ipa" dist/
(cd dist && unzip -tq Folio-iPad.ipa && shasum -a 256 Folio-iPad.ipa > Folio-iPad.ipa.sha256)
echo "Folio-iPad.ipa is ready for personal signing."
