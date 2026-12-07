<div align="center">

<a href="https://apps.apple.com/cn/app/mooncode-kimicode%E8%BF%9C%E7%A8%8B%E6%8E%A7%E5%88%B6/id6813777141">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/banner-en-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/banner-en-light.png">
    <img alt="Moon Code — Native iOS Remote Control for Kimi Code" src="assets/banner-en-light.png" width="100%">
  </picture>
</a>

<br>

<p>
  <strong>Native remote control client for Kimi Code on iPhone, iPad, and iPhone Duo</strong>
</p>

<p>
  <a href="https://apps.apple.com/cn/app/mooncode-kimicode%E8%BF%9C%E7%A8%8B%E6%8E%A7%E5%88%B6/id6813777141"><img src="https://img.shields.io/badge/App_Store-Download-1783FF?style=flat-square&logo=apple&logoColor=white" alt="Download on the App Store"></a>
  <img src="https://img.shields.io/badge/Users-2%2C000%2B-24292F?style=flat-square" alt="2,000+ Users">
  <img src="https://img.shields.io/badge/App_Store_Peak-%2328-24292F?style=flat-square" alt="App Store Peak #28">
  <a href="https://github.com/qkunio/mooncode/releases"><img src="https://img.shields.io/github/v/release/qkunio/mooncode?style=flat-square&label=Release&color=24292F" alt="GitHub Release"></a>
  <img src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6">
</p>

<p>
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p>
  <a href="#quick-start">Quick Start</a> ·
  <a href="#features">Features</a> ·
  <a href="#app-store">App Store</a> ·
  <a href="#build-from-source">Build from Source</a> ·
  <a href="#privacy">Privacy</a>
</p>

</div>

---

## Quick Start

1. **Install the App** — Download [MoonCode on the App Store](https://apps.apple.com/cn/app/mooncode-kimicode%E8%BF%9C%E7%A8%8B%E6%8E%A7%E5%88%B6/id6813777141), or build from source.
2. **Enable Remote Control** — Run `kimi rc` in your terminal, or enable **Remote Control** in **Kimi Code Desktop** settings.
3. **Sign In & Connect** — Sign in with the same Kimi account (Kimi subscription required). No QR codes or pasted links needed — online devices appear automatically.

> Traffic routes through Kimi's official relay (`code-rc.kimi.com`), so it works over cellular without sharing a LAN. Sessions disconnect automatically if your computer sleeps, goes offline, or stops Remote Control.

## Features

<p align="center">
  <img src="marketing/appstore/iphone-3.png" alt="Switch between multiple models" width="23.5%">
  <img src="marketing/appstore/iphone-4.png" alt="Adjust thinking effort" width="23.5%">
  <img src="marketing/appstore/iphone-5.png" alt="Context and quota usage" width="23.5%">
  <img src="marketing/appstore/iphone-6.png" alt="Browse project files" width="23.5%">
</p>

- **Native iOS Experience** — Built with SwiftUI and iOS 26 Liquid Glass for iPhone, iPad, and iPhone Duo (outer & inner screens), with free text selection, Markdown, and native LaTeX math rendering.
- **Real-Time Agent Control** — Stream thinking, tool calls, and execution progress live; approve or reject permission requests, answer questions, or cancel runs anytime.
- **Multi-Device & Workspaces** — Switch between online computers in the sidebar, browse remote directories to add projects, and organize sessions by workspace.
- **Models & Thinking Effort** — Manage Kimi subscription and custom model providers, adjust thinking effort, and switch permission modes (Always Ask / Ask When Needed / Full Auto).
- **Files & Usage Sheets** — Browse, preview, and attach project files directly to chat, and inspect context usage and account quotas from the top bar.
- **Demo Mode** — Explore the full UI and interactions locally without signing in or connecting a computer.

## App Store

Trusted by **2,000+ users**, reaching a peak rank of **#28** on the App Store **Developer Tools (Free)** chart.

<p align="center">
  <img src="assets/appstore-ranking.jpg" alt="MoonCode reached #28 on App Store Developer Tools (Free)" width="320">
</p>

## Build from Source

Requires **Xcode 26.2+** (iOS 26.2 SDK; Xcode 27.1+ for iPhone Duo layouts) and **iOS 26.0+**.

```bash
git clone https://github.com/qkunio/mooncode.git
cd mooncode
open KimiCode.xcodeproj
```

- **Simulator**: No signing configuration required — select any iOS Simulator and press `⌘R`.
- **Device**: Select your developer team under *Signing & Capabilities* for the `KimiCode` target, or create a local `Config/Local.xcconfig` (gitignored) with `DEVELOPMENT_TEAM = <YourTeamID>`.

## Privacy

- Credentials are stored exclusively in the iOS Keychain (never written to `UserDefaults` or logs) and cleared upon sign-out.
- Only your account nickname and avatar are read for display; phone numbers and other fields are never parsed or stored.
- All traffic communicates directly with Kimi's official relay — never through any third-party server.

## Documentation

- [`CLAUDE.md`](CLAUDE.md) — Product design, Kimi Code remote control protocol, and client architecture
- [`reference/`](reference/) — Upstream REST / WebSocket API specs and protocol compatibility notes
- [`PUBLISH.md`](PUBLISH.md) — Automated App Store build and release pipeline
