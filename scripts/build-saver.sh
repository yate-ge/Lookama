#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
destination="${1:?Pass the destination .saver path}"
source scripts/signing-identity.sh
minimum_version="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' scripts/ScreenSaver-Info.plist)"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
mkdir -p "$PWD/dist" "$destination/Contents/MacOS" "$destination/Contents/Resources"
sources=()
while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    sources+=("$line")
done < scripts/saver-sources.txt
xcrun swiftc -sdk "$sdk" -target "arm64-apple-macosx$minimum_version" \
    -module-name WatchUSaver -O -parse-as-library \
    -Xlinker -bundle -framework ScreenSaver \
    "${sources[@]}" -o "$destination/Contents/MacOS/WatchUSaver"
cp scripts/ScreenSaver-Info.plist "$destination/Contents/Info.plist"
build_number="${WATCHU_BUILD_NUMBER:-$(( $(git rev-list --count HEAD 2>/dev/null || echo 1) + 300 ))}"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build_number" "$destination/Contents/Info.plist"
cp -R Sources/WatchU/Resources/Avatars "$destination/Contents/Resources/"
cp ThirdParty/Bloub/LICENSE "$destination/Contents/Resources/Bloub-LICENSE.txt"
cp scripts/ScreenSaver-PrivacyInfo.xcprivacy "$destination/Contents/Resources/PrivacyInfo.xcprivacy"
saver_signing=(--force --sign "$signing_identity")
if [ "${WATCHU_HARDENED_RUNTIME:-0}" = 1 ]; then
    saver_signing+=(--options runtime --timestamp)
fi
codesign "${saver_signing[@]}" "$destination"
codesign --verify --strict "$destination"
