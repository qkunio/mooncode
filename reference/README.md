# 接口规范（从运行中的 kap-server 抓的）

两份都是 2026-09-18 从 `kimi-code/2.0.0` 的本地服务经隧道下载的，**免鉴权**即可拉取：

```bash
curl -H "Authorization: Bearer $REFRESH_TOKEN" \
  https://code-rc.kimi.com/devices/<device_id>/openapi.json  -o reference/openapi.json
curl -H "Authorization: Bearer $REFRESH_TOKEN" \
  https://code-rc.kimi.com/devices/<device_id>/asyncapi.json -o reference/asyncapi.json
```

- `openapi.json` — REST，106 条路径，OpenAPI 3.0.3。生成 Swift 模型的来源。
- `asyncapi.json` — WebSocket，28 种消息。注意 `session_event` 的 payload 是个极大的联合体，
  **不要**整体映射成类型，见 CLAUDE.md 里的架构决定。

服务端升级后重新抓一次再比对。

## 2.4–2.5 协议兼容（2026-11-09）

已对照 2.0.0、2.4.1、2.5.2 的发布产物和真实回环服务，并参考官方变更
[#4428](https://github.com/MoonshotAI/kimi-code/pull/4428)、
[#4470](https://github.com/MoonshotAI/kimi-code/pull/4470)、
[#4606](https://github.com/MoonshotAI/kimi-code/pull/4606)：

- 2.4+ 删除旧 approvals / questions 列表与回写路由，改为平铺 `interaction` 帧和
  `POST /sessions/{id}/interactions/{interaction_id}`。每次订阅确认后重发当前 pending 全量。
- 2.5+ 只保留 `subscribe_v2`，删除旧 `subscribe` 的 seq/epoch 回放；transcript 仍按
  `transcript_since` 续传。`GET /api/v1/sessions/{id}/status` 返回 HTTP 404。
- 2.5+ 状态通过扁平 `agent` / `usage` 帧发送，字段在顶层。`agent.status` 是在跑状态；
  `model`、`thinking`、`permission_mode` 等是全量替换；`usage` 带 `context_tokens` 和可选的
  `max_context_tokens`，比例由客户端计算。transcript 不再提供 `meta` / `todos`。
- iOS 分别建模旧 REST status、全量 agent / usage 与 interaction。新帧优先；旧接口只作回退，
  旧响应不得覆盖新帧。只有旧接口的 HTTP 404 可触发协议降级，其它错误保留。
- 当时尚未进入 2.5.2 的 `turns` / `turn.*` / `item.*`（#4663）不在该次兼容范围内。

## 2.6 对话协议（2026-11-13）

已对照并实测 2.6.0 发布产物与隔离的本地服务：

- `GET /api/v1/sessions/{id}/transcript` 已删除并返回 HTTP 404；改为
  `GET /sessions/{id}/agents/{agent_id}/turns?page_size=N&before_ordinal=M`，返回
  `{turns,has_more}`。turn 内含 header、step summaries 和扁平 items。
- WS 不再有 `server_hello` / `client_hello`；连接后直接发送
  `{type:"subscribe",request_id,session_id,agent_ids}`，由 `{type:"response",request_id,code}` 确认。
  服务端每 10 秒发 `ping`，客户端必须回 `pong`。
- 订阅后先推 `turns` 最新整页；随后用 `turn.started/updated/ended`、
  `item.started/updated/ended/delta/removed` 和 `turns.removed` 增量更新。
  `item.delta` 直接携带追加文本，不再使用旧的 UTF-16 offset 游标。
  `item.output` 依类型可为字符串（tool_call）或对象（notification），必须按任意 JSON 解码。
- 撤销从 `{count}` 改为 `{turn_id,agent_id}`；App 用 opener 所在 turn 的 id。
- iOS 的 `ConversationState` 实现官方 reducer 语义，再投影为现有 transcript 视图模型；
  `KapClient` 优先请求 turns，只在 HTTP 404 / 40401 时回退旧 transcript。

## 2.7 / KAP 1.0.0 协议兼容（2026-11-24）

已对照 Kimi Code Desktop 1.4.2 内置的 `2.7.2`（KAP `1.0.0`）服务端与 `GET /api/v1/kap.md` / AsyncAPI 3.1：

- `Session` 删除 `busy` / `main_turn_active` / `last_turn_reason` / `usage` / `agent_config`，改为
  `activity: "idle" | "turn" | "background"`、`last_turn_outcome`，`pending_interaction` 变为可选，
  `cwd` 提到顶层。`SessionSummary` 兼容新旧两种结构。
- `POST /sessions/{id}/profile` 返回 `{ session, agent }` 而非扁平 `Session`，通过
  `SessionProfileResponse` 兼容新旧响应。
- 停止任务路由从 `POST /sessions/{id}:abort` 改为 `POST /sessions/{id}:cancel`；`KapClient.abort`
  优先调用 `:cancel`，遇到 40001 / HTTP 404 时回退 `:abort`。
- WS 上下文帧从 `usage` 改名为 `context`；`EventStream` 同时接收 `context` 与 `usage`。
- WS `agent` 帧的 `status` 为 `idle | running | ended`，压缩中改为独立布尔字段 `compacting`；
  `SessionAgentState.isWorking` 将 `ended` 视为非运行态，`isCompacting` 同时兼容新旧字段。
- 新增 `GET /sessions/{id}/interactions` 拉取 pending 审批与提问；`ServerMeta` 新增
  `kimi_agent_protocol_version` 与 `capabilities.interactions_list / session_wait`（`terminal` 变为可选），
  并在首屏失败时辅助判定 2.6+ WS 协议。供应商协议新增 `bedrock`。

上面的 JSON 快照仍是 2.0.0 协议，不代表 2.5.2 / 2.6.0 / 2.7.2 的完整接口。

## 2.9.0 失败压缩项目兼容（2026-12-07）

已对照 Kimi Code 2.9.0（`914549ff`）的 KAP 契约：

- 失败压缩 system item 的 `error` 可携带 `{code,message,status_code,request_id,provider_error_code,...}` 对象。
  iOS 的 `ConversationItem` / `ConversationItemPatch` 复用 `ConversationError`，同时接受旧字符串和新对象，
  保留完整错误详情；转换为 `TranscriptFrame` 时保留 `message`，避免整页 GET turns 或 WS 帧解码失败。
- 压缩 marker 按 `item.outcome` 生成 `completed` / `failed`。失败项保留错误对象，不生成成功的 token / summary
  结果，界面展示失败状态与错误信息；旧服务端及旧记录缺少 `outcome` 时仍按 `completed` 处理。
- 回归覆盖 GET turns 完整信封、WS `turns`、`item.started` / `item.ended` / `item.updated`，以及成功、失败、
  缺省 `outcome` 和旧字符串错误。

## 2.10.1 队列立即发送错误响应兼容（2026-12-16）

已对照 Kimi Code 2.10.1（`a0315bca`）的 KAP 契约：

- `POST /sessions/{id}/prompts:steer` 的 `PROMPT_NOT_FOUND` 竞态响应可能不再使用旧版
  `{code,msg,data,request_id}` 数字信封。iOS 只在该路由识别顶层或 `error` 对象内显式的
  `code == "PROMPT_NOT_FOUND"`，映射为既有 40402 分支并继续按成功处理；其它命名错误及解码失败照常抛出。
- 旧数字信封 `code == 40402`、路由不存在时的旧接口回退均保留。ChatModel 因此不会因消息已开始执行的
  正常竞态误报失败或把消息重新插回本地队列；回归同时覆盖新旧响应及非目标路由、非目标错误。
- **本次构建必需的 SDK 隔离（非协议或 UI 行为变更）**：仓库原有三处 Duo 工具栏代码引用 iOS 27.1 的
  `toolbarVerticalBehavior`、`axisBehavior` 与 `toolbarVerticalEdge`。指定验证环境 Xcode 26.6 / SwiftUI 7.5.3
  即使处于 `if #available(iOS 27.1, *)` 内也分别报 `cannot find ... in scope`，导致本次指定的 `xcodebuild`
  无法完成。三处仅用 `canImport(SwiftUI, _version: 8.1)` 隔离接口声明：旧 SDK 走原有 `self` / `false`
  可用性回退，新 SDK 保留原 iOS 27.1 分支。加入隔离前构建复现上述错误，加入后指定构建通过。
