#!/usr/bin/env python3
import os
from pathlib import Path
import re
import secrets
import subprocess
import tempfile

NAME = "WatchU Local Development"
CONFIG = Path(os.environ.get("WATCHU_SIGNING_CONFIG", str(
    Path.home() / "Library/Application Support/WatchU/DevelopmentSigning/identity.sha1")))


def run(*args, **kwargs):
    result = subprocess.run(args, text=True, **kwargs)
    if result.returncode:
        raise SystemExit(f"{Path(args[0]).name} failed (exit {result.returncode}). No signing config was replaced.")
    return result


def identities():
    output = run("/usr/bin/security", "find-identity", "-p", "codesigning", capture_output=True).stdout
    return set(re.findall(r'\b([A-Fa-f0-9]{40}) "' + re.escape(NAME) + r'"', output))


def main():
    os.umask(0o077)
    if CONFIG.exists():
        fingerprint = CONFIG.read_text().strip()
        if not re.fullmatch(r"[A-Fa-f0-9]{40}", fingerprint):
            raise SystemExit(f"Invalid fingerprint in {CONFIG}; refusing to replace the signing identity.")
    else:
        matches = identities()
        if len(matches) > 1:
            raise SystemExit("Multiple WatchU signing identities found; select a fingerprint explicitly instead of rotating the identity.")
        fingerprint = next(iter(matches), None)

    with tempfile.TemporaryDirectory(prefix="watchu-signing-") as directory:
        scratch = Path(directory)
        if fingerprint is None:
            keychain = run("/usr/bin/security", "default-keychain", "-d", "user",
                           capture_output=True).stdout.strip().strip('"')
            config = scratch / "certificate.cnf"
            config.write_text("""[req]
prompt = no
distinguished_name = subject
x509_extensions = extensions
[subject]
CN = WatchU Local Development
[extensions]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
subjectKeyIdentifier = hash
""")
            key = scratch / "private.pem"
            cert = scratch / "certificate.pem"
            run("/usr/bin/openssl", "req", "-new", "-x509", "-newkey", "rsa:3072",
                "-nodes", "-sha256", "-days", "3650", "-config", str(config),
                "-keyout", str(key), "-out", str(cert), stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL)
            password = secrets.token_urlsafe(32)
            password_file = scratch / "p12-password"
            password_file.write_text(password)
            archive = scratch / "identity.p12"
            run("/usr/bin/openssl", "pkcs12", "-export", "-inkey", str(key), "-in", str(cert),
                "-name", NAME, "-out", str(archive), "-passout", f"file:{password_file}")
            run("/usr/bin/security", "import", str(archive), "-k", keychain,
                "-P", password, "-T", "/usr/bin/codesign")
            output = run("/usr/bin/openssl", "x509", "-in", str(cert), "-noout",
                         "-fingerprint", "-sha1", capture_output=True).stdout
            fingerprint = output.strip().split("=", 1)[1].replace(":", "")

        source = scratch / "probe.c"
        source.write_text("int main(void) { return 0; }\n")
        probe = scratch / "probe"
        run("/usr/bin/xcrun", "clang", str(source), "-o", str(probe))
        run("/usr/bin/codesign", "--force", "--sign", fingerprint,
            "--identifier", "studio.watchu.signing-probe", str(probe))
        run("/usr/bin/codesign", "--verify", "--strict", str(probe))
        requirement = run("/usr/bin/codesign", "-d", "-r-", str(probe), capture_output=True)
        if "cdhash H" in requirement.stdout + requirement.stderr:
            raise SystemExit("The signing requirement still depends on this build's hash.")

    CONFIG.parent.mkdir(parents=True, exist_ok=True)
    temporary = CONFIG.with_suffix(".tmp")
    temporary.write_text(fingerprint + "\n")
    temporary.replace(CONFIG)
    print(f"Configured {NAME}: {fingerprint}")
    print(f"Public fingerprint: {CONFIG}")
    print("Private key: user keychain. No system trust settings changed.")


if __name__ == "__main__":
    main()
