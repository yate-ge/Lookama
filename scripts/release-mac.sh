#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

notarize=1
for argument in "$@"; do
    case "$argument" in
        --skip-notarize) notarize=0 ;;
        *) printf 'Unknown option: %s\n' "$argument" >&2; exit 2 ;;
    esac
done

identity="${WATCHU_SIGNING_IDENTITY:-}"
if [[ "$identity" != "Developer ID Application:"* ]]; then
    printf 'Set WATCHU_SIGNING_IDENTITY to a "Developer ID Application: ..." certificate name.\n' >&2
    printf 'Installed signing certificates:\n' >&2
    security find-identity -v -p codesigning >&2 || true
    exit 1
fi
if ! security find-identity -v -p codesigning | grep -qF "\"$identity\""; then
    printf 'Certificate not found in the keychain: %s\n' "$identity" >&2
    exit 1
fi
profile="${WATCHU_NOTARY_PROFILE:-}"
if [ "$notarize" = 1 ] && [ -z "$profile" ]; then
    printf 'Set WATCHU_NOTARY_PROFILE to a profile saved with "xcrun notarytool store-credentials".\n' >&2
    exit 1
fi

command -v dmgbuild >/dev/null || { printf 'Install scripts/dmg/requirements.txt before building a release.\n' >&2; exit 1; }
release_dir="$PWD/dist/release"
WATCHU_DIST_DIR="$release_dir" WATCHU_HARDENED_RUNTIME=1 ./scripts/build-app.sh release
app="$release_dir/Lookama.app"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist")"

sparkle="$app/Contents/Frameworks/Sparkle.framework"
for code in "$app" "$app/Contents/PlugIns/Lookama.saver" "$sparkle" "$sparkle/Versions/B/Autoupdate" "$sparkle/Versions/B/Updater.app"; do
    details="$(codesign --display --verbose=4 "$code" 2>&1)"
    grep -q 'flags=.*runtime' <<<"$details" || { printf 'No hardened runtime: %s\n' "$code" >&2; exit 1; }
    grep -q '^Timestamp=' <<<"$details" || { printf 'No secure timestamp: %s\n' "$code" >&2; exit 1; }
done
codesign --display --entitlements - --xml "$app" 2>/dev/null | grep -q 'com.apple.security.device.camera' \
    || { printf 'The camera entitlement is missing; the camera would not open under the hardened runtime.\n' >&2; exit 1; }

submit() {
    local args=(--keychain-profile "$profile" --wait --timeout 30m)
    if [[ -n "${WATCHU_NOTARY_KEYCHAIN:-}" ]]; then
        args+=(--keychain "$WATCHU_NOTARY_KEYCHAIN")
    fi
    xcrun notarytool submit "$1" "${args[@]}"
}

scratch="$(mktemp -d "$release_dir/.release.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

if [ "$notarize" = 1 ]; then
    ditto -c -k --keepParent "$app" "$scratch/Lookama.zip"
    submit "$scratch/Lookama.zip"
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
fi

dmg="$release_dir/Lookama-$version-$build.dmg"
rm -f "$dmg"
dmgbuild -s scripts/dmg/settings.py -D "app=$app" Lookama "$dmg"
./scripts/dmg/verify.sh "$dmg"
codesign --force --sign "$identity" --timestamp "$dmg"

if [ "$notarize" = 1 ]; then
    submit "$dmg"
    xcrun stapler staple "$dmg"
    xcrun stapler validate "$dmg"
    spctl --assess --type open --context context:primary-signature --verbose "$dmg"
    spctl --assess --type execute --verbose "$app"
else
    printf 'Skipped notarization: Gatekeeper will block this DMG on other Macs.\n' >&2
fi
printf 'Release %s (%s): %s\n' "$version" "$build" "$dmg"
