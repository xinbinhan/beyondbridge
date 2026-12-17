<div align="center">

<img src="./tools/branding/app-icon.png" alt="Beyond Bridge Logo" width="88" />

# BB远控

**Beyond Bridge · 跨越距离的连接**

**P2P 跨平台远程桌面 · 支持串流 / RDP · 支持自建中继**

[![正式版下载](https://img.shields.io/badge/Download-最新正式版-blue?style=flat-square)](https://github.com/xinbinhan/beyondbridge/releases/tag/stable-downloads)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg?style=flat-square)](./LICENSE)
[![Platforms](https://img.shields.io/badge/Platform-Windows%20%7C%20macOS%20%7C%20Android%20%7C%20Linux%20Relay-black?style=flat-square)](#最新正式版按设备下载)

</div>



[内部标识改名与旧版升级迁移说明](docs/BRAND_MIGRATION.md)。

**BB远控** 是一套面向个人与自建节点场景的跨平台远程桌面方案，包含 **Windows 客户端/被控端**、**macOS 客户端/被控端**、**Android 客户端** 与 **Linux 中转服务端**。

---

<!-- BEGIN RELEASE CATALOG -->
### 最新正式版：按设备下载

各平台独立更新，版本号不必相同。下表只列已发布的正式安装包，不包含测试版。

| 平台 | 推荐版本 | 下载与版本说明 |
| --- | --- | --- |
| Android 手机 | **v0.2.26** | [ARM64 APK](https://github.com/xinbinhan/beyondbridge/releases/download/android-v0.2.26/beyondbridge-v0.2.26-android-arm64.apk) · [版本说明 / 对应源码](https://github.com/xinbinhan/beyondbridge/releases/tag/android-v0.2.26) |
| Mac | **v0.2.25** | [Apple 芯片 PKG](https://github.com/xinbinhan/beyondbridge/releases/download/darwin-v0.2.25/beyondbridge-v0.2.25-darwin-arm64.pkg) · [Intel PKG](https://github.com/xinbinhan/beyondbridge/releases/download/darwin-v0.2.25/beyondbridge-v0.2.25-darwin-amd64.pkg) · [版本说明 / 对应源码](https://github.com/xinbinhan/beyondbridge/releases/tag/darwin-v0.2.25) |
| Windows | **v0.2.24** | [x64 安装包](https://github.com/xinbinhan/beyondbridge/releases/download/v0.2.24/beyondbridge-v0.2.24-windows-amd64-setup.exe) · [ARM64 安装包](https://github.com/xinbinhan/beyondbridge/releases/download/v0.2.24/beyondbridge-v0.2.24-windows-arm64-setup.exe) · [版本说明 / 对应源码](https://github.com/xinbinhan/beyondbridge/releases/tag/v0.2.24) |
| Linux P2P / 中继 | **v0.2.24** | [x86_64 程序](https://github.com/xinbinhan/beyondbridge/releases/download/v0.2.24/beyondbridge-relay-v0.2.24-linux-amd64) · [ARM64 程序](https://github.com/xinbinhan/beyondbridge/releases/download/v0.2.24/beyondbridge-relay-v0.2.24-linux-arm64) · [版本说明 / 对应源码](https://github.com/xinbinhan/beyondbridge/releases/tag/v0.2.24) |

**最新稳定源码只看 [`main`](https://github.com/xinbinhan/beyondbridge/tree/main)**；安装包的精确源码请打开相应版本说明，选择该 Release 的标签。`VERSION` 是构建默认值，不代表所有平台的当前版本。

**CentOS 7.x x86_64 离线一键安装**：见[安装指南](https://github.com/xinbinhan/beyondbridge/blob/main/docs/INSTALL_RELAY_CENTOS7.md)。它与客户端独立发布，勿把普通 `install.sh` 源码当作包含程序的离线包。

[统一下载入口](https://github.com/xinbinhan/beyondbridge/releases/tag/stable-downloads) · [全部历史 / 测试版本](https://github.com/xinbinhan/beyondbridge/releases) · [分支与发布约定](https://github.com/xinbinhan/beyondbridge/blob/main/docs/RELEASES.md)
<!-- END RELEASE CATALOG -->

### 快速上手

1. **下载安装**：按上表选择自己的平台。Mac 推荐 PKG；手机使用 ARM64 APK。历史综合版中也有旧平台安装包，请勿只按 Release 日期选择。
2. **Windows 被控端**：在设置中配置房间密钥，添加自建节点并勾选挂载到“本机被控”，保存应用。仅局域网连接可不配置中转节点。
3. **Mac 被控端**：完成节点配置，并授予录屏、辅助功能等所需系统权限。
4. **控制端配对**：被控端点击“添加配对设备”，控制端选择“配对电脑”扫描二维码。公网配对时两端应选择同一节点。
5. **自建节点**：CentOS 7 参考[离线一键安装指南](./docs/INSTALL_RELAY_CENTOS7.md)，同时提供 P2P 打洞及中继；无需让服务器访问 GitHub。

---

### 核心功能

- **多平台支持**：提供安卓客户端、Windows 客户端/被控端、macOS 客户端/被控端、Linux 中转服务端。
- **双模式远控**：支持串流模式与RDP模式。
- **快捷配对**: 可通过二维码或者配对码一键完成配对。
- **全键盘按键拦截**: 安卓端与windows端均支持远控时接管所有快捷键，不会触发主控端快捷键。
- **安卓端沉浸式鼠标**: 安卓端连接物理鼠标远控时鼠标指针不会触发系统手势。
- **安卓端全屏触控板**: 简单好用的手势即可实现各种鼠标操作。
- **自动解锁与锁定**: 连接时可自动输入密码解锁windows（密码本地加密存储），断开连接时自动锁定windows。
- **隐私屏**: 远控时关闭被控端物理显示器。
- **无线副屏**: 安卓设备可以作为windows的扩展副屏使用。
- **悬浮小窗**: 安卓端可切换为小窗模式，支持屏幕边缘贴靠，双击缩放。
- **仅观看模式**: 开启后不响应操作，仅播放远控画面。
- **端口转发**: 支持双向端口转发映射。
- **文件传输**: 支持双向文件访问与传输。
...

---

### 安全性

- **SPAKE2 零知识配对**：通过「二维码」或「配对码」完成设备配对，自动交换强随机房间密钥并下发主机配置。
- **mTLS 双向证书指纹锁定**：主机与客户端各自持久化 TLS 身份证书，默认启用严格白名单模式，未绑定指纹的设备在 TLS 握手阶段直接拒绝。
- **服务端隐身防护**：中转服务端支持 HMAC-SHA256 鉴权、180 秒窗口防重放缓存与连续失败 IP 静默拉黑机制，防止未授权扫描与重放攻击。

<!--
📸 分端功能截图预留位（建议放到 docs/images/ 后取消注释）：

### 界面预览

| Windows 控制端 & 配对 | Android 移动端 & 设置 |
| :---: | :---: |
| <img src="./docs/images/windows-console.png" alt="Windows 控制台" width="420" /> | <img src="./docs/images/android-home.png" alt="Android 首页" width="240" /> |

| 远程直连 / 操控画面 | 无线副屏扩展 |
| :---: | :---: |
| <img src="./docs/images/remote-session.png" alt="远程桌面会话" width="420" /> | <img src="./docs/images/extend-display.png" alt="无线副屏" width="420" /> |
-->

---

### 架构概览

```mermaid
flowchart LR
  subgraph Client["控制端（Windows / Android）"]
    UI["安卓客户端"]
    Viewer-Windows["Windows 客户端"]
    Viewer-macOS["macOS 客户端"]
  end

  subgraph Net["中转服务端（UDP 双栈 + QUIC）"]
    Relay["Linux 中继与打洞服务\n(beyondbridge-relay)"]
  end

  subgraph Host["Windows/macOS 被控端"]
    Svc["beyondbridge-service\n(后台常驻服务)"]
    Streamer["beyondbridge-streamer\n(Windows/macOS 串流捕获)"]
    RDP["Windows RDP"]
  end

  Client <-->|"配对 / 中转"| Relay
  Relay <-->|"注册 / 中转"| Svc
  Client <-->|"打洞后 P2P 直连优先"| Svc
  Svc <--> Streamer
  Svc <--> RDP
```

---

### 仓库结构

```text
.
├── app/                              # Android 客户端源码
├── docs/                             # 项目 Logo 与文档展示图片资源
│   └── images/                       # README 横幅等静态图片资源
├── gradle/                           # Android Gradle 依赖目录与 Wrapper
│   └── wrapper/                      # Gradle Wrapper 启动脚本与配置
├── tools/
│   ├── build.ps1                     # 全平台统一构建脚本
│   ├── ci/                           # 发布清单生成、macOS 打包签名脚本与测试
│   ├── deploy/                       # Linux 中转服务一键部署脚本
│   ├── installer/                    # Windows Inno Setup 6 安装包脚本
│   ├── beyondbridge/                   # Windows / macOS Wails 桌面控制台与前后端资源
│   ├── beyondbridge-service/           # Go 核心隧道、打洞、中继、配对、副屏与 Android JNI
│   ├── beyondbridge-streamer/          # Windows C++ 串流捕获、编码、音频与输入注入服务端
│   ├── beyondbridge-streamer-macos/    # macOS Swift/ObjC 原生串流支持
│   │   ├── Sources/
│   │   │   ├── CBeyondBridgeMacVDD/           # macOS 虚拟显示器 Objective-C 桥接层
│   │   │   ├── BeyondBridgeStreamerCore/      # macOS 串流协议、键位映射与核心逻辑库
│   │   │   ├── beyondbridge-streamer/  # macOS 原生被控串流服务端
│   │   │   └── beyondbridge-viewer/    # macOS 原生直连远控窗口
│   │   ├── Support/                  # macOS Bundle Info.plist 与应用图标资源
│   │   └── Tests/                    # BeyondBridgeStreamerCoreTests 单元测试
│   ├── beyondbridge-viewer/            # Windows C++ 远控窗口
│   └── p2p-probe/                    # 独立 P2P / NAT 类型探测工具
├── .github/
│   └── workflows/
│       ├── macos-ci.yml              # macOS CI 测试、构建与预览包打包流水线
│       └── release.yml               # 多端自动化构建、签名与清单发布流水线
├── VERSION                           # 默认基准版本号文件
├── versions.json                     # 各端独立版本号清单
├── THIRD_PARTY_NOTICES.md            # 第三方开源库与驱动许可声明
└── LICENSE                           # GNU GPLv3 开源协议
```

---

### 从源码构建

项目提供统一构建脚本 [tools/build.ps1](./tools/build.ps1)（构建产物位于 `dist/`），不同目标所需主要环境如下：

- **Linux Relay**（Go 1.26+）：
  ```powershell
  ./tools/build.ps1 -Target linux-amd64
  ./tools/build.ps1 -Target linux-arm64
  ```
- **Windows 客户端与被控端**（Go 1.26+、MSVC x64 / ARM64 使用 Zig C++ 工具链、Inno Setup 6、7-Zip；`amd64` 打包会自动联网校验下载 Parsec VDD）：
  ```powershell
  ./tools/build.ps1 -Target windows-amd64
  ./tools/build.ps1 -Target windows-arm64
  ```
- **Android 客户端**（JDK 17、Android SDK + NDK `27.2.12479018`、Go 1.26+）：
  ```powershell
  ./tools/build.ps1 -Target android-arm64 -AndroidVariant release
  ```

更多分端发布与清单逻辑可参考 [.github/workflows/release.yml](./.github/workflows/release.yml)。

---

### 开源协议与第三方声明

- 本仓库由项目作者编写的自研源代码遵循 **GNU General Public License v3.0 (GPLv3)** 许可协议发布，详见 [LICENSE](./LICENSE)。
- 项目集成或随包分发的第三方库与驱动（包括 FreeRDP、FFmpeg、OpenSSL、quic-go、Wails、Parsec VDD、MttVDD 等）各自保留其原有许可条款，详见 **[THIRD_PARTY_NOTICES.md](./THIRD_PARTY_NOTICES.md)**。其中 `windows-amd64` 安装包内置的 Parsec Virtual Display Driver 属于专有闭源组件，不受 GPLv3 授权，再分发前请留意对应说明。

---

### Star History

<a href="https://www.star-history.com/?repos=xinbinhan%2Fbeyondbridge&type=date&legend=top-left">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=xinbinhan/beyondbridge&type=date&theme=dark&legend=top-left" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=xinbinhan/beyondbridge&type=date&legend=top-left" />
   <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=xinbinhan/beyondbridge&type=date&legend=top-left" />
 </picture>
</a>

本项目基于 [LDQONJ/ldq-remote](https://github.com/LDQONJ/ldq-remote) 修改，保留原有许可证与第三方声明。
