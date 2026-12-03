# Lookama

[简体中文](README.md)

Lookama is a digital pet that looks back at you. Move your pointer on Mac or slide your finger across an iPhone or iPad, and its eyes follow. With camera interaction on, it looks up when you come into view. When you settle down, it looks around, glancing back at you now and then.

[![Lookama (visit website)](assets/homepage.png)](https://lookama.yate.fun/en/)

[Website](https://lookama.yate.fun/en/) · [Download for Mac](https://github.com/yate-ge/Lookama/releases/latest)

[![Mac release](https://img.shields.io/github/v/release/yate-ge/Lookama?label=Mac%20release)](https://github.com/yate-ge/Lookama/releases/latest)
[![License MIT](https://img.shields.io/badge/License-MIT-blue)](LICENSE)

## How your pet looks back

![Lookama follows the pointer from left to right, then looks up toward a face](assets/gaze-demo.gif)

First the pet follows the pointer. Then it reacts as it would when someone comes into view with camera interaction on. The animation uses Lookama’s native interaction and rendering code with a simulated face position. No camera footage was recorded.

You can play without the camera. Tap your pet for a reaction, or tease it a few times and it may turn away. If you turn camera interaction on, Lookama detects faces and hands on your device. Camera frames are never recorded, saved, or uploaded. See the [privacy policy](https://lookama.yate.fun/en/privacy/).

Your desktop pet can be a sprite, a pair of eyes, or a figure peeking up from the bottom of the screen. On Mac, play with it in the live preview or use it as a system screen saver. On iPhone or iPad, leave the app open for company at your desk. Turn on the time display to use it as a desk clock.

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
