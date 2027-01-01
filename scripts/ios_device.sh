#!/bin/bash
# Signed Release build for a real iPhone, installed if IOS_DEVICE is set.
#
#   DEVELOPMENT_TEAM=<team id> [IOS_DEVICE=<udid>] [CONTACTS_SYNC=1] scripts/ios_device.sh
#
# iOS Contacts sync is left out unless CONTACTS_SYNC=1. It needs the app group
# group.net.patcox.venti registered with Apple and attached to both app ids
# (net.patcox.venti and net.patcox.venti.contactsprovider). Without it, the app
# has no group container, so Settings hides the iOS Contacts switch.
set -eo pipefail
cd "$(dirname "$0")/.."
: "${DEVELOPMENT_TEAM:?set DEVELOPMENT_TEAM to the Apple team id}"

packages="$PWD/build/ios/SourcePackages"
app=build/ios/dd/Build/Products/Release-iphoneos/Runner.app
# netrc: the default keychain lookup can hang on a prompt nobody sees.
common=(-workspace ios/Runner.xcworkspace -scheme Runner
  -clonedSourcePackagesDirPath "$packages" -packageAuthorizationProvider netrc)

settings=(DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM")
if [ "${CONTACTS_SYNC:-0}" != 1 ]; then
  settings+=(CODE_SIGN_ENTITLEMENTS= EXCLUDED_SOURCE_FILE_NAMES=TwentyContactsProvider.appex)
fi

flutter pub get
xcodebuild -resolvePackageDependencies "${common[@]}"
flutter build ios --release --config-only --no-codesign
rm -rf "$app" # an earlier build may have embedded the extension
xcodebuild "${common[@]}" -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath build/ios/dd -allowProvisioningUpdates \
  -allowProvisioningDeviceRegistration "${settings[@]}" build

if [ -n "${IOS_DEVICE:-}" ]; then
  xcrun devicectl device install app --device "$IOS_DEVICE" "$app"
fi
