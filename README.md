<div align="center">

<a href="https://apps.apple.com/cn/app/mooncode-kimicode%E8%BF%9C%E7%A8%8B%E6%8E%A7%E5%88%B6/id6813777141">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/banner-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/banner-light.png">
    <img alt="Moon Code — Kimi Code 原生 iOS 远程控制客户端" src="assets/banner-light.png" width="100%">
  </picture>
</a>

<br>

<p>
  <strong>在 iPhone、iPad 与 iPhone Duo 上原生接管电脑里的 Kimi Code</strong>
</p>

<p>
  <a href="https://apps.apple.com/cn/app/mooncode-kimicode%E8%BF%9C%E7%A8%8B%E6%8E%A7%E5%88%B6/id6813777141"><img src="https://img.shields.io/badge/App_Store-下载_MoonCode-1783FF?style=flat-square&logo=apple&logoColor=white" alt="Download on the App Store"></a>
  <img src="https://img.shields.io/badge/用户-2%2C000%2B-24292F?style=flat-square" alt="用户 2,000+">
  <img src="https://img.shields.io/badge/排行榜最高-%2328-24292F?style=flat-square" alt="排行榜最高 #28">
  <a href="https://github.com/qkunio/mooncode/releases"><img src="https://img.shields.io/github/v/release/qkunio/mooncode?style=flat-square&label=Release&color=24292F" alt="GitHub Release"></a>
  <img src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6">
</p>

<p>
  <strong>简体中文</strong> · <a href="README.en.md">English</a>
</p>

<p>
  <a href="#快速开始">快速开始</a> ·
  <a href="#核心特性">核心特性</a> ·
  <a href="#app-store-榜单">App Store 榜单</a> ·
  <a href="#本地构建">本地构建</a> ·
  <a href="#隐私与安全">隐私与安全</a>
</p>

</div>

---

## 快速开始

1. **安装 App** — 前往 [App Store 下载 MoonCode](https://apps.apple.com/cn/app/mooncode-kimicode%E8%BF%9C%E7%A8%8B%E6%8E%A7%E5%88%B6/id6813777141)，或从源码自行构建。
2. **开启远程控制** — 在电脑终端运行 `kimi rc`，或在 **Kimi Code 桌面端**设置中打开「远程控制」。
3. **登录接入** — 在 App 内登录同一 Kimi 账号（需 Kimi 订阅），无需扫码或粘贴链接，自动发现并连接在线设备。

> 连接经由 Kimi 官方中转（`code-rc.kimi.com`），无需处于同一局域网，蜂窝网络同样可用。电脑休眠、断网或退出远程控制后连接会自动断开。

## 核心特性

<p align="center">
  <img src="marketing/appstore/iphone-3.png" alt="多款模型 随心切换" width="23.5%">
  <img src="marketing/appstore/iphone-4.png" alt="思考强度 一拉到顶" width="23.5%">
  <img src="marketing/appstore/iphone-5.png" alt="上下文与用量 一目了然" width="23.5%">
  <img src="marketing/appstore/iphone-6.png" alt="项目文件 随手翻看" width="23.5%">
</p>

- **纯原生体验** — SwiftUI + iOS 26 Liquid Glass，全面适配 iPhone、iPad 与 iPhone Duo 内外屏；支持正文自由选字、Markdown 与原生 LaTeX 公式排版。
- **实时任务掌控** — 流式查看思考过程、工具调用与执行进度，随时批准或拒绝权限确认、回答提问或中断当前任务。
- **多设备与工作区** — 侧栏一键切换账号下多台在线电脑，支持远程浏览电脑目录添加项目并按工作区管理会话。
- **模型与思考强度** — 支持 Kimi 订阅及自定义模型供应商，自由切换模型、思考强度与权限模式（始终询问 / 必要时询问 / 完全自动）。
- **文件与用量面板** — 随时浏览、预览并引用项目文件到对话，顶部查看当前会话上下文与账号限额用量。
- **零门槛体验** — 内置本地体验模式，无需登录或连接电脑即可预览完整交互。

## App Store 榜单

累计用户 **2,000+**，曾登上 App Store **软件开发工具（免费）排行榜最高 #28**。

<p align="center">
  <img src="assets/appstore-ranking.jpg" alt="App Store 软件开发工具（免费）排行榜最高 #28" width="320">
</p>

## 本地构建

需要 **Xcode 26.2+**（iOS 26.2 SDK；iPhone Duo 布局需 Xcode 27.1+）与 **iOS 26.0+**。

```bash
git clone https://github.com/qkunio/mooncode.git
cd mooncode
open KimiCode.xcodeproj
```

- **模拟器**：无需配置签名，选择任意 iOS Simulator 按 `⌘R` 即可运行。
- **真机**：在 `KimiCode` Target 的 *Signing & Capabilities* 中选择你的开发者账号，或在本地新建 `Config/Local.xcconfig`（已 gitignore）写入 `DEVELOPMENT_TEAM = <你的TeamID>`。

## 隐私与安全

- 登录凭证仅存入系统 Keychain，不写入 `UserDefaults`、不打印日志，退出登录即清除。
- 仅读取账号昵称与头像用于界面显示，不解析或保存手机号等其他字段。
- 所有通信仅直连 Kimi 官方中转，不经过本项目作者或任何第三方服务器。

## 文档

- [`CLAUDE.md`](CLAUDE.md) — 产品设计、Kimi Code 远程控制协议与架构说明
- [`reference/`](reference/) — 上游 REST / WebSocket 接口规范与协议兼容记录
- [`PUBLISH.md`](PUBLISH.md) — App Store 自动构建与发布流程
