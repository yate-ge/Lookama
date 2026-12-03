# Lookama

[English](README.en.md)

Lookama 是一只会回望你的数字宠物。在 Mac 上移动鼠标，或在 iPhone、iPad 上滑动手指，它的目光会跟过去。开启摄像头互动后，你来到屏幕前，它会抬眼看你。等你安静下来，它也会四处张望，偶尔再看你一眼。

[![Lookama（访问官网）](assets/homepage.png)](https://lookama.yate.fun/zh/)

[官网](https://lookama.yate.fun/zh/) · [下载 Mac 版](https://github.com/yate-ge/Lookama/releases/latest)

[![Mac 最新版本](https://img.shields.io/github/v/release/yate-ge/Lookama?label=Mac%20%E6%9C%80%E6%96%B0%E7%89%88%E6%9C%AC)](https://github.com/yate-ge/Lookama/releases/latest)
[![许可证 MIT](https://img.shields.io/badge/%E8%AE%B8%E5%8F%AF%E8%AF%81-MIT-blue)](LICENSE)

## 它怎么看你

![Lookama 的目光从左到右跟随鼠标，随后抬眼看向人脸的位置](assets/gaze-demo.gif)

前半段是鼠标移动，后半段演示开启摄像头互动后，有人出现在屏幕前时的回应。动画由 Lookama 的原生互动和绘制代码生成，人脸位置使用模拟输入，未录制摄像头画面。

不开摄像头也能玩。点一下，它会回应；反复逗它，它有时会不耐烦地转开。开启摄像头互动后，Lookama 只在设备上检测人脸和手的位置，摄像头画面不会录制、保存或上传。见[隐私政策](https://lookama.yate.fun/zh/privacy/)。

这只互动桌宠可以是精灵、一双眼睛，或从屏幕底边探头的玩偶。Mac 上可以在实时预览里用鼠标逗它，也可以把它设为系统屏保。iPhone 和 iPad 上，打开 App 放在桌边就能常亮陪伴；打开时间显示，它也可以当桌面时钟。

<p align="center">
  <a href="assets/sprite.png"><img src="assets/sprite.png" width="32%" alt="蓝色精灵与时钟"></a>
  <a href="assets/donut.png"><img src="assets/donut.png" width="32%" alt="甜甜圈"></a>
  <a href="assets/figure.png"><img src="assets/figure.png" width="32%" alt="黄色玩偶与时钟"></a>
</p>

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

## 发布 Mac 版

发布工作流使用 GitHub Actions 环境 `mac-release`。首次发布前，限制能发布的标签及其创建权限，并在该环境设置以下 secrets。

| Secret | 内容 |
| --- | --- |
| `MAC_CERTIFICATE_BASE64` | 含私钥的 Developer ID Application 证书（.p12 文件的 Base64） |
| `MAC_CERTIFICATE_PASSWORD` | 导出 .p12 时设置的密码 |
| `MAC_NOTARY_APPLE_ID` | 公证使用的 Apple 账户登录邮箱 |
| `MAC_NOTARY_TEAM_ID` | Developer ID 签名证书所属的 Apple 开发者 Team ID |
| `MAC_NOTARY_APP_PASSWORD` | 为 Lookama 公证生成的 Apple 专用密码 |

将 `scripts/Info.plist` 和 `scripts/ScreenSaver-Info.plist` 的 `CFBundleShortVersionString` 更新为同一个三段版本号并提交。为这个提交创建并推送对应的 `v主版本.次版本.补丁版本` 标签。工作流测试通过后，调用 `scripts/release-mac.sh` 签名、公证并检查 App 和 DMG，再将 DMG 附到该标签的 GitHub Release。缺少凭据或检查失败时不会发布。

本地运行发布脚本前，在 Python 3.13 虚拟环境中安装打包工具。

```sh
python -m pip install --require-hashes --only-binary=:all: -r scripts/dmg/requirements.txt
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
