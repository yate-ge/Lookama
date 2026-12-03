# Lookama

[English](README.en.md)

Lookama 是一个有生命感的屏幕伙伴，提供 Mac、iPhone 与 iPad 端。屏幕里的形象会静静观察你，并与你互动。

[![Lookama 官网首页截图（访问官网）](assets/homepage.png)](https://lookama.yate.fun/)

[官网](https://lookama.yate.fun/) · [下载 Mac 版](https://github.com/yate-ge/Lookama/releases/latest) · App Store（iPhone 与 iPad）

[![Mac 最新版本](https://img.shields.io/github/v/release/yate-ge/Lookama?label=Mac%20%E6%9C%80%E6%96%B0%E7%89%88%E6%9C%AC)](https://github.com/yate-ge/Lookama/releases/latest)
[![Mac 源码 MIT](https://img.shields.io/badge/Mac%20%E6%BA%90%E7%A0%81-MIT-blue)](LICENSE)

它通过屏幕交互、桌面震动（iPhone 与 iPad）与可选的摄像头感知你，用视线和不同的表情回应，例如跟着光标或手指移动视线、反复打扰时生气避开，或是在长时间没有动静后渐渐犯困入睡等。包括摄像头画面在内，所有感知数据仅在本机处理，不保存也不上传。

你可以在精灵、眼睛和玩偶三种形象间切换，自由搭配与设计形象。Mac 端可以作为 macOS 系统屏保运行，也支持时间显示，可以作为桌面时钟使用。

## 各平台

| | Mac | iPhone 与 iPad |
| --- | --- | --- |
| 怎么用 | 系统屏保、全屏预览，常驻菜单栏 | 放在桌上，作为常亮的全屏伙伴 |
| 怎么感知你 | 鼠标、可选的摄像头 | 触屏、桌面震动、可选的摄像头 |
| 其他 | 每块显示器分别记住构图 | 横屏和竖屏分别构图，有主屏幕和锁屏小组件，暗处会变成深红色 |
| 源码 | 在本仓库，MIT 许可 | 不公开 |

## 安装 Mac 版

从 [Releases](https://github.com/yate-ge/Lookama/releases) 下载 DMG，把 Lookama 拖到「应用程序」。需要 macOS 14 或更高版本，只支持 Apple 芯片。

## 从源码构建 Mac 版

需要 Xcode 26 或更高版本。

```sh
./scripts/setup-signing.py
./scripts/build-app.sh
open dist/Lookama.app
```

`setup-signing.py` 只需在第一次运行。它在登录钥匙串里创建一个本机开发用的证书，这样重新构建后不用再次授予摄像头等权限。

测试：

```sh
swift test
```

## 仓库里有什么

| 位置 | 内容 |
| --- | --- |
| `Sources/WatchU` | Mac 应用，以及和 iPhone、iPad 版共用的形象、表情和互动 |
| `Sources/WatchUSaver` | 系统屏保 |
| `Tests` | 测试 |
| `scripts` | 构建和发布 |
| `website` | 官网 |
| `ThirdParty` | 第三方参考代码 |

`WatchU` 是 Lookama 的旧名，代码里仍在使用。

## 许可

代码使用 [MIT 许可](LICENSE)。精灵的部分形状和动画算法移植自 [Bloub](https://github.com/jeremy-prt/bloub)（MIT）。详见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
