#!/bin/sh
# Builds Mindy in Release and zips the app for a GitHub release. Prints the archive's path
# and SHA-256, which the Homebrew cask needs.
set -eu
cd "$(dirname "$0")/.."

version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Mindy/Info.plist)
build=.build/release
archive="$build/Mindy-$version.zip"

xcodegen generate
xcodebuild -quiet -project Mindy.xcodeproj -scheme Mindy -configuration Release \
  -destination 'platform=macOS' -derivedDataPath "$build/xcode" build
rm -f "$archive"
ditto -c -k --sequesterRsrc --keepParent "$build/xcode/Build/Products/Release/Mindy.app" "$archive"
shasum -a 256 "$archive"
