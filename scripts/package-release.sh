#!/usr/bin/env bash
# Builds a Release copy of MarkStick and packages it for GitHub Releases.
# Output: dist/MarkStick-<version>.dmg, dist/MarkStick-<version>.zip, dist/SHA256SUMS.txt
#
# Usage: scripts/package-release.sh
# The version comes from MARKETING_VERSION in project.yml.

set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(sed -nE 's/^[[:space:]]*MARKETING_VERSION:[[:space:]]*"?([^"]+)"?[[:space:]]*$/\1/p' project.yml | head -1)
if [[ -z "$VERSION" ]]; then
  echo "error: MARKETING_VERSION not found in project.yml" >&2
  exit 1
fi
APP=build/Build/Products/Release/MarkStick.app

echo "==> Generating Xcode project"
xcodegen generate --quiet

echo "==> Building MarkStick $VERSION (Release, universal)"
xcodebuild -quiet -project MarkStick.xcodeproj -scheme MarkStick -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build ONLY_ACTIVE_ARCH=NO clean build

codesign --verify --deep --strict "$APP"
echo "    architectures: $(lipo -archs "$APP/Contents/MacOS/MarkStick")"

echo "==> Packaging"
rm -rf dist
mkdir -p dist/dmg
ditto -c -k --keepParent "$APP" "dist/MarkStick-$VERSION.zip"
ditto "$APP" dist/dmg/MarkStick.app
ln -s /Applications dist/dmg/Applications
hdiutil create -quiet -volname "MarkStick $VERSION" -srcfolder dist/dmg -ov -format UDZO \
  "dist/MarkStick-$VERSION.dmg"
rm -rf dist/dmg
(cd dist && shasum -a 256 "MarkStick-$VERSION.dmg" "MarkStick-$VERSION.zip" > SHA256SUMS.txt)

echo "==> Done"
ls -lh dist
