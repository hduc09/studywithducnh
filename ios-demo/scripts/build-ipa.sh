#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]] || ! command -v xcodebuild >/dev/null; then
  echo "This build needs macOS with Xcode. On Windows, run the GitHub Actions workflow." >&2
  exit 1
fi

root="$PWD"
build_dir="$root/.build"
mkdir -p "$build_dir" "$root/dist"
xcodebuild -version
plutil -lint StudyNote/Info.plist StudyNote.xcodeproj/project.pbxproj
xcodebuild \
  -project StudyNote.xcodeproj \
  -scheme StudyNote \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$build_dir/DerivedData" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY='' \
  ARCHS=arm64 \
  ONLY_ACTIVE_ARCH=NO \
  build

package_dir="$(mktemp -d "$build_dir/package.XXXXXX")"
mkdir -p "$package_dir/Payload"
ditto "$build_dir/DerivedData/Build/Products/Release-iphoneos/StudyNote.app" \
  "$package_dir/Payload/StudyNote.app"
(
  cd "$package_dir"
  ditto -c -k --keepParent Payload "$root/dist/StudyNote-unsigned.ipa"
)
python3 scripts/verify-ipa.py dist/StudyNote-unsigned.ipa
shasum -a 256 dist/StudyNote-unsigned.ipa
echo "Created dist/StudyNote-unsigned.ipa. Sign it before installing on an iPhone."
