#!/bin/bash
set -euo pipefail
: "${RUNNER_TEMP:?}" "${MAC_CERTIFICATE_BASE64:?}" "${MAC_CERTIFICATE_PASSWORD:?}"
: "${MAC_NOTARY_KEY_BASE64:?}" "${MAC_NOTARY_KEY_ID:?}" "${MAC_NOTARY_ISSUER_ID:?}"

original_umask="$(umask)"
umask 077
scratch="$(mktemp -d "$RUNNER_TEMP/lookama-sign.XXXXXX")"
keychain="$scratch/release.keychain-db"
original=()
while IFS= read -r entry; do
    entry="${entry#*\"}"
    original+=("${entry%\"*}")
done < <(security list-keychains -d user)
cleanup() {
    security list-keychains -d user -s "${original[@]}" || true
    security delete-keychain "$keychain" 2>/dev/null || true
    rm -rf "$scratch"
}
trap cleanup EXIT

password="$(openssl rand -hex 32)"
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 14400 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security list-keychains -d user -s "$keychain" "${original[@]}"
printf '%s' "$MAC_CERTIFICATE_BASE64" | base64 -D > "$scratch/cert.p12"
security import "$scratch/cert.p12" -f pkcs12 -k "$keychain" -P "$MAC_CERTIFICATE_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
identity="$(security find-identity -v -p codesigning "$keychain" | awk -F'"' '$2 ~ /^Developer ID Application:/ {print $2}')"
[[ -n "$identity" && "$identity" != *$'\n'* ]] || { echo 'Expected exactly one Developer ID Application identity'; exit 1; }

printf '%s' "$MAC_NOTARY_KEY_BASE64" | base64 -D > "$scratch/notary.p8"
export WATCHU_SIGNING_IDENTITY="$identity" WATCHU_NOTARY_PROFILE=lookama-release WATCHU_NOTARY_KEYCHAIN="$keychain"
xcrun notarytool store-credentials "$WATCHU_NOTARY_PROFILE" --key "$scratch/notary.p8" \
    --key-id "$MAC_NOTARY_KEY_ID" --issuer "$MAC_NOTARY_ISSUER_ID" --keychain "$keychain"
rm -f "$scratch/cert.p12" "$scratch/notary.p8"
unset MAC_CERTIFICATE_BASE64 MAC_CERTIFICATE_PASSWORD MAC_NOTARY_KEY_BASE64 MAC_NOTARY_KEY_ID MAC_NOTARY_ISSUER_ID
umask "$original_umask"
./scripts/release-mac.sh
