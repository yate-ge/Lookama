#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:?Pass the released Lookama.app}"
dmg="${2:?Pass the signed DMG}"
url="${3:?Pass the DMG download URL}"
output="${4:?Pass the appcast path}"

tool=.build/artifacts/sparkle/Sparkle/bin/sign_update
[ -x "$tool" ] || swift package resolve >/dev/null
plist="$app/Contents/Info.plist"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")"
build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")"
minimum="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$plist")"
[[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ && "$build" =~ ^[0-9]+$ && "$minimum" =~ ^[0-9]+(\.[0-9]+)*$ ]] \
    || { printf 'Unexpected version values: %s %s %s\n' "$version" "$build" "$minimum" >&2; exit 1; }
[[ "$url" =~ ^https?://[A-Za-z0-9./:_-]+$ ]] || { printf 'Unexpected download URL: %s\n' "$url" >&2; exit 1; }

if [ -n "${SPARKLE_PRIVATE_KEY:-}" ]; then
    signature="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$tool" --ed-key-file - -p "$dmg")"
else
    signature="$("$tool" --account "${SPARKLE_KEY_ACCOUNT:-lookama}" -p "$dmg")"
fi
[[ "$signature" =~ ^[A-Za-z0-9+/=]+$ ]] || { printf 'Could not sign %s\n' "$dmg" >&2; exit 1; }
length="$(stat -f%z "$dmg")"
published="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"

cat > "$output" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Lookama</title>
    <item>
      <title>$version</title>
      <pubDate>$published</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$minimum</sparkle:minimumSystemVersion>
      <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>
      <enclosure url="$url" length="$length" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
XML
xmllint --noout "$output"
printf 'Appcast for %s (%s): %s\n' "$version" "$build" "$output"
