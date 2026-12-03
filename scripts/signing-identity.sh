#!/bin/bash
watchu_signing_config="${WATCHU_SIGNING_CONFIG:-$HOME/Library/Application Support/WatchU/DevelopmentSigning/identity.sha1}"
if [ -n "${WATCHU_SIGNING_IDENTITY:-}" ]; then
    signing_identity="$WATCHU_SIGNING_IDENTITY"
elif [ -f "$watchu_signing_config" ]; then
    signing_identity="$(cat "$watchu_signing_config")"
    if ! [[ "$signing_identity" =~ ^[[:xdigit:]]{40}$ ]]; then
        printf 'Invalid signing fingerprint in %s\n' "$watchu_signing_config" >&2
        exit 1
    fi
else
    printf 'No persistent signing identity configured. Run ./scripts/setup-signing.py first.\n' >&2
    printf 'For a disposable unsigned-identity build only, explicitly set WATCHU_SIGNING_IDENTITY=-.\n' >&2
    exit 1
fi
if [ "$signing_identity" = '-' ]; then
    printf 'Warning: explicit ad-hoc signing; privacy permissions will not survive code changes.\n' >&2
fi
export WATCHU_SIGNING_IDENTITY="$signing_identity"
