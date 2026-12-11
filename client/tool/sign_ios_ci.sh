#!/usr/bin/env bash
# Signed device-only export on a macOS CI runner. Never echo credentials.
set -euo pipefail

method="${IOS_EXPORT_METHOD:-release-testing}"
case "$method" in
  release-testing|app-store-connect) ;;
  *) echo 'READING_RE_IOS_EXPORT_METHOD must be release-testing or app-store-connect.' >&2; exit 1 ;;
esac

if [ -z "${IOS_CERTIFICATE_BASE64:-}" ] ||
   [ -z "${IOS_CERTIFICATE_PASSWORD:-}" ] ||
   [ -z "${IOS_PROVISIONING_PROFILE_BASE64:-}" ] ||
   ! [[ "${IOS_TEAM_ID:-}" =~ ^[A-Z0-9]{10}$ ]]; then
  echo 'Signed iOS builds require the distribution certificate, password, provisioning profile and Apple Team ID.' >&2
  exit 1
fi

umask 077
work=$(mktemp -d "${RUNNER_TEMP:?}/reading-re-ios.XXXXXX")
keychain="$work/reading-re-signing.keychain-db"
keychain_password=$(openssl rand -hex 24)
project=client/apps/reader_app/ios/Runner.xcodeproj
bundle_id='io.legado.readerApp'
profile_locations=()
previous_keychains=()
while IFS= read -r path; do
  path=$(printf '%s\n' "$path" | sed 's/^[[:space:]]*"//;s/"[[:space:]]*$//')
  if [ -n "$path" ]; then previous_keychains+=("$path"); fi
done < <(security list-keychains -d user)

cleanup() {
  if [ -f "$work/project.pbxproj" ]; then
    cp "$work/project.pbxproj" "$project/project.pbxproj" || true
  fi
  for file in "${profile_locations[@]+"${profile_locations[@]}"}"; do
    rm -f "$file"
  done
  if [ "${#previous_keychains[@]}" -ne 0 ]; then
    security list-keychains -d user -s "${previous_keychains[@]}" >/dev/null 2>&1 || true
  fi
  security delete-keychain "$keychain" >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

printf '%s' "$IOS_CERTIFICATE_BASE64" | tr -d '\r\n' | openssl base64 -d -A > "$work/distribution.p12"
printf '%s' "$IOS_PROVISIONING_PROFILE_BASE64" | tr -d '\r\n' | openssl base64 -d -A > "$work/distribution.mobileprovision"
unset IOS_CERTIFICATE_BASE64 IOS_PROVISIONING_PROFILE_BASE64
test -s "$work/distribution.p12"
test -s "$work/distribution.mobileprovision"

security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 14400 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
security import "$work/distribution.p12" -k "$keychain" -f pkcs12 \
  -P "$IOS_CERTIFICATE_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security
unset IOS_CERTIFICATE_PASSWORD
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$keychain_password" "$keychain"
security list-keychains -d user -s "$keychain" "${previous_keychains[@]+"${previous_keychains[@]}"}"

signing_identity=$(security find-identity -v -p codesigning "$keychain" |
  awk '/Apple Distribution:|iPhone Distribution:/ { print $2 }')
if ! [[ "$signing_identity" =~ ^[0-9A-Fa-f]{40}$ ]]; then
  echo 'The PKCS#12 must contain exactly one valid Apple Distribution identity and private key.' >&2
  exit 1
fi
security cms -D -i "$work/distribution.mobileprovision" -o "$work/profile.plist"
profile_uuid=$(python3 - "$work/profile.plist" "$work/ExportOptions.plist" \
  "$IOS_TEAM_ID" "$bundle_id" "$method" "$signing_identity" <<'PY'
import datetime, hashlib, plistlib, re, sys

profile_path, options_path, team, bundle_id, method, cert_id = sys.argv[1:]
with open(profile_path, "rb") as stream:
    profile = plistlib.load(stream)
entitlements = profile.get("Entitlements", {})
if (team not in profile.get("TeamIdentifier", [])
        or entitlements.get("application-identifier") != f"{team}.{bundle_id}"
        or entitlements.get("com.apple.developer.team-identifier") != team):
    sys.exit("Provisioning profile does not match the configured team and bundle ID.")
if profile["ExpirationDate"].replace(tzinfo=datetime.timezone.utc) <= datetime.datetime.now(datetime.timezone.utc):
    sys.exit("The distribution provisioning profile has expired.")
if entitlements.get("get-task-allow") is True or profile.get("ProvisionsAllDevices"):
    sys.exit("A distribution profile, not a development or enterprise profile, is required.")
if bool(profile.get("ProvisionedDevices")) != (method == "release-testing"):
    sys.exit("release-testing needs an Ad Hoc profile with registered devices; app-store-connect needs an App Store profile.")
if cert_id.lower() not in {hashlib.sha1(cert).hexdigest() for cert in profile["DeveloperCertificates"]}:
    sys.exit("The imported distribution identity is not included in the provisioning profile.")
uuid = profile["UUID"]
if not re.fullmatch(r"[A-Fa-f0-9-]{36}", uuid):
    sys.exit("Invalid provisioning profile UUID.")
with open(options_path, "wb") as stream:
    plistlib.dump({
        "method": method,
        "destination": "export",
        "teamID": team,
        "signingStyle": "manual",
        "signingCertificate": cert_id,
        "provisioningProfiles": {bundle_id: uuid},
        "stripSwiftSymbols": True,
        "manageAppVersionAndBuildNumber": False,
    }, stream)
print(uuid)
PY
)

# Xcode 16+ uses the Developer/Xcode folder; older Xcode also looks in MobileDevice.
for directory in \
  "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" \
  "$HOME/Library/MobileDevice/Provisioning Profiles"; do
  mkdir -p "$directory"
  destination="$directory/$profile_uuid.mobileprovision"
  if [ -e "$destination" ]; then
    cmp -s "$work/distribution.mobileprovision" "$destination" || {
      echo 'A conflicting provisioning profile is already installed.' >&2; exit 1;
    }
  else
    cp "$work/distribution.mobileprovision" "$destination"
    profile_locations+=("$destination")
  fi
done

if ! ruby -rxcodeproj -e '' 2>/dev/null; then
  gem install xcodeproj -v 1.27.0 --no-document --user-install
fi
cp "$project/project.pbxproj" "$work/project.pbxproj"
ruby -rxcodeproj - "$project" "$IOS_TEAM_ID" "$profile_uuid" "$signing_identity" <<'RUBY'
project_path, team, uuid, cert_id = ARGV
project = Xcodeproj::Project.open(project_path)
runner = project.targets.find { |target| target.name == 'Runner' }
abort 'Runner target not found' unless runner
release = runner.build_configurations.find { |config| config.name == 'Release' }
abort 'Runner Release configuration not found' unless release
settings = release.build_settings
settings['DEVELOPMENT_TEAM'] = team
settings['CODE_SIGN_STYLE'] = 'Manual'
settings['CODE_SIGN_IDENTITY[sdk=iphoneos*]'] = cert_id
settings['PROVISIONING_PROFILE_SPECIFIER'] = uuid
settings['PROVISIONING_PROFILE'] = uuid
settings['ARCHS[sdk=iphoneos*]'] = 'arm64'
project.save
RUBY

export READING_RE_IOS_EXPORT_OPTIONS_PLIST="$work/ExportOptions.plist"
dart client/tool/release.dart build ipa "$BUILD_TAG"
shopt -s nullglob
ipas=(client/apps/reader_app/build/ios/ipa/*.ipa)
if [ "${#ipas[@]}" -ne 1 ]; then
  echo 'Expected exactly one signed IPA.' >&2
  exit 1
fi
mkdir "$work/ipa"
ditto -x -k "${ipas[0]}" "$work/ipa"
apps=("$work"/ipa/Payload/*.app)
test "${#apps[@]}" -eq 1
app="${apps[0]}"
codesign --verify --deep --strict "$app"
team=$(codesign -dv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')
test "$team" = "$IOS_TEAM_ID"
binary=$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$app/Info.plist")
test "$(lipo -archs "$app/$binary")" = arm64

python3 - "$app/Info.plist" "$RUNNER_TEMP/reading-re-version.json" "$bundle_id" <<'PY'
import json, plistlib, sys

app_path, metadata_path, bundle_id = sys.argv[1:]
with open(app_path, "rb") as stream:
    app = plistlib.load(stream)
with open(metadata_path, encoding="utf-8") as stream:
    metadata = json.load(stream)
if (
    app.get("CFBundleIdentifier") != bundle_id
    or app.get("CFBundleShortVersionString") != metadata["versionName"]
    or app.get("CFBundleVersion") != metadata["iosBuild"]
):
    sys.exit("IPA package or build version does not match the release tag.")
PY

cp "${ipas[0]}" "Reading-Re-$BUILD_TAG-ios-arm64.ipa"
