#!/usr/bin/env bash
# Package a release-mode iPhone build for user-side signing.
set -euo pipefail

if [[ $# != 3 ]]; then
  echo 'Usage: package_unsigned_ios.sh <Runner.app> <version metadata JSON> <output.ipa>' >&2
  exit 64
fi

app=$1
metadata=$2
output=$3
plist="$app/Info.plist"
plist_value() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist"; }

test -s "$app/Runner"
test -s "$app/Frameworks/App.framework/App"
test -s "$app/Frameworks/Flutter.framework/Flutter"
test ! -e "$app/embedded.mobileprovision"
test ! -d "$app/_CodeSignature"
test "$(lipo -archs "$app/Runner")" = 'arm64'
test "$(lipo -archs "$app/Frameworks/App.framework/App")" = 'arm64'
test "$(lipo -archs "$app/Frameworks/Flutter.framework/Flutter")" = 'arm64'
test "$(plist_value CFBundleSupportedPlatforms:0)" = 'iPhoneOS'
test "$(plist_value CFBundleIdentifier)" = 'io.legado.readerApp'
test "$(plist_value CFBundleShortVersionString)" = "$(jq -er .versionName "$metadata")"
test "$(plist_value CFBundleVersion)" = "$(jq -er .iosBuild "$metadata")"

scratch=$(mktemp -d "${TMPDIR:-/tmp}/reading-re-ipa.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/Payload"
ditto "$app" "$scratch/Payload/Runner.app"
ditto -c -k --keepParent "$scratch/Payload" "$output"
test -s "$output"
unzip -tq "$output"
unzip -Z1 "$output" > "$scratch/entries.txt"
grep -Fxq 'Payload/Runner.app/Info.plist' "$scratch/entries.txt"
grep -Fxq 'Payload/Runner.app/Runner' "$scratch/entries.txt"
grep -Fxq 'Payload/Runner.app/Frameworks/App.framework/App' "$scratch/entries.txt"
