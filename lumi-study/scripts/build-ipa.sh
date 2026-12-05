#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then echo "Cần macOS + Xcode; trên Windows dùng GitHub Actions." >&2; exit 1; fi
python3 scripts/generate-project.py
mkdir -p .build dist
root="$PWD"
xcodebuild -version
plutil -lint App/Info.plist Widgets/Info.plist Configuration/App.entitlements Configuration/Widget.entitlements LUMIStudy.xcodeproj/project.pbxproj
xcodebuild -project LUMIStudy.xcodeproj -scheme LUMIStudy -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath .build/Device \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' ARCHS=arm64 ONLY_ACTIVE_ARCH=NO build > .build/device-build.log 2>&1 || { tail -150 .build/device-build.log; exit 1; }
stage="$(mktemp -d "$PWD/.build/package.XXXXXX")"
mkdir -p "$stage/Payload"
ditto .build/Device/Build/Products/Release-iphoneos/LUMIStudy.app "$stage/Payload/LUMIStudy.app"
app="$stage/Payload/LUMIStudy.app"
codesign --force --sign - --entitlements Configuration/Widget.entitlements "$app/PlugIns/LUMIWidgets.appex"
codesign --force --sign - --entitlements Configuration/App.entitlements "$app"
codesign --verify --deep --strict "$app"
codesign -d --entitlements :- "$app" > .build/app-entitlements.plist 2>/dev/null
codesign -d --entitlements :- "$app/PlugIns/LUMIWidgets.appex" > .build/widget-entitlements.plist 2>/dev/null
(
  cd "$stage"
  ditto -c -k --keepParent Payload "$root/dist/LUMIStudy-TrollStore.ipa"
)
python3 scripts/verify-ipa.py dist/LUMIStudy-TrollStore.ipa
shasum -a 256 dist/LUMIStudy-TrollStore.ipa | tee dist/SHA256.txt
echo 'BUILD SUCCEEDED · ad-hoc signed IPA with separate app/widget entitlements. TrollStore device install still requires verification.'
