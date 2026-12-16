# Lookama

[Windows development preview and build instructions](windows/README.md)

[简体中文](README.md)

Lookama is a digital pet that looks back at you on Mac, iPhone, and iPad.

[![Lookama (visit website)](assets/homepage.png)](https://lookama.yate.fun/en/)

[Website](https://lookama.yate.fun/en/) · [Download for Mac](https://github.com/yate-ge/Lookama/releases/latest)

[![Mac release](https://img.shields.io/github/v/release/yate-ge/Lookama?label=Mac%20release)](https://github.com/yate-ge/Lookama/releases/latest)
[![License MIT](https://img.shields.io/badge/License-MIT-blue)](LICENSE)

## How to interact

Move your pointer or slide your finger across the screen and your pet looks that way. Give it a tap and it squints. Keep teasing it and it gets grumpy. With camera interaction on, it looks up when you come into view.

<p align="center">
  <a href="assets/sprite.webp"><img src="assets/sprite.webp" width="32%" alt="Blueberry follows the pointer, then squints and shows a heart when tapped"></a>
  <a href="assets/donut.webp"><img src="assets/donut.webp" width="32%" alt="Donut gets tapped over and over, going from hearts to bored to angry"></a>
  <a href="assets/figure.webp"><img src="assets/figure.webp" width="32%" alt="Mango watches the pointer, then looks up wide-eyed when someone arrives"></a>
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

## What's here

| Path | Contents |
| --- | --- |
| `Sources/WatchU` | The Mac app, plus the characters, expressions, and interaction shared with iPhone and iPad |
| `Sources/WatchUSaver` | The system screen saver |
| `Tests` | Tests |
| `scripts` | Building and releasing |
| `website` | The website |
| `ThirdParty` | Third-party reference code |

## License

The code is under the [MIT License](LICENSE). Some of the Sprite's shapes and animation algorithms are ported from [Bloub](https://github.com/jeremy-prt/bloub) (MIT). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
