#!/bin/bash
set -euo pipefail
volume="$(mktemp -d "${TMPDIR:-/tmp}/lookama-dmg.XXXXXX")"
mounted=0
cleanup() {
    if [ "$mounted" = 1 ]; then
        hdiutil detach "$volume" >/dev/null || hdiutil detach -force "$volume" >/dev/null || return 1
    fi
    rmdir "$volume"
}
trap cleanup EXIT
hdiutil attach "${1:?Pass a DMG path}" -readonly -nobrowse -noautoopen -mountpoint "$volume" >/dev/null
mounted=1
test -s "$volume/.DS_Store"
test -s "$volume/.background.tiff"
test "$(readlink "$volume/Applications")" = /Applications
codesign --verify --deep --strict "$volume/Lookama.app"
cleanup
trap - EXIT
