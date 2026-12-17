# Third-party notices

Lookama's Sprite uses a native Swift / Core Graphics port of selected parts of the **Bloub animation engine** by **Jérémy Perret**.

- Repository: https://github.com/jeremy-prt/bloub
- Pinned source commit: `b4bb3c1b5f93c7b87a2e8d620f667c4093d97749`
- License: MIT; the complete copyright and permission notice is in `ThirdParty/Bloub/LICENSE` and in `Bloub-LICENSE.txt` among the app's resources, on Mac and on iPhone and iPad.
- Reference source: `ThirdParty/Bloub/src/bot/`, including the original tests. This TypeScript source is retained for development and attribution; it is not executed by the app.
- Native port: `Sources/WatchU/NativeBloubEngine.swift`, `Sources/WatchU/NativeBloubGeometry.swift`, and `Sources/WatchU/NativeBloubEyeFit.swift`.
- Native renderer: `Sources/WatchU/EyeView.swift`, using Core Graphics paths and clipping with CADisplayLink scheduling.

The native port derives measured body profiles, eye geometry, spherical eye projection, expression and shape morphing, and natural gaze/blink behavior from Bloub. Lookama implements the `idle` and `wide` states, all 16 rest expressions, and 8 body shapes needed by this product. Other upstream states and task decorations are outside this port's scope. Mouse and camera positions drive the native gaze input; Core Graphics draws the character without WebView, SVG DOM, or a JavaScript runtime.

The upstream 900-second blink schedule is repeated for long-running sessions, so blinking continues after 15 minutes. The native port also adapts rendering, input, display timing, and application lifecycle to macOS. Node.js tooling is used only for development reference tests and geometry generation. Source provenance and changes are recorded in `ThirdParty/Bloub/UPSTREAM.json`.

## Sparkle

The Mac app uses **Sparkle** to check for, download, and install updates.

- Repository: https://github.com/sparkle-project/Sparkle
- Version: 2.11.0, added through Swift Package Manager
- License: MIT, with notices for the code Sparkle includes; the complete text is in `Sparkle-LICENSE.txt` among the Mac app's resources.

## Windows preview

The Windows app bundles the Latin variable font from [Nunito](https://github.com/googlefonts/nunito) via Fontsource. Copyright 2014 The Nunito Project Authors. The SIL Open Font License 1.1 is included in `dist/Nunito-LICENSE.txt`.

The Windows controls use [Phosphor Icons](https://github.com/phosphor-icons/core). Copyright 2023 Phosphor Icons. The MIT license is included in `dist/Phosphor-LICENSE.txt`.
