#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
saver="${1:-$PWD/dist/Lookama.app/Contents/PlugIns/Lookama.saver}"
codesign --verify --strict "$saver"
mkdir -p "$PWD/dist"
scratch="$(mktemp -d "$PWD/dist/.saver-smoke.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
ditto "$saver" "$scratch/Lookama.saver"
mkdir -m 700 "$scratch/.studio.watchu.mac.saver"
xcrun swiftc -parse-as-library scripts/system-saver-smoke.swift -framework ScreenSaver -o "$scratch/smoke"
for appearance in sprite two-eyes; do
    case "$appearance" in
        sprite) settings='"accessories": ["glasses", "bowTie", "hat"], "scale": 0.9' ;;
        two-eyes) settings='"type": "two-eyes", "eyeSize": 1.4' ;;
    esac
    cat > "$scratch/.studio.watchu.mac.saver/appearance.json" <<JSON
{
  "manifest": {
    "schemaVersion": 1,
    "id": "probe",
    "name": "Screen Saver Probe",
    "bodyShape": "triangle",
    "bodyColor": "#FF5500",
    "eyeColor": "#FFFFFF",
    "backgroundColor": "#24579A",
    "restExpression": "neutre",
    $settings
  },
  "layouts": {}
}
JSON
    "$scratch/smoke" "$scratch/Lookama.saver" "$appearance"
done
