# Lookama

[简体中文](README.md)

Lookama is a lively screen companion for Mac, iPhone, and iPad. The on-screen character quietly watches and interacts with you.

[![Lookama (visit website)](assets/homepage.png)](https://lookama.yate.fun/)

[Website](https://lookama.yate.fun/) · [Download for Mac](https://github.com/yate-ge/Lookama/releases/latest) · App Store (iPhone & iPad)

[![Mac release](https://img.shields.io/github/v/release/yate-ge/Lookama?label=Mac%20release)](https://github.com/yate-ge/Lookama/releases/latest)
[![License MIT](https://img.shields.io/badge/License-MIT-blue)](LICENSE)

It senses you through screen interaction, desk vibrations on iPhone and iPad, and optional camera input, responding with its gaze and changing expressions. It might follow your cursor or finger, turn away annoyed when poked too often, or slowly nod off when things stay quiet. All sensing data, including camera frames, is processed on device and never saved or uploaded.

Switch between Sprite, Eyes, and Figure to design your own look. On Mac, Lookama can run as a macOS screen saver, and it also displays the time as a desk clock.

<p align="center">
  <a href="assets/sprite.png"><img src="assets/sprite.png" width="32%" alt="Blue sprite with clock"></a>
  <a href="assets/donut.png"><img src="assets/donut.png" width="32%" alt="Donut"></a>
  <a href="assets/figure.png"><img src="assets/figure.png" width="32%" alt="Yellow figure with clock"></a>
</p>

## Platforms

| | Mac | iPhone and iPad |
| --- | --- | --- |
| How you use it | System screen saver, full-screen preview, menu bar | Always-on full-screen companion for your desk |
| How it senses you | Pointer, optional camera | Touch, desk vibration, optional camera |
| Also | Remembers a layout for each display | Separate layouts for portrait and landscape, Home Screen and Lock Screen widgets, deep red in the dark |
| Source code | This repository, MIT License | Not public |

## Install on Mac

Download the DMG from [Releases](https://github.com/yate-ge/Lookama/releases) and drag Lookama to Applications. Requires macOS 14 or later on Apple silicon.

## Build for Mac

Requires Xcode 26 or later.

```sh
./scripts/setup-signing.py
./scripts/build-app.sh
open dist/Lookama.app
```

Run `setup-signing.py` once. It creates a local development certificate in your login keychain, so permissions such as camera access carry over between builds.

Run the tests:

```sh
swift test
```

## Release for Mac

Restrict who can create release tags, restrict deployment tags on the `mac-release` GitHub Actions environment, and configure its secrets before the first release.

| Secret | Value |
| --- | --- |
| `MAC_CERTIFICATE_BASE64` | Base64 of a Developer ID Application .p12 including its private key |
| `MAC_CERTIFICATE_PASSWORD` | Password used to export the .p12 |
| `MAC_NOTARY_APPLE_ID` | Sign-in email of the Apple Account used for notarization |
| `MAC_NOTARY_TEAM_ID` | Apple Developer Team ID of the signing certificate |
| `MAC_NOTARY_APP_PASSWORD` | Apple app-specific password generated for Lookama notarization |

Set `CFBundleShortVersionString` in both `scripts/Info.plist` and `scripts/ScreenSaver-Info.plist` to the same three-part version and commit. Create and push the matching `vMAJOR.MINOR.PATCH` tag on that commit. After the tests pass, the workflow runs `scripts/release-mac.sh` to sign, notarize, and verify the app and DMG, then attaches the DMG to a GitHub Release for that tag. Missing credentials or failed checks stop publication.

For local release builds, install the disk image tools in an active Python 3.13 virtual environment.

```sh
python -m pip install --require-hashes --only-binary=:all: -r scripts/dmg/requirements.txt
```

## What's here

| Path | Contents |
| --- | --- |
| `Sources/WatchU` | The Mac app, plus the characters, expressions, and interaction shared with iPhone and iPad |
| `Sources/WatchUSaver` | The system screen saver |
| `Tests` | Tests |
| `scripts` | Building and releasing |
| `website` | The website |
| `ThirdParty` | Third-party reference code |

`WatchU` is Lookama's former name and is still used in the code.

## License

The code is under the [MIT License](LICENSE). Some of the Sprite's shapes and animation algorithms are ported from [Bloub](https://github.com/jeremy-prt/bloub) (MIT). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
