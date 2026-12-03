#!/usr/bin/env python3
from pathlib import Path
import re
import subprocess
import sys


def requirement(app):
    result = subprocess.run(["/usr/bin/codesign", "-d", "-r-", app],
                            text=True, capture_output=True, check=True)
    match = re.search(r"^(?:# )?designated => (.+)$", result.stdout, re.MULTILINE)
    if not match:
        raise SystemExit(f"No designated requirement found: {app}")
    return match.group(1)


def verify(old, new, allow_migration=False):
    old_req, new_req = requirement(old), requirement(new)
    if new_req.startswith("cdhash "):
        raise SystemExit("New build uses an ad-hoc identity; refusing to replace the app.")
    if old_req.startswith("cdhash ") and allow_migration:
        print("Migrating from ad-hoc to persistent signing. Authorize this identity once in System Settings.")
        return
    for app, expected in [(old, new_req), (new, old_req)]:
        result = subprocess.run(["/usr/bin/codesign", "--verify", "--strict", "-R", "=" + expected, app],
                                text=True, capture_output=True)
        if result.returncode:
            raise SystemExit(f"Signing continuity failed for {Path(app).name}: {result.stderr.strip()} Existing app preserved.")
    print("Signing continuity verified in both directions.")


if __name__ == "__main__":
    if len(sys.argv) not in (3, 4) or (len(sys.argv) == 4 and sys.argv[3] != "--allow-adhoc-migration"):
        raise SystemExit("Usage: verify-signing-continuity.py OLD_APP NEW_APP [--allow-adhoc-migration]")
    verify(sys.argv[1], sys.argv[2], len(sys.argv) == 4)
