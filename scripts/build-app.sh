#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
configuration="${1:-release}"
source scripts/signing-identity.sh
output_dir="${WATCHU_DIST_DIR:-$PWD/dist}"
app_signing=(--force --sign "$signing_identity")
nested_signing=(--force --sign "$signing_identity")
if [ "${WATCHU_HARDENED_RUNTIME:-0}" = 1 ]; then
    app_signing+=(--options runtime --timestamp --entitlements scripts/WatchU.entitlements)
    nested_signing+=(--options runtime --timestamp)
fi
export WATCHU_BUILD_NUMBER="${WATCHU_BUILD_NUMBER:-$(( $(git rev-list --count HEAD 2>/dev/null || echo 1) + 300 ))}"
sdk_version="$(xcrun --sdk macosx --show-sdk-version)"
minimum_version="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' scripts/Info.plist)"
swift build -c "$configuration" \
    -Xlinker -platform_version -Xlinker macos \
    -Xlinker "$minimum_version" -Xlinker "$sdk_version"
binary_dir="$(swift build -c "$configuration" --show-bin-path)"
linked_sdk="$(xcrun vtool -show-build "$binary_dir/WatchU" | awk '$1 == "sdk" { print $2; exit }')"
if [ "$linked_sdk" != "$sdk_version" ]; then
    printf 'SDK mismatch: linked %s, expected %s\n' "$linked_sdk" "$sdk_version" >&2
    exit 1
fi
mkdir -p "$PWD/dist"
staging_dir="$(mktemp -d "$PWD/dist/.watchu-build.XXXXXX")"
trap 'rm -rf "$staging_dir"' EXIT
app_dir="$staging_dir/Lookama.app"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp "$binary_dir/WatchU" "$app_dir/Contents/MacOS/WatchU"
sparkle="$app_dir/Contents/Frameworks/Sparkle.framework"
mkdir -p "$app_dir/Contents/Frameworks"
ditto "$binary_dir/Sparkle.framework" "$sparkle"
for part in XPCServices Headers PrivateHeaders Modules; do
    rm -rf "${sparkle:?}/$part" "${sparkle:?}/Versions/B/$part"
done
install_name_tool -add_rpath @executable_path/../Frameworks "$app_dir/Contents/MacOS/WatchU"
cp scripts/Info.plist "$app_dir/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $WATCHU_BUILD_NUMBER" "$app_dir/Contents/Info.plist"
cp -R Sources/WatchU/Resources/Avatars "$app_dir/Contents/Resources/"
test -f "$app_dir/Contents/Resources/Avatars/default/manifest.json"
for language in en zh-Hans; do
    cp -R "Sources/WatchU/Resources/$language.lproj" "$app_dir/Contents/Resources/"
done
cp LICENSE THIRD_PARTY_NOTICES.md "$app_dir/Contents/Resources/"
cp scripts/PrivacyInfo.xcprivacy "$app_dir/Contents/Resources/PrivacyInfo.xcprivacy"
cp scripts/AppIcon.icns "$app_dir/Contents/Resources/AppIcon.icns"
cp ThirdParty/Bloub/LICENSE "$app_dir/Contents/Resources/Bloub-LICENSE.txt"
cp .build/artifacts/sparkle/Sparkle/LICENSE "$app_dir/Contents/Resources/Sparkle-LICENSE.txt"
./scripts/build-saver.sh "$app_dir/Contents/PlugIns/Lookama.saver"
codesign "${nested_signing[@]}" "$sparkle/Versions/B/Autoupdate"
codesign "${nested_signing[@]}" "$sparkle/Versions/B/Updater.app"
codesign "${nested_signing[@]}" "$sparkle"
codesign "${app_signing[@]}" "$app_dir"
codesign --verify --deep --strict "$app_dir"
mkdir -p "$output_dir"
if [ -d "$output_dir/Lookama.app" ]; then
    if [ "$signing_identity" != '-' ]; then
        python3 scripts/verify-signing-continuity.py "$output_dir/Lookama.app" "$app_dir" --allow-adhoc-migration
    fi
    previous_dir="$(mktemp -d "${TMPDIR:-/tmp}/watchu-previous.XXXXXX")"
    mv "$output_dir/Lookama.app" "$previous_dir/Lookama.app"
fi
mv "$app_dir" "$output_dir/Lookama.app"
printf 'Built %s\n' "$output_dir/Lookama.app"
