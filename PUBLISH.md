# MoonCode 发布手册与现状（动态更新）

> 本文件记录 MoonCode（`com.qinkun.kimicode`）的 App Store 自动发布方案、当前发版状态、一次性配置清单与日常发版操作。  
> **维护约定**：每次发版、变更发布配置、更新证书/Secrets 或调整发版流程时，同步更新本文档中的「当前现状」与「发布记录」。

---

## 1. 当前发布现状

- **更新日期**：2026-12-22
- **GitHub 仓库**：`qkunio/mooncode`（Public，GitHub Actions `xcode-27` Runner 免费）
- **Bundle ID**：主 App `com.qinkun.kimicode`（不可变更）；桌面小组件扩展 `com.qinkun.kimicode.widget`（共享 App Group `group.com.qinkun.kimicode`）
- **App Store 名称**：MoonCode - KimiCode远程控制客户端
- **目标语言**：仅简体中文（`zh-Hans`）
- **上架策略**：审核通过后自动上架（`AFTER_APPROVAL`）
- **MoonCode Pro 订阅内购就绪状态**：
  - 订阅组 `MoonCode Pro`（Group ID **`22691867`**）、`com.qinkun.kimicode.pro.yearly` 与 `com.qinkun.kimicode.pro.monthly` 于 2026-12-14 随 1.12 (20261214.4) 重新提交，Paid Apps 协议有效；端侧 `ProStore.swift` 与本地调试 `Config/MoonCodePro.storekit` 已对齐真实 Group ID `22691867`。
  - `com.qinkun.kimicode.widget` App ID 与 App Group `group.com.qinkun.kimicode` 已就绪。
- **签名证书有效期**：`Apple Distribution` 证书有效期至 **2027-11-25**（到期前需重新导出 `.p12` 更新 Secret）
- **Xcode Cloud**：原 `Default`（监听 `main` 分支自动 Archive）工作流已于 2026-11-25 停用，发版统一走 GitHub Actions。
- **当前线上 / 审核状态**：
  - 当前线上版本为 [1.12](https://apps.apple.com/cn/app/id6813777141)（`20261214.4`）。
  - **1.13（`20261222.6`）已提交审核**。2026-12-22 11:04（北京时间）App Store Connect 已接收提交 `9c16cc5c-29bd-4b0e-a5b0-a4983d56a32c`。待跟进审核结果，审核通过后自动上架（`AFTER_APPROVAL`）。
  - [PR #12](https://github.com/qkunio/mooncode/pull/12) 已合并。详见 [发布任务](https://github.com/qkunio/mooncode/actions/runs/50955566712) 和 [v1.13](https://github.com/qkunio/mooncode/releases/tag/v1.13)。

<details><summary>1.12 历史提审过程</summary>

- 1.12 历史提审过程：**`1.12`**（Tag `v1.12`，最新构建号 **`20261214.4`**，提交 ID `5798f853-acaf-43d5-9a66-d640b6e64515`，现已上架）：2026-12-11 通过 `xcode-27` 双 Target（`KimiCode` + `KimiCodeWidget`）CI 流程（`submit_for_review: false`）完成首包（`20261211.4`）Archive、上传 App Store Connect、创建 `1.12`（`AFTER_APPROVAL`）、写入 `zh-Hans` 更新日志、绑定 Build 并创建 GitHub Release `v1.12`；随后在网页端更新 18 张全新 iPhone（6.3"/6.5"）与 iPad（13"）截图（保留既有 iPhone Duo 截图），并于 2026-12-11 23:16 与首次 `MoonCode Pro` 订阅组（`22691867`）及年订/月订方案（共 4 个提交项目）一起提审。2026-12-12 08:31 收到 Apple 自动拒审消息（`3.1.2`，缺 EULA 链接），12-12 20:08 在 `zh-Hans` App 描述补齐 Apple 标准 EULA 链接后重提；12-12 21:49 因 `2.1(a)`（英文 iPad 审核员误点 Kimi OAuth 登录而未进入演示模式）被退回，12-13 10:50 取消勾选 `需要登录`、更新 `App 审核信息 → 备注` 的英文演示模式逐步指引并回复后重提；12-14 11:04（iPhone 17 Pro Max 复审）因 `Guideline 3.1.2(c)`（付费墙将年度折算月价与月度首月优惠价展示得比实际周期计费额更醒目）被拒；12-14 修复 `ProPaywallView.swift` / `ProStore.swift` / `AccountSheet.swift` / `AppIconPickerView.swift`（年/月双卡主视觉改为突出实际周期计费额、折算月价与首月优惠居次级灰字、CTA 与底部续费说明对齐标准周期计费额、移除硬编码 `首月 ¥6` 与人民币硬编码；提交 `1b349d5`），经 GitHub Actions `workflow_dispatch`（`tag=v1.12`、`ref=main`、`submit_for_review=false`，Run `49303774992`）打出新包 **`20261214.4`** 上传并绑定至 `1.12`，于 2026-12-14 22:38 回复 App Review 说明整改细节并于 22:39 点击重新提交审核，全部 4 项（`iOS App 1.12 (20261214.4)` + `MoonCode Pro` 订阅组及月/年订）已恢复 **`等待审核（AFTER_APPROVAL）`**。

</details>

### 自动化接入清单

- [x] 添加共享 Xcode Scheme（`KimiCode.xcodeproj/xcshareddata/xcschemes/KimiCode.xcscheme`）
- [x] 添加导出配置模板（`Config/ExportOptions.plist`）
- [x] 实现 App Store Connect API 自动化脚本（`scripts/asc_submit.py`）
- [x] 实现 GitHub Actions 自动发版流水线（`.github/workflows/release.yml`）
- [x] 实现基于清单文件的发版触发器（`Config/release-manifest.json` + `.github/workflows/release-from-manifest.yml`）
- [x] 实现本地打 Tag 辅助脚本（`scripts/release-tag.sh`）
- [x] 本地离线校验（YAML / plist / XML / `pbxproj` 替换逻辑 / Mock API 单测）
- [x] 将自动化配置文件 commit 并 push 到 `main`
- [x] 在 App Store Connect 生成 API Key（App 管理 / 管理权限）
- [x] 从本机钥匙串导出 `Apple Distribution` `.p12` 证书（已本地验证导入与序列号解析，有效期至 2027-11-25）
- [x] 在 GitHub 仓库创建 `appstore-release` Environment 并填入全部 6 个 Secrets
- [x] 停用 App Store Connect 中旧的 Xcode Cloud `Default`（`main` 分支）工作流
- [x] 在 `v1.10` 完成首次云端全自动发版与提审联调（已全绿通过：Archive → 上传 → `zh-Hans` 日志 → 提审 → GitHub Release）
- [x] 切换 CI Runner 至 `xcode-27`（通过 `DEVELOPER_DIR` 自动选用最高正式版 Xcode 27.1+，为 `v1.11+` 原生支持 iPhone Duo 做准备；已按约定暂不触发发版）
- [x] 升级多 Target 自动签名与版本同步（`.github/workflows/release.yml` 与 `scripts/asc_submit.py` 同时管理 `com.qinkun.kimicode` 与 `com.qinkun.kimicode.widget` 的 `IOS_APP_STORE` 描述文件、Release 签名、匹配的版本/构建号与 `ExportOptions.plist`）
- [x] 完成 MoonCode Pro 订阅组（`22691867`）、年/月订阅商品（准备提交）、Paid Apps 协议与 `KimiCodeWidget` / App Group 配置

---

## 2. 自动发布架构与相关文件

推 `v*` 带注释 Tag，或在 `main` 分支更新 `Config/release-manifest.json`（`enabled: true`）后，GitHub Actions（`xcode-27`）全自动完成：

```text
push Tag (v1.11 + 中文更新日志注释) 或 push Config/release-manifest.json (自动补打 Tag)
  → 校验版本号与更新日志
  → 自动通过 DEVELOPER_DIR 选择最高正式版 Xcode >= 27.1 并校验 iPhoneOS SDK >= 27.1
  → 导入临时 Keychain 中的 Apple Distribution .p12 证书（兼容 OpenSSL 4 / openssl@3）
  → scripts/asc_submit.py fetch-profile（分别为主 App 与 KimiCodeWidget 自动复用或重建 IOS_APP_STORE 描述文件）
  → 仅在 CI 临时工作区覆写 KimiCode 与 KimiCodeWidget 两个 target 的 Release 签名、各自描述文件与一致的版本/构建号（不污染 SwiftMath）
  → 写入包含双 Bundle ID 的 ExportOptions.plist 并执行 xcodebuild archive（Release / generic/platform=iOS）
  → xcodebuild -exportArchive（destination=upload，直传 App Store Connect）
  → scripts/asc_submit.py submit（轮询 Build VALID → 创建 AFTER_APPROVAL 版本 → 写 zh-Hans 更新日志 → 绑 Build → Review Submissions API 提交审核）
  → 自动创建对应 GitHub Release
  → 清理临时 Keychain、证书与私钥
```

| 文件 | 作用 |
|---|---|
| `.github/workflows/release.yml` | GitHub Actions 核心发版工作流（响应 `v*` Tag、`workflow_dispatch` 与 `workflow_call`） |
| `.github/workflows/release-from-manifest.yml` | 监听 `main` 分支 `Config/release-manifest.json` 变动，自动打带注释 Tag 并调用 `release.yml` |
| `Config/release-manifest.json` | 声明式发版清单（用于通过 GitHub 网页端或 MCP 触发发版，默认 `enabled: false`） |
| `scripts/asc_submit.py` | App Store Connect REST API 脚本（`fetch-profile` 自动管描述文件；`submit` 等构建 + 写 `zh-Hans` 日志 + `AFTER_APPROVAL` 提审） |
| `scripts/release-tag.sh` | 本地一键发版脚本：更新 `MARKETING_VERSION`、编辑/校验中文日志、二次确认后打带注释 Tag 并推送 |
| `Config/ExportOptions.plist` | `xcodebuild -exportArchive` 基础模板（`app-store-connect` + `upload` + `manual` + `manageAppVersionAndBuildNumber=false`） |
| `KimiCode.xcodeproj/xcshareddata/xcschemes/KimiCode.xcscheme` | CI 构建所需的共享 Scheme |

---

## 3. 一次性外部配置指南

> 出于公开仓库安全考虑，所有敏感凭证只存在 GitHub Environment Secrets 中，不写入仓库；工作流也绝不在 `pull_request` 上运行。

### 步骤 A：生成 App Store Connect API Key
1. 登录 App Store Connect → **用户和访问** → **集成** → **App Store Connect API** → 生成团队密钥。
2. 权限选择 **App 管理（App Manager）** 或 **管理（Admin）**（Developer 权限无法创建版本/提审）。
3. 记录 `Issuer ID`、`Key ID`，并下载 `.p8` 私钥文件（仅可下载一次）。

### 步骤 B：导出 Apple Distribution `.p12` 证书
1. 打开本机「钥匙串访问」→「登录」→「我的证书」→ 找到有效的 `Apple Distribution` 证书（展开需包含私钥）。
2. 右键导出为 `.p12`，设置一个导出密码。
3. 在终端转成 base64：
   ```bash
   base64 -i /path/to/AppleDistribution.p12 | pbcopy
   ```

### 步骤 C：配置 GitHub Environment 与 Secrets
在 GitHub 仓库 `Settings → Environments` 新建名为 **`appstore-release`** 的 Environment，添加以下 6 个 Secrets：

| Secret 名称 | 说明 |
|---|---|
| `APPLE_TEAM_ID` | 10 位 Apple Developer Team ID（见本机 `Config/Local.xcconfig`，不提交进仓库） |
| `ASC_ISSUER_ID` | App Store Connect API 的 Issuer ID（UUID） |
| `ASC_KEY_ID` | App Store Connect API 的 10 位 Key ID |
| `ASC_PRIVATE_KEY` | `.p8` 私钥文件的完整 PEM 内容（含 `BEGIN/END PRIVATE KEY`） |
| `DIST_CERT_P12_BASE64` | 上一步导出的 `.p12` base64 编码字符串 |
| `DIST_CERT_PASSWORD` | 导出 `.p12` 时设置的密码 |

---

## 4. 日常发版操作

平时往 `main` 正常 `git push` **不会**触发发版；仅在推送 `v*` Tag，或在 `main` 上修改 `Config/release-manifest.json`（且 `enabled: true`）时触发。

### 方式一：使用本地辅助脚本（推荐）
```bash
# 单行 / 换行文本直接传入
./scripts/release-tag.sh 1.10 "1. 新增 xxx\n2. 修复 xxx"

# 从文件读取更新日志
./scripts/release-tag.sh 1.10 -f /tmp/notes.txt

# 不传日志参数，自动打开编辑器输入多行中文更新日志
./scripts/release-tag.sh 1.10
```

### 方式二：原生 Git 命令
```bash
git tag -a v1.10 -m "1. 新增 xxx
2. 修复 xxx"
git push origin v1.10
```
> 注意：必须使用 **带注释的 Tag（`-a`）**，轻量 Tag 没有更新日志文本会被工作流拦截报错。

### 方式三：手动触发 / 仅传包不提审 / 拒审重打同版本
在 GitHub 仓库 **Actions → Release to App Store → Run workflow** 中：
- 填入已存在的 `tag`（如 `v1.12`，用于确定版本号与默认更新日志）；
- 如需为被拒版本基于最新 `main` 代码重打新构建号，可在 `ref` 填入 `main`（留空则默认检出 `tag` 指向的提交）；
- 可选填写 `release_notes` 覆盖 Tag 注释；
- 如需先只上传、绑定新 Build 并保留手动提审（如回复 App Review 或随首次内购提交），将 `submit_for_review` 设为 `false`。

### 方式四：通过 `Config/release-manifest.json` 触发（支持 GitHub MCP / 网页端）
在 `main` 分支更新 `Config/release-manifest.json` 并提交：
```json
{
  "enabled": true,
  "version": "1.10",
  "submit_for_review": true,
  "release_notes": "1. 新增 xxx\n2. 修复 xxx"
}
```
- `release-from-manifest.yml` 会在 `ubuntu-latest` 上校验字段并自动创建、推送带注释的 `v1.10` Tag，随后直接调用 `release.yml` 完成打包、上传与提审。
- 若 `enabled` 为 `false` 或对应 `v<version>` Tag 已存在，工作流会安全跳过，不会重复发版。

查看运行进度：
```bash
gh run list --workflow=release.yml
```

---

## 5. 审核继承、防呆与周期维护

- **自动沿用的项**：新版本创建后，App 审核信息（联系人、审核备注、演示说明）、截图、描述、隐私声明、年龄分级、价格与销售范围、国区备案信息均自动继承自上一版；`ITSAppUsesNonExemptEncryption = NO` 已写入 `project.pbxproj`，上传后自动免答出口合规。
- **元数据、审核备注与付费墙定价防呆**：App Store 描述（`zh-Hans`）须保留 Apple 标准 EULA 链接（`https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`），避免触发订阅 `3.1.2` 检查；`App 审核信息` 须保持取消勾选 `需要登录`（`Sign-in required`）并在 `备注` 中保留英文版演示模式（Demonstration Mode）逐步操作指引，避免英文审核员误入 Kimi OAuth 登录流程触发 `2.1(a)`；端侧订阅付费墙（`ProPaywallView.swift`）及各入口必须确保**实际周期计费总额**为最醒目的主视觉价格，折算月价与首月优惠仅作次级位置与小字号展示，避免触发 `3.1.2(c)`（元数据配置由后续版本自动继承）。
- **首次带 MoonCode Pro 内购发版的一次性步骤**：App Store Connect 要求首次上架的自动续期订阅必须与 App 版本一起送审。首次发包含 Pro 订阅的新版本时，请使用 `submit_for_review: false`（`workflow_dispatch` 或 `Config/release-manifest.json`）让 CI 完成双 Target 打包、上传、建版与写入更新日志；在当前 App Store Connect 的「App 审核（App Review）」界面中，版本页不再单独提供内购勾选栏，而是通过版本页或订阅组（`22691867`，处于「准备提交」）的 **「添加以供审核」（Add for Review）** 将 `1.12` 版本与首次订阅项目一起加入同一审核提交，再点击 **「提交以供 App 审核」**。订阅首次过审上线后，后续版本恢复 100% 全自动提审。
- **iPhone Duo 截图与徽章说明**：`scripts/make_screenshots.py` 已内置 `duo-outer`（外屏 `1398×2034`）与 `duo-inner`（内屏 `2853×2007` 横屏 / `2007×2853` 竖屏，按原图方向自动适配）画布；因 `scripts/asc_submit.py` 不上传截图，需用 `iPhone Duo` 模拟器截原始图生成后，在 App Store Connect 网页端手动上传（上传后可获得「Optimized for iPhone Duo」徽章；2027 年 4 月起基于 iOS 27.1+ SDK 的提交将强制要求提供）。
- **内置安全保护**：
  - 目标版本已处于 `WAITING_FOR_REVIEW` / `IN_REVIEW` / `READY_FOR_SALE` 等锁定状态，或已存在进行中的 iOS `reviewSubmission` 时，`scripts/asc_submit.py` 会直接报错退出，避免误伤正在审核中的版本。
  - 若 App Store Connect 中已有另一个未提交的草稿版本阻塞新建版本，脚本会明确打印冲突版本号。
- **低频人工维护项**：
  1. **Apple Distribution 证书**：有效期 1 年，到期前重新导出 `.p12` 并更新 `DIST_CERT_P12_BASE64` / `DIST_CERT_PASSWORD`（Provisioning Profile 由脚本自动续期，无需人工维护）。
  2. **Apple 开发者协议更新**：每年 WWDC 后若 Apple 更新《Apple Developer Program 许可协议》，需账号持有人登录网页点击「同意」，之后在 Actions 页面重跑即可。
  3. **审核被拒（Rejected）**：按审核意见修复后，可调整版本或重跑 workflow 重新提审。

---

## 6. 发布记录

| App Store 版本 | 包内版本 / Build | Git Tag | 日期 | 发布方式 | 状态 | 备注 |
|---|---|---|---|---|---|---|
| `1.13` | `1.13` / `20261222.6` | `v1.13` | 2026-12-22 | GitHub Actions 清单触发，Run `50955566712` | 已提交审核（`AFTER_APPROVAL`） | 适配 Kimi Code 2.10.1–2.10.2 的幂等提交、实时队列和 8 MiB 请求限制。首次未分配到托管 Mac，重跑后归档、上传、提审和创建 Release 均成功。 |
| `1.12` | `1.12` / `20261214.4`（初版 `20261211.4`） | `v1.12` | 2026-12-14 | GitHub Actions（`xcode-27`，`--skip-submit`，`ref=main`）+ 网页端回复并随 Pro 订阅一起重提 | 已上架（可分发） | 首次双 Target（`KimiCode` + `KimiCodeWidget`）CI 自动打包上传，随 `MoonCode Pro` 订阅组（`22691867`，年订 + 月订）共 4 项于 12-11 23:16 送审；12-12 08:31 因 `3.1.2`（缺 EULA 链接）被拒，补齐 EULA 链接后 12-12 20:08 重提；12-12 21:49 因 `2.1(a)`（英文 iPad 审核员误点 OAuth 登录）被退回，12-13 10:50 取消勾选 `需要登录`、更新英文演示模式指引并回复后重提；12-14 11:04 因 `3.1.2(c)`（付费墙将折算月价/首月优惠价展示得比实际计费额更醒目）被拒；12-14 修复付费墙价格层级与入口硬编码价格（`1b349d5`），经 Run `49303774992` 上传并绑定新构建 **`20261214.4`**，于 12-14 22:38 回复 App Review 并于 22:39 重新提交，4 项全部恢复等待审核（`AFTER_APPROVAL`）；含运行中消息排队与插话、长按语音输入、技能快捷导入、桌面/锁屏用量小组件、Kimi娘 专属图标、三排横向滚轮模型选择器、全站 MoonIcon 图标统一与 18 张全新 iPhone/iPad 宣传图 |
| `1.11` | `1.11` / `20261207.2` | `v1.11` | 2026-12-07 | GitHub Actions（`xcode-27`）+ 网页端补 Duo 配图提审 | 已上架（可分发） | 首次以 `Xcode 27.2 / iPhoneOS 27.2 SDK` 自动 Archive、上传并建版；含 iPhone Duo 内外屏全量适配、Duo 外屏/内屏宣传图、Kimi Code `2.9.0` 兼容 |
| `1.10` | `1.10` / `20261202.3` | `v1.10` | 2026-12-02 | GitHub Actions 自动 | 已上架（可分发） | 首次 CI 全自动跑通并过审上线（切换 `xcode-27` 前的 `Xcode 26.6 / iOS 26.5 SDK` 构建）；流式性能优化、MoonCode 图标焕新、移除用量估算与海报分享、Bug 修复 |
| `1.9` | `1.8` / `2` | — | 2026-11-24 | Xcode 手动 | 已上架（可分发） | 2026-11-25 确认过审上线；历史版本错位，下版起由 CI 从 `v1.10` 自动对齐 |
