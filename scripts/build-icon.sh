#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/watchu-icon.XXXXXX")"
trap 'rm -rf "$work"' EXIT
WATCHU_ICON_DIR="$work" swift test --filter AppIconTests/testWriteArtwork
master="$work/AppIcon-1024.png"
test -f "$master"
iconset="$work/AppIcon.iconset"
mkdir "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$master" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$master" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o scripts/AppIcon.icns
printf 'Wrote %s\n' "$PWD/scripts/AppIcon.icns"
