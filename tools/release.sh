#!/bin/sh
# Builds Mindy in Release and zips the app for a GitHub release. Prints the archive's path
# and SHA-256, which the Homebrew cask needs.
set -eu
cd "$(dirname "$0")/.."

# The release is built from what is on disk, and its SHA-256 has to belong to a commit.
if [ -n "$(git status --porcelain)" ]; then
  echo "release.sh: commit or stash the changes first" >&2
  git status --short >&2
  exit 1
fi

version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Mindy/Info.plist)
build=.build/release
app="$build/xcode/Build/Products/Release/Mindy.app"
archive="$build/Mindy-$version.zip"

xcodegen generate
xcodebuild -quiet -project Mindy.xcodeproj -scheme Mindy -configuration Release \
  -destination 'platform=macOS' -derivedDataPath "$build/xcode" build

# Credits.html carries the license of every package Package.resolved pins but those in
# not_in_app: SwiftTerm pins them for its tools and for Linux, and the app links none of
# them (docs/plan.md, T24). This only checks that Credits.html names each package.
not_in_app="h swift-argument-parser swift-png"
packages=$(sed -n 's/.*"identity" *: *"\([^"]*\)".*/\1/p' MindyCore/Package.resolved)
[ -n "$packages" ] || {
  echo "release.sh: no packages found in MindyCore/Package.resolved" >&2
  exit 1
}
for package in $packages; do
  case " $not_in_app " in *" $package "*) continue ;; esac
  grep -qi "$package" "$app/Contents/Resources/Credits.html" || {
    echo "release.sh: Mindy/Credits.html does not name $package" >&2
    exit 1
  }
done

rm -f "$archive"
ditto -c -k --sequesterRsrc --keepParent "$app" "$archive"
shasum -a 256 "$archive"
