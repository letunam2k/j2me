#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
configuration="${1:-Release}"
case "$configuration" in Debug|Release) ;; *) echo "Expected Debug or Release" >&2; exit 2;; esac
output="$PWD/build/$configuration"
mkdir -p "$output"
xcodebuild -project AnPi.xcodeproj -scheme AnPi -configuration "$configuration" \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$output/Derived" \
  ARCHS=arm64 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
app="$output/Derived/Build/Products/$configuration-iphoneos/AnPi.app"
test -x "$app/AnPi"
xcrun lipo -verify_arch arm64 "$app/AnPi"
stage=$(mktemp -d "$output/package-XXXXXX")
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/AnPi.app"
(cd "$stage" && ditto -c -k --keepParent Payload "$stage/AnPi.ipa")
unzip -tq "$stage/AnPi.ipa"
mv "$stage/AnPi.ipa" "$output/AnPi-$configuration-unsigned.ipa"
