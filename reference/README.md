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

## 2.10.1–2.10.2 消息提交与队列（2026-12-22）

对照 [KAP 文档](https://github.com/MoonshotAI/kimi-code/blob/817e5b32/packages/kap-server/docs/kap.md)
和 [协议快照](https://github.com/MoonshotAI/kimi-code/blob/817e5b32/packages/kap-server/schema/contract.txt)。

- 普通发送和排队使用 `PUT /sessions/{session_id}/prompts/{prompt_id}`，插话带 `delivery: "steer"`。
  同一条失败消息在当前会话内重试时复用 ID、配置和上传引用。服务端回执优先读取 `accepted_as`。
  仅 HTTP 404/405 回退旧 POST，业务错误、超时及解码失败均不触发降级。旧 POST 无幂等保证。
- 主智能体 `queue.inputs` 按顺序替换等待列表，`canceled_prompt_ids` 撤销对应本地项。
  初次加载、重连和异常帧仍可通过 GET 同步。旧接口的数字错误码 40402 处理保持不变。
- 发送、直接插话和技能激活按编码后的 JSON 请求体计算 8 MiB 上限。
  41307 优先展示 `details.limit_bytes`。文件走独立上传，沿用原有大小限制。
- 本地验证运行 `bash scripts/check-attachments.sh`。模拟接口只使用测试数据，无需登录。

## 2.11.0 准入回执、Hook 拦截与 Registry 供应商兼容（2026-12-23）

对照 Kimi Code CLI `2.11.0`（[`5ee2c92e`](https://github.com/MoonshotAI/kimi-code/tree/5ee2c92e)）的 KAP 文档与契约：

- `GET /meta` 新增 `capabilities.prompt_submit_ack: true`；`PUT /sessions/{id}/prompts/{prompt_id}`
  改为准入即回执（`submitted: true`、`accepted_as`、`status: "queued"` 仅排队时返回，不再返回 `turn_id`）。
  若准备期被 `:abort` 撤回，服务端返回 `200` + `{ submitted: false, aborted: true }`；`PromptAccepted.wasAborted`
  将其视为已撤回并直接移除本地占位/乐观项，不进入等待态、不报错。
- `UserPromptSubmit` Hook 拦截提示词时，服务端生成无 `items` 的失败轮次（`end_reason: "blocked"`），并在 turn 顶层携带
  `prompt_ids`。`ConversationTurn` 解码并透传 `prompt_ids` 供乐观消息核销，`ChatModel` 对 `blocked` 区分
  `TurnEnd.blocked`，即使新会话首条消息被拦截（`entries` 为空）也会展示「提示词已被 Hook 拦截」卡片且不提供「继续」按钮。
- `POST /sessions/{id}/skills/{name}:activate` 支持传入 `prompt_id` 并立即返回 `{ activated, skill_name, prompt_id?, held? }`；
  `ChatModel` 透传本次提交 ID 并用返回的 `prompt_id` 精确核销，`held: true` 视为已入队并刷新队列；旧服务端缺省时保持原有回退。
- `GET /providers` / `GET /providers/{id}` 为自定义 `api.json` registry 导入的供应商增加 `registry` 字段；
  `ProviderEditView` 锁定其受托管的 `名称 / API 协议 / Base URL / 模型列表`，仅开放跨同 Registry 共享的 API Key 编辑，
  保存时原样保留受托管字段避免触发 `40001`；同时透传模型级 `off_effort` 与 `max_output_size`。
- 回归脚本 `bash scripts/check-attachments.sh` 覆盖 2.11.0 立即回执、准备期撤回、无 `items` Hook 拦截轮次核销、
  技能激活 `prompt_id` / `held` 与 Registry 供应商及 `off_effort` 编解码。
