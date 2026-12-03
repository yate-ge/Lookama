#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/signing-identity.sh
if [ "$signing_identity" = '-' ]; then
    printf 'Persistent signing smoke check requires a certificate.\n' >&2
    exit 1
fi
umask 077
scratch="$(mktemp -d "${TMPDIR:-/tmp}/watchu-signing-check.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
for version in 1 2; do
    printf 'int main(void) { return %s; }\n' "$version" > "$scratch/$version.c"
    xcrun clang "$scratch/$version.c" -o "$scratch/build-$version"
    codesign --force --sign "$signing_identity" --identifier studio.watchu.signing-check "$scratch/build-$version"
done
python3 scripts/verify-signing-continuity.py "$scratch/build-1" "$scratch/build-2"
cp "$scratch/build-2" "$scratch/impostor"
codesign --force --sign - --identifier studio.watchu.signing-check "$scratch/impostor"
python3 - "$scratch" <<'PY'
import pathlib
import re
import runpy
import subprocess
import sys
continuity = runpy.run_path('scripts/verify-signing-continuity.py')
root = pathlib.Path(sys.argv[1])
def cdhash(name):
    result = subprocess.run(['codesign', '-dvvv', str(root / name)], capture_output=True, text=True, check=True)
    return re.search(r'^CDHash=(.+)$', result.stderr, re.MULTILINE).group(1)
assert cdhash('build-1') != cdhash('build-2'), 'Expected different code hashes'
requirement = continuity['requirement'](str(root / 'build-1'))
result = subprocess.run(['codesign', '--verify', '-R', '=' + requirement, str(root / 'impostor')], capture_output=True)
assert result.returncode != 0, 'Ad-hoc impersonation must not satisfy the pinned signer'
print('Different binaries share one signing identity; an ad-hoc impostor is rejected.')
PY
