import Foundation

/// 体验模式（App Store 审核用）的演示后端：不登录、不连 relay、不连任何电脑，
/// 设备 / 文件夹 / 会话 / 回复全部在本地内存里造。
///
/// 界面上的功能都能走通：和「示例 Agent」聊天、新建会话、打开文件夹、切换设备、重命名/删除会话。
/// 给示例 Agent 发任何消息 xxx，它都会回：
/// 「看起来你输入了『xxx』，很高兴认识你，来和我交流体验吧！」
struct DemoClient: Sendable {
    let deviceID: String

    private var backend: DemoBackend { .shared }

    /// 演示设备：两台在线（可以互相切换），一台离线（置灰不可选）。
    static let devices: [RemoteDevice] = DemoData.decode("""
        [
          {"device_id":"demo-macbook-pro","alias":"Demo-MacBook","platform":"darwin","status":"online"},
          {"device_id":"demo-mac-studio","alias":"Demo-Mac-Studio","platform":"darwin","status":"online"},
          {"device_id":"demo-old-imac","alias":"Old-iMac","platform":"darwin","status":"offline"}
        ]
        """)
}

extension DemoClient: KapServicing {
    func workspaces() async throws -> [Workspace] {
        await backend.workspaces(deviceID: deviceID)
    }

    func addWorkspace(root: String) async throws -> Workspace {
        await backend.addWorkspace(deviceID: deviceID, root: root)
    }

    func browseFs(_ path: String) async throws -> FsBrowse {
        await backend.browseFs(path: path)
    }

    func fsHome() async throws -> FsHome {
        DemoData.fsHome
    }

    func listFiles(_: String, path: String) async throws -> FsList {
        DemoData.files(at: path)
    }

    func readFile(_: String, path: String) async throws -> FsContent {
        try DemoData.readFile(at: path)
    }

    func downloadFile(_: String, path: String) async throws -> URL {
        try DemoData.downloadFile(at: path)
    }

    func sessions(pageSize _: Int) async throws -> SessionList {
        await backend.sessions(deviceID: deviceID)
    }

    func models() async throws -> [ModelInfo] { DemoData.models }

    func configDefaults() async throws -> ServerConfigDefaults { DemoData.configDefaults }

    func updateConfig(_: ServerConfigPatch) async throws -> ServerConfigDefaults { throw DemoData.readOnly }

    // 体验模式只展示 Kimi 订阅，不能增删改供应商。
    func providers() async throws -> [ProviderItem] { [DemoData.provider] }

    func provider(_: String) async throws -> ProviderItem { DemoData.provider }

    func configModels() async throws -> [ConfigModelEntry] {
        DemoData.models.map {
            ConfigModelEntry(
                provider: $0.provider, model: $0.model, maxContextSize: $0.maxContextSize,
                displayName: $0.displayName, capabilities: $0.capabilities,
                supportEfforts: $0.supportEfforts, adaptiveThinking: nil
            )
        }
    }

    func createProvider(_: ProviderWriteBody) async throws { throw DemoData.readOnly }

    func replaceProvider(_: String, body _: ProviderWriteBody) async throws { throw DemoData.readOnly }

    func deleteProvider(_: String) async throws { throw DemoData.readOnly }

    func refreshProvider(_: String) async throws {}

    func catalogProviders() async throws -> [CatalogProvider] { throw DemoData.readOnly }

    func importCatalogProvider(catalogID _: String, id _: String?, apiKey _: String, baseURL _: String?) async throws {
        throw DemoData.readOnly
    }

    func usage() async throws -> PlanUsage { DemoData.usage }

    func userInfo() async throws -> KimiUser? { DemoData.user }

    func status(_ sessionID: String) async throws -> SessionRuntimeStatus {
        await backend.status(deviceID: deviceID, sessionID: sessionID)
    }

    @discardableResult
    func updateProfile(_ sessionID: String, agentConfig: AgentConfigPatch) async throws -> SessionSummary {
        try await backend.updateProfile(deviceID: deviceID, sessionID: sessionID, patch: agentConfig)
    }

    @discardableResult
    func renameSession(_ sessionID: String, title: String) async throws -> SessionSummary {
        try await backend.renameSession(deviceID: deviceID, sessionID: sessionID, title: title)
    }

    func deleteSession(_ sessionID: String) async throws {
        await backend.deleteSession(deviceID: deviceID, sessionID: sessionID)
    }

    func transcript(_ sessionID: String, pageSize _: Int, beforeTurn _: String?) async throws -> TranscriptPage {
        await backend.transcript(deviceID: deviceID, sessionID: sessionID)
    }

    func undo(_ sessionID: String, count: Int) async throws {
        await backend.undo(deviceID: deviceID, sessionID: sessionID, count: count)
    }

    func createSession(in workspace: Workspace, agentConfig: AgentConfigPatch) async throws -> SessionSummary {
        await backend.createSession(deviceID: deviceID, workspace: workspace, agentConfig: agentConfig)
    }

    func sendPrompt(_ body: PromptBody, to sessionID: String) async throws -> PromptAccepted {
        await backend.sendPrompt(deviceID: deviceID, sessionID: sessionID, body: body)
    }

    func steerPrompt(_ body: PromptBody, to sessionID: String) async throws -> PromptAccepted {
        await backend.steerPrompt(deviceID: deviceID, sessionID: sessionID, body: body)
    }

    func listPrompts(in sessionID: String) async throws -> PromptListResponse {
        await backend.listPrompts(deviceID: deviceID, sessionID: sessionID)
    }

    func steerQueuedPrompts(_ promptIDs: [String], in sessionID: String) async throws {
        await backend.steerQueuedPrompts(deviceID: deviceID, sessionID: sessionID, promptIDs: promptIDs)
    }

    func uploadFile(_ data: Data, name: String, mediaType: String) async throws -> UploadedFile {
        await backend.uploadFile(data, name: name, mediaType: mediaType)
    }

    func attachmentData(_ source: AttachmentSource, sessionID: String) async throws -> Data {
        try await backend.attachmentData(source)
    }

    func abort(_ sessionID: String) async throws {
        await backend.abort(deviceID: deviceID, sessionID: sessionID)
    }

    func sessionSkills(_: String) async throws -> [SkillInfo] {
        DemoData.skills
    }

    func workspaceSkills(_: String) async throws -> [SkillInfo] {
        DemoData.skills
    }

    @discardableResult
    func activateSkill(
        _ name: String,
        in sessionID: String,
        args: String?,
        attachments: [PromptBody.Part],
        promptID: String? = nil
    ) async throws -> SkillActivationResponse {
        await backend.activateSkill(
            deviceID: deviceID, sessionID: sessionID, name: name,
            args: args, attachments: attachments, promptID: promptID
        )
    }

    func pendingApprovals(_: String) async throws -> ApprovalList {
        ApprovalList(items: [])
    }

    func resolve(approval _: String, in _: String, with _: ApprovalDecisionBody) async throws -> Bool {
        true
    }

    func pendingQuestions(_: String) async throws -> QuestionList {
        QuestionList(items: [])
    }

    func answer(question _: String, in _: String, with _: QuestionAnswerBody) async throws -> Bool {
        true
    }

    func dismiss(question _: String, in _: String) async throws {}
}

// MARK: - 内存状态

/// 演示后端的状态：按设备分开存，切走再切回来数据还在。整个 App 生命周期共享一份。
private actor DemoBackend {
    static let shared = DemoBackend()

    fileprivate struct Profile {
        var model: String?
        var thinking: String?
        var permission: PermissionMode
    }

    /// 一轮对话：prompt + 若干 frame（frame 是拼好的 JSON 片段，transcript 页也是现拼现解码）。
    fileprivate struct DemoTurn {
        let turnID: String
        var promptID: String?
        var prompt: String
        var state: String
        var startedAt: Date
        var endedAt: Date?
        var frames: [String] = []
        var attachments: [TranscriptAttachment] = []
        var steered = false
    }

    private struct DemoQueuedPrompt {
        let promptID: String
        let userMessageID: String
        let body: PromptBody
        let createdAt: Date
    }

    private struct SessionData {
        var profile: Profile
        var turns: [DemoTurn] = []
        /// 服务端队列：运行中经 `POST /prompts` 提交的消息按 FIFO 排队，当前轮结束后自动执行。
        var queuedPrompts: [DemoQueuedPrompt] = []
        /// 已收到、还没到点出现的回复：`readyAt` 之前这一轮是 running，到点后落完。
        var replyReadyAt: Date?
        var seq = 1
    }

    private struct DeviceState {
        var workspaces: [Workspace]
        var sessions: [SessionSummary]
        var data: [String: SessionData] = [:]
    }

    private var states: [String: DeviceState] = [:]
    private var files: [String: Data] = [:]

    func uploadFile(_ bytes: Data, name: String, mediaType: String) -> UploadedFile {
        let id = "demo-file-\(UUID().uuidString)"
        files[id] = bytes
        return UploadedFile(id: id, name: name, mediaType: mediaType, size: bytes.count)
    }

    func attachmentData(_ source: AttachmentSource) throws -> Data {
        let id: String
        switch source {
        case let .file(value), let .sessionMedia(value): id = value
        case .url: throw KapError.api(code: -1, message: "图片不可预览。")
        }
        guard let data = files[id] else { throw KapError.api(code: -1, message: "图片不存在。") }
        return data
    }

    /// 回复延迟这么久出现，让「正在执行…」、运行中插话/排队与 3 秒 Pro 提示都有充足窗口体验。
    private static let replyDelay: TimeInterval = 4.0

    // MARK: 侧栏

    func workspaces(deviceID: String) -> [Workspace] {
        state(for: deviceID).workspaces
    }

    func addWorkspace(deviceID: String, root: String) -> Workspace {
        var state = state(for: deviceID)
        let workspace = DemoData.workspace(
            id: "demo-ws-\(root.hashValue.magnitude)",
            root: root,
            name: nil,
            lastOpenedAt: Date()
        )
        if !state.workspaces.contains(where: { $0.root == root }) {
            state.workspaces.insert(workspace, at: 0)
        }
        states[deviceID] = state
        return state.workspaces.first { $0.root == root } ?? workspace
    }

    /// 假的文件树：`/Users/demo` 下 Projects / Documents，各装两个文件夹。
    func browseFs(path: String) -> FsBrowse {
        let tree: [String: [String]] = [
            "/Users/demo": ["Projects", "Documents"],
            "/Users/demo/Projects": ["sample-project", "my-first-app"],
            "/Users/demo/Documents": ["notes", "archive"],
        ]
        let children = (tree[path] ?? []).map {
            #"{"name":\#(DemoData.quoted($0)),"path":\#(DemoData.quoted("\(path)/\($0)")),"is_dir":true}"#
        }
        let parent = path == DemoData.home ? "null" : DemoData.quoted(DemoData.home)
        return DemoData.decode("""
            {"path":\(DemoData.quoted(path)),"parent":\(parent),"entries":[\(children.joined(separator: ","))]}
            """)
    }

    func sessions(deviceID: String) -> SessionList {
        SessionList(items: state(for: deviceID).sessions, hasMore: false)
    }

    // MARK: 会话

    func transcript(deviceID: String, sessionID: String) -> TranscriptPage {
        materializeReply(deviceID: deviceID, sessionID: sessionID)
        guard let state = states[deviceID], let data = state.data[sessionID] else {
            return DemoData.page(items: [], meta: DemoData.meta(activity: "idle", profile: nil, tokens: 0), seq: 0)
        }
        return DemoData.page(
            items: data.turns.map(DemoData.render),
            attachments: data.turns.flatMap(\.attachments),
            meta: DemoData.meta(
                activity: data.replyReadyAt != nil ? "turn" : "idle",
                profile: data.profile,
                tokens: 1_200 + data.turns.count * 800
            ),
            seq: data.seq
        )
    }

    func status(deviceID: String, sessionID: String) -> SessionRuntimeStatus {
        materializeReply(deviceID: deviceID, sessionID: sessionID)
        let data = states[deviceID]?.data[sessionID]
        let profile = data?.profile
            ?? Profile(model: DemoData.configDefaults.defaultModel, thinking: "low", permission: .auto)
        let busy = data?.replyReadyAt != nil
        let contextTokens = min(1_200 + (data?.turns.count ?? 0) * 800, 200_000)
        return DemoData.decode("""
            {"busy":\(busy),"model":\(DemoData.quoted(profile.model ?? "kimi-code/k3")),\
            "thinking_level":\(DemoData.quoted(profile.thinking ?? "low")),\
            "permission":\(DemoData.quoted(profile.permission.rawValue)),\
            "context_tokens":\(contextTokens),"max_context_tokens":262144,\
            "context_usage":\(Double(contextTokens) / 262144)}
            """)
    }

    func createSession(deviceID: String, workspace: Workspace, agentConfig: AgentConfigPatch) -> SessionSummary {
        var state = state(for: deviceID)
        let session = DemoData.session(
            id: "demo-session-\(UUID().uuidString.prefix(8).lowercased())",
            workspaceID: workspace.id,
            title: nil,
            lastPrompt: nil,
            cwd: workspace.root,
            at: Date()
        )
        state.sessions.insert(session, at: 0)
        state.data[session.id] = SessionData(
            profile: Profile(
                model: agentConfig.model,
                thinking: agentConfig.thinking,
                permission: agentConfig.permissionMode ?? .auto
            )
        )
        states[deviceID] = state
        return session
    }

    func updateProfile(deviceID: String, sessionID: String, patch: AgentConfigPatch) throws -> SessionSummary {
        var state = state(for: deviceID)
        guard var data = state.data[sessionID] else { throw KapError.api(code: -1, message: "会话不存在") }
        if let model = patch.model { data.profile.model = model }
        if let thinking = patch.thinking { data.profile.thinking = thinking }
        if let permission = patch.permissionMode { data.profile.permission = permission }
        state.data[sessionID] = data
        states[deviceID] = state
        guard let session = state.sessions.first(where: { $0.id == sessionID }) else {
            throw KapError.api(code: -1, message: "会话不存在")
        }
        return session
    }

    func renameSession(deviceID: String, sessionID: String, title: String) throws -> SessionSummary {
        var state = state(for: deviceID)
        guard let index = state.sessions.firstIndex(where: { $0.id == sessionID }) else {
            throw KapError.api(code: -1, message: "会话不存在")
        }
        let old = state.sessions[index]
        let renamed = DemoData.session(
            id: old.id, workspaceID: old.workspaceID ?? "", title: title,
            lastPrompt: old.lastPrompt, cwd: old.metadata?.cwd ?? "",
            at: old.createdAt?.date ?? Date()
        )
        state.sessions[index] = renamed
        states[deviceID] = state
        return renamed
    }

    func deleteSession(deviceID: String, sessionID: String) {
        var state = state(for: deviceID)
        state.sessions.removeAll { $0.id == sessionID }
        state.data[sessionID] = nil
        states[deviceID] = state
    }

    func sendPrompt(deviceID: String, sessionID: String, body: PromptBody) -> PromptAccepted {
        materializeReply(deviceID: deviceID, sessionID: sessionID)
        var state = state(for: deviceID)
        guard var data = state.data[sessionID] else {
            return DemoData.decode(#"{"prompt_id":"\#(UUID().uuidString)","status":"accepted"}"#)
        }
        // 运行中收到普通 POST /prompts：与真实 kap-server 一致，进入服务端队列并返回 status="queued"。
        if data.replyReadyAt != nil {
            let promptID = UUID().uuidString
            data.queuedPrompts.append(DemoQueuedPrompt(
                promptID: promptID,
                userMessageID: promptID,
                body: body,
                createdAt: Date()
            ))
            data.seq += 1
            state.data[sessionID] = data
            states[deviceID] = state
            return DemoData.decode("""
                {"prompt_id":"\(promptID)","user_message_id":"\(promptID)","status":"queued"}
                """)
        }
        return launchTurn(deviceID: deviceID, sessionID: sessionID, body: body, promptID: UUID().uuidString, isSteer: false)
    }

    func steerPrompt(deviceID: String, sessionID: String, body: PromptBody) -> PromptAccepted {
        materializeReply(deviceID: deviceID, sessionID: sessionID)
        return launchTurn(deviceID: deviceID, sessionID: sessionID, body: body, promptID: UUID().uuidString, isSteer: true)
    }

    func listPrompts(deviceID: String, sessionID: String) -> PromptListResponse {
        materializeReply(deviceID: deviceID, sessionID: sessionID)
        guard let data = states[deviceID]?.data[sessionID] else {
            return PromptListResponse(active: nil, queued: [])
        }
        let active: ServerPromptItem? = data.turns.last(where: { $0.state == "running" }).map { turn in
            var parts: [ServerPromptItem.ContentPart] = turn.attachments.map { att in
                let isImage = att.mediaType?.hasPrefix("image/") == true
                return ServerPromptItem.ContentPart(type: isImage ? "image" : "file", name: att.name)
            }
            if !turn.prompt.isEmpty {
                parts.append(ServerPromptItem.ContentPart(type: "text", text: turn.prompt))
            }
            return ServerPromptItem(
                promptID: turn.promptID ?? turn.turnID,
                userMessageID: turn.promptID,
                status: "running",
                content: parts,
                createdAt: FlexibleDate(date: turn.startedAt)
            )
        }
        let queued = data.queuedPrompts.map { item -> ServerPromptItem in
            let parts = item.body.content.map { part -> ServerPromptItem.ContentPart in
                switch part {
                case let .text(value):
                    ServerPromptItem.ContentPart(type: "text", text: value)
                case let .image(file):
                    ServerPromptItem.ContentPart(type: "image", name: file.name)
                case let .file(file):
                    ServerPromptItem.ContentPart(type: "file", name: file.name)
                }
            }
            return ServerPromptItem(
                promptID: item.promptID,
                userMessageID: item.userMessageID,
                status: "queued",
                content: parts,
                createdAt: FlexibleDate(date: item.createdAt)
            )
        }
        return PromptListResponse(active: active, queued: queued)
    }

    func steerQueuedPrompts(deviceID: String, sessionID: String, promptIDs: [String]) {
        materializeReply(deviceID: deviceID, sessionID: sessionID)
        var state = state(for: deviceID)
        guard var data = state.data[sessionID] else { return }
        let requested = Set(promptIDs)
        var matched: [DemoQueuedPrompt] = []
        data.queuedPrompts.removeAll { item in
            if requested.contains(item.promptID) {
                matched.append(item)
                return true
            }
            return false
        }
        guard !matched.isEmpty else { return }
        state.data[sessionID] = data
        states[deviceID] = state
        for item in matched {
            _ = launchTurn(
                deviceID: deviceID,
                sessionID: sessionID,
                body: item.body,
                promptID: item.promptID,
                isSteer: true
            )
        }
    }

    private func launchTurn(
        deviceID: String,
        sessionID: String,
        body: PromptBody,
        promptID: String,
        isSteer: Bool,
        at now: Date = Date()
    ) -> PromptAccepted {
        var state = state(for: deviceID)
        guard var data = state.data[sessionID] else {
            return DemoData.decode(#"{"prompt_id":"\#(promptID)","status":"running"}"#)
        }
        var interruptedActiveTurn = false
        if data.replyReadyAt != nil,
           let runningIndex = data.turns.lastIndex(where: { $0.state == "running" }) {
            let prevTurn = data.turns[runningIndex]
            interruptedActiveTurn = isSteer
            if isSteer {
                data.turns[runningIndex].frames = [
                    DemoData.textFrame(
                        id: "\(prevTurn.turnID).f1",
                        text: "已收到你的插话，正在按最新要求继续处理…"
                    ),
                ]
            } else {
                data.turns[runningIndex].frames = [
                    DemoData.textFrame(
                        id: "\(prevTurn.turnID).f1",
                        text: DemoData.reply(to: prevTurn.prompt)
                    ),
                ]
            }
            data.turns[runningIndex].state = "completed"
            data.turns[runningIndex].endedAt = now
            data.replyReadyAt = nil
        }

        appendRunningTurn(to: &data, state: &state, sessionID: sessionID, body: body, promptID: promptID, steered: interruptedActiveTurn, at: now)
        state.data[sessionID] = data
        states[deviceID] = state
        return DemoData.decode("""
            {"prompt_id":"\(promptID)","user_message_id":"\(promptID)","status":"running"}
            """)
    }

    private func appendRunningTurn(
        to data: inout SessionData,
        state: inout DeviceState,
        sessionID: String,
        body: PromptBody,
        promptID: String,
        steered: Bool,
        at now: Date
    ) {
        let text = body.content.compactMap { part -> String? in
            if case let .text(value) = part { return value }
            return nil
        }.joined(separator: "\n")
        let display = text.isEmpty ? "［附件］" : text
        // 消息里带的配置就是这一轮用的配置（与网页端 submitPrompt 一致）。
        if let model = body.model { data.profile.model = model }
        if let thinking = body.thinking { data.profile.thinking = thinking }
        if let permission = body.permissionMode { data.profile.permission = permission }

        let ordinal = data.turns.count + 1
        let turnID = "t_\(ordinal)"
        let attachments = body.content.enumerated().compactMap { index, part -> TranscriptAttachment? in
            let file: UploadedFile
            switch part {
            case let .image(value), let .file(value): file = value
            case .text: return nil
            }
            return TranscriptAttachment(
                attachmentId: "\(turnID).att\(index)", mediaType: file.mediaType,
                name: file.name, size: file.size,
                source: .object(["kind": .string("file"), "fileId": .string(file.id)])
            )
        }
        data.turns.append(DemoTurn(
            turnID: turnID,
            promptID: promptID,
            prompt: text,
            state: "running",
            startedAt: now,
            attachments: attachments,
            steered: steered
        ))
        data.replyReadyAt = now.addingTimeInterval(Self.replyDelay)
        data.seq += 1

        // 侧栏标题跟着最后一条 prompt 走（与真机的 displayTitle 规则一致）。
        if let index = state.sessions.firstIndex(where: { $0.id == sessionID }) {
            let old = state.sessions[index]
            state.sessions[index] = DemoData.session(
                id: old.id, workspaceID: old.workspaceID ?? "", title: old.title,
                lastPrompt: display, cwd: old.metadata?.cwd ?? "",
                at: old.createdAt?.date ?? now
            )
        }
    }

    func undo(deviceID: String, sessionID: String, count: Int) {
        var state = state(for: deviceID)
        guard var data = state.data[sessionID] else { return }
        // 演示模式每轮都是用户消息：从尾部抹掉 count 轮即可。
        data.turns.removeLast(min(count, data.turns.count))
        data.replyReadyAt = nil
        data.seq += 1
        state.data[sessionID] = data
        states[deviceID] = state
    }

    func activateSkill(
        deviceID: String,
        sessionID: String,
        name: String,
        args: String?,
        attachments: [PromptBody.Part],
        promptID: String? = nil
    ) -> SkillActivationResponse {
        let trimmedArgs = args?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let promptText = trimmedArgs.isEmpty ? "/\(name)" : "/\(name) \(trimmedArgs)"
        let parts: [PromptBody.Part] = [.text(promptText)] + attachments
        var body = PromptBody(content: parts, model: nil, thinking: nil, permissionMode: nil)
        if let promptID, !promptID.isEmpty {
            body.submissionID = promptID
        }
        let accepted = sendPrompt(
            deviceID: deviceID,
            sessionID: sessionID,
            body: body
        )
        return SkillActivationResponse(
            activated: true,
            skillName: name,
            promptID: accepted.promptID ?? promptID
        )
    }

    func abort(deviceID: String, sessionID: String) {
        var state = state(for: deviceID)
        guard var data = state.data[sessionID], data.replyReadyAt != nil else { return }
        if let last = data.turns.indices.last, data.turns[last].state == "running" {
            data.turns[last].state = "cancelled"
            data.turns[last].endedAt = Date()
        }
        data.replyReadyAt = nil
        data.seq += 1
        state.data[sessionID] = data
        states[deviceID] = state
    }

    // MARK: 回复落地

    /// 到点的回复把 running 的那一轮补完：思考 + 正文，turn 完成；若服务端队列非空则自动推进下一条。
    private func materializeReply(deviceID: String, sessionID: String) {
        guard var state = states[deviceID],
              var data = state.data[sessionID] else { return }
        let now = Date()
        var changed = false
        while let readyAt = data.replyReadyAt,
              now >= readyAt,
              let index = data.turns.indices.last,
              data.turns[index].state == "running" {
            let text = data.turns[index].prompt
            let turnID = data.turns[index].turnID
            let steered = data.turns[index].steered
            let replyText = steered
                ? "已收到你的插话「\(text)」，已按最新要求调整并处理完成！"
                : DemoData.reply(to: text)
            data.turns[index].frames = [
                DemoData.thinkingFrame(
                    id: "\(turnID).f1",
                    text: steered
                        ? "用户在执行过程中插话补充了「\(text)」。我立刻调整思路并给出回复。"
                        : "对方在体验模式里说了「\(text)」。这里没有真正的模型在背后，我只需要友好地回应。"
                ),
                DemoData.textFrame(
                    id: "\(turnID).f2",
                    text: replyText
                ),
            ]
            data.turns[index].state = "completed"
            data.turns[index].endedAt = readyAt
            data.replyReadyAt = nil
            data.seq += 1
            changed = true

            if !data.queuedPrompts.isEmpty {
                let next = data.queuedPrompts.removeFirst()
                appendRunningTurn(
                    to: &data,
                    state: &state,
                    sessionID: sessionID,
                    body: next.body,
                    promptID: next.promptID,
                    steered: false,
                    at: readyAt
                )
            }
        }
        guard changed else { return }
        state.data[sessionID] = data
        states[deviceID] = state
    }

    // MARK: 播种

    private func state(for deviceID: String) -> DeviceState {
        if let existing = states[deviceID] { return existing }
        let seeded = Self.seed(deviceID: deviceID)
        states[deviceID] = seeded
        return seeded
    }

    private static func seed(deviceID: String) -> DeviceState {
        let now = Date()
        let defaultProfile = Profile(
            model: DemoData.configDefaults.defaultModel, thinking: "low", permission: .auto
        )

        /// 一轮已完成的对话：prompt + 给定的 frame 列表。
        func turn(_ ordinal: Int, _ prompt: String, _ frames: [String], at date: Date) -> DemoTurn {
            DemoTurn(
                turnID: "t_\(ordinal)", prompt: prompt, state: "completed",
                startedAt: date, endedAt: date.addingTimeInterval(6), frames: frames
            )
        }

        switch deviceID {
        case "demo-macbook-pro":
            let sample = DemoData.workspace(
                id: "demo-ws-sample", root: "/Users/demo/Projects/sample-project", name: "示例项目",
                lastOpenedAt: now.addingTimeInterval(-300)
            )
            let app = DemoData.workspace(
                id: "demo-ws-app", root: "/Users/demo/Projects/my-first-app", name: "我的第一个 App",
                lastOpenedAt: now.addingTimeInterval(-7200)
            )
            let intro = DemoData.session(
                id: "demo-session-intro", workspaceID: sample.id, title: "介绍一下这个项目",
                lastPrompt: "帮我看看这个项目是做什么的", cwd: sample.root,
                at: now.addingTimeInterval(-300)
            )
            let copy = DemoData.session(
                id: "demo-session-copy", workspaceID: sample.id, title: "写一版落地页文案",
                lastPrompt: "给这个产品写一版落地页文案", cwd: sample.root,
                at: now.addingTimeInterval(-1800)
            )
            let crash = DemoData.session(
                id: "demo-session-crash", workspaceID: app.id, title: "修复启动崩溃",
                lastPrompt: "App 启动就闪退，帮我查查", cwd: app.root,
                at: now.addingTimeInterval(-7200)
            )
            var state = DeviceState(workspaces: [sample, app], sessions: [intro, copy, crash])
            state.data[intro.id] = SessionData(
                profile: defaultProfile,
                turns: [
                    turn(1, "帮我看看这个项目是做什么的", [
                        DemoData.thinkingFrame(
                            id: "t_1.f1",
                            text: "用户想了解这个项目。我先读一下 README，再看看目录结构。"
                        ),
                        DemoData.toolFrame(
                            id: "t_1.f2", callID: "t_1.c1", name: "read",
                            input: #"{"file_path":"/Users/demo/Projects/sample-project/README.md"}"#,
                            output: "# Sample Project\n\n一个演示用的 iOS 客户端，SwiftUI + Swift 6。"
                        ),
                        DemoData.toolFrame(
                            id: "t_1.f3", callID: "t_1.c2", name: "bash",
                            input: #"{"command":"ls /Users/demo/Projects/sample-project"}"#,
                            output: "README.md\nSources\nTests"
                        ),
                        DemoData.textFrame(
                            id: "t_1.f4",
                            text: "这是一个**演示项目**：一个用 SwiftUI 写的 iOS 客户端。\n\n- `Sources/` 是 App 主体代码\n- `Tests/` 是单元测试\n\n想深入哪一块，跟我说一声就行。"
                        ),
                    ], at: now.addingTimeInterval(-290)),
                ]
            )
            state.data[copy.id] = SessionData(
                profile: defaultProfile,
                turns: [
                    turn(1, "给这个产品写一版落地页文案", [
                        DemoData.textFrame(
                            id: "t_1.f1",
                            text: "主标题：**把 Kimi Code 装进口袋**\n\n副标题：在手机上随时查看进度、批准操作，让 Agent 替你干活。"
                        ),
                    ], at: now.addingTimeInterval(-1790)),
                ]
            )
            state.data[crash.id] = SessionData(
                profile: defaultProfile,
                turns: [
                    turn(1, "App 启动就闪退，帮我查查", [
                        DemoData.textFrame(
                            id: "t_1.f1",
                            text: "看了崩溃日志，是 `AppModel` 在 `init` 里访问了还没初始化的 Keychain。把这次访问挪到首次使用时就好了。"
                        ),
                    ], at: now.addingTimeInterval(-7190)),
                ]
            )
            return state

        case "demo-mac-studio":
            let notes = DemoData.workspace(
                id: "demo-ws-notes", root: "/Users/demo/Documents/notes", name: "工作笔记",
                lastOpenedAt: now.addingTimeInterval(-3600)
            )
            let weekly = DemoData.session(
                id: "demo-session-weekly", workspaceID: notes.id, title: "整理这周的工作笔记",
                lastPrompt: "把这周的笔记整理成一份摘要", cwd: notes.root,
                at: now.addingTimeInterval(-3600)
            )
            var state = DeviceState(workspaces: [notes], sessions: [weekly])
            state.data[weekly.id] = SessionData(
                profile: defaultProfile,
                turns: [
                    turn(1, "把这周的笔记整理成一份摘要", [
                        DemoData.textFrame(
                            id: "t_1.f1",
                            text: "本周要点：\n\n- 完成了登录流程的收尾\n- 演示模式的数据已全部就位\n- 下周准备联调真机"
                        ),
                    ], at: now.addingTimeInterval(-3590)),
                ]
            )
            return state

        default:
            // 离线设备（或未播种的设备）是空壳：不会被选中，给一份空数据兜底。
            return DeviceState(workspaces: [], sessions: [])
        }
    }
}

// MARK: - 静态演示数据

/// 模型 / 用量 / 用户这类全局数据，以及把 JSON 片段变成模型的小工具。
/// 模型类型都是只有 Decodable 的（对齐服务端响应），所以演示数据也用 JSON 解码出来，省得另写一套构造器。
private enum DemoData {
    static func decode<T: Decodable>(_ json: String) -> T {
        do {
            return try JSONDecoder().decode(T.self, from: Data(json.utf8))
        } catch {
            preconditionFailure("演示数据 JSON 有误：\(error)\n\(json)")
        }
    }

    /// 把任意字符串转成 JSON 字符串字面量（带引号、已转义），拼 JSON 片段用。
    static func quoted(_ value: String) -> String {
        let data = (try? JSONEncoder().encode(value)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    static func iso(_ date: Date) -> String {
        date.formatted(.iso8601)
    }

    static let home = "/Users/demo"

    // MARK: 全局数据

    static let models: [ModelInfo] = decode("""
        [
          {"provider":"managed:kimi-code","model":"kimi-code/k3","display_name":"K3.1 Pro",\
        "max_context_size":262144,"capabilities":["thinking","always_thinking","image_in","tool_use"],\
        "support_efforts":["low","medium","high"],"default_effort":"low"},
          {"provider":"managed:kimi-code","model":"kimi-code/k2.5","display_name":"K2.5",\
        "max_context_size":131072,"capabilities":["thinking","always_thinking","image_in","tool_use"]},
          {"provider":"my-provider","model":"my-provider/my-model","display_name":"My Model",\
        "max_context_size":131072,"capabilities":["thinking","tool_use"]}
        ]
        """)

    static let configDefaults: ServerConfigDefaults = decode(
        #"{"default_model":"kimi-code/k3","default_permission_mode":"auto","thinking":{"enabled":true,"effort":"low"}}"#
    )

    static let provider: ProviderItem = decode("""
        {"id":"managed:kimi-code","type":"kimi","has_api_key":true,"status":"connected",\
        "models":[\(models.map { quoted($0.model) }.joined(separator: ","))]}
        """)

    static let readOnly = KapError.api(code: -1, message: "体验模式下不能修改模型配置。登录后可以管理电脑上的模型供应商。")

    static let usage: PlanUsage = decode("""
        {"quota":{"usages":{"limit5h":{"usedRatio":0.42,"resetAt":"\(iso(Date().addingTimeInterval(3_600)))"},\
        "limit7d":{"usedRatio":0.57,"resetAt":"\(iso(Date().addingTimeInterval(3 * 86_400)))"},\
        "monthTotal":{"usedRatio":0.63}}}}
        """)

    static let user: KimiUser = decode(#"{"nickname":"体验用户"}"#)

    /// 体验模式会话目录里的假文件树：相对路径 → 子项（名字以 / 结尾的是文件夹）。
    private static let fileTree: [String: [(name: String, size: Int)]] = [
        ".": [("src/", 3), ("docs/", 2), ("README.md", 1_284), ("package.json", 612), (".gitignore", 48)],
        "src": [("components/", 2), ("main.ts", 2_310), ("utils.ts", 874)],
        "src/components": [("Button.vue", 1_120), ("Header.vue", 1_960)],
        "docs": [("guide.md", 4_096), ("empty.md", 0)],
    ]

    private static let fileContents: [String: String] = [
        "README.md": """
            # Sample Project

            一个演示用的远程工作区。这里的文件内容来自体验模式的内存数据，不会连接任何电脑。

            ## 文件预览

            - 点文件夹可以逐层进入
            - 点文件可以查看内容
            - 长按文本可以复制
            """,
        "package.json": """
            {
              "name": "sample-project",
              "version": "1.0.0",
              "private": true,
              "scripts": {
                "dev": "vite",
                "build": "vite build"
              }
            }
            """,
        ".gitignore": "node_modules/\n.DS_Store\ndist/\n",
        "src/main.ts": """
            import { createApp } from 'vue'
            import App from './App.vue'

            createApp(App).mount('#app')
            """,
        "src/utils.ts": """
            export function greet(name: string): string {
              return `Hello, ${name}!`
            }
            """,
        "src/components/Button.vue": """
            <template>
              <button type="button"><slot /></button>
            </template>
            """,
        "src/components/Header.vue": """
            <template>
              <header><h1>Sample Project</h1></header>
            </template>
            """,
        "docs/guide.md": """
            # 使用指南

            从对话右上角打开文件列表，再选择任意文本文件。
            """,
        "docs/empty.md": "",
    ]

    static func files(at path: String) -> FsList {
        let items = (fileTree[path] ?? []).map { item in
            let isDir = item.name.hasSuffix("/")
            let name = isDir ? String(item.name.dropLast()) : item.name
            let rel = path == "." ? name : "\(path)/\(name)"
            let tail = isDir ? #""kind":"directory","child_count":\#(item.size)"# : #""kind":"file","size":\#(item.size)"#
            return #"{"path":\#(quoted(rel)),"name":\#(quoted(name)),"modified_at":"2026-01-01T00:00:00Z",\#(tail)}"#
        }
        return decode(#"{"items":[\#(items.joined(separator: ","))],"truncated":false}"#)
    }

    static func readFile(at path: String) throws -> FsContent {
        let content = try text(at: path)
        return decode("""
            {"path":\(quoted(path)),"content":\(quoted(content)),"encoding":"utf-8",\
            "size":\(content.utf8.count),"truncated":false,"is_binary":false}
            """)
    }

    static func downloadFile(at path: String) throws -> URL {
        let content = try text(at: path)
        let destination = try PreviewStorage.makeDestination(for: path)
        try Data(content.utf8).write(to: destination)
        return destination
    }

    private static func text(at path: String) throws -> String {
        guard let content = fileContents[path] else {
            throw KapError.api(code: KapErrorCode.fileNotFound, message: "文件不存在")
        }
        return content
    }

    static let fsHome: FsHome = decode("""
        {"home":"\(home)","recent_roots":[\
        "\(home)/Projects/sample-project",\
        "\(home)/Projects/my-first-app",\
        "\(home)/Documents/notes"]}
        """)

    // MARK: 侧栏条目

    static func workspace(id: String, root: String, name: String?, lastOpenedAt: Date) -> Workspace {
        decode("""
            {"id":\(quoted(id)),"root":\(quoted(root)),"name":\(name.map(quoted) ?? "null"),\
            "last_opened_at":"\(iso(lastOpenedAt))"}
            """)
    }

    static func session(
        id: String,
        workspaceID: String,
        title: String?,
        lastPrompt: String?,
        cwd: String,
        at date: Date
    ) -> SessionSummary {
        decode("""
            {"id":\(quoted(id)),"workspace_id":\(quoted(workspaceID)),\
            "title":\(title.map(quoted) ?? "null"),"last_prompt":\(lastPrompt.map(quoted) ?? "null"),\
            "created_at":"\(iso(date))","updated_at":"\(iso(date))",\
            "busy":false,"pending_interaction":"none","metadata":{"cwd":\(quoted(cwd))}}
            """)
    }

    // MARK: transcript 片段

    /// 一轮对话 → transcript 页的 item JSON。frame 全放在一个 step 里。
    static func render(_ turn: DemoBackend.DemoTurn) -> String {
        let step: String
        if turn.frames.isEmpty {
            step = "[]"
        } else {
            step = """
                [{"stepId":"\(turn.turnID).s1","turnId":"\(turn.turnID)","ordinal":1,"state":"completed",\
                "startedAt":"\(iso(turn.startedAt))","endedAt":"\(iso(turn.endedAt ?? turn.startedAt))",\
                "usage":{"inputOther":1200,"output":300,"inputCacheRead":600,"inputCacheCreation":100},\
                "frames":[\(turn.frames.joined(separator: ","))]}]
                """
        }
        let ended = turn.endedAt.map { #""endedAt":"\#(iso($0))""# } ?? ""
        let duration = turn.endedAt.map { #","durationMs":\#(Int($0.timeIntervalSince(turn.startedAt) * 1000))"# } ?? ""
        return """
            {"kind":"turn","turnId":"\(turn.turnID)","ordinal":\(Int(turn.turnID.dropFirst(2)) ?? 1),\
            "triggerPromptId":\(turn.promptID.map(quoted) ?? "null"),\
            "attachmentIds":[\(turn.attachments.map { quoted($0.attachmentId) }.joined(separator: ","))],\
            "state":"\(turn.state)","prompt":\(quoted(turn.prompt)),\
            "startedAt":"\(iso(turn.startedAt))"\(ended.isEmpty ? "" : "," + ended)\(duration),\
            "steps":\(step)}
            """
    }

    static func page(items: [String], attachments: [TranscriptAttachment] = [], meta: String, seq: Int) -> TranscriptPage {
        let media = attachments.map { attachment in
            let source = attachment.source.flatMap { value in
                (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) }
            } ?? "null"
            return """
            {"attachmentId":\(quoted(attachment.attachmentId)),"mediaType":\(quoted(attachment.mediaType ?? "")),\
            "name":\(quoted(attachment.name ?? "")),"size":\(attachment.size ?? 0),\
            "source":\(source)}
            """
        }.joined(separator: ",")
        return decode("""
            {"items":[\(items.joined(separator: ","))],"tasks":[],"interactions":[],\
            "attachments":[\(media)],"prompts":[],"meta":\(meta),"has_more":false,"seq":\(seq)}
            """)
    }

    /// `meta.agent` 随正文一起推：模型 / 模型用量 / 思考强度 / 权限 / 上下文圈都从这里读。
    static func meta(activity: String, profile: DemoBackend.Profile?, tokens: Int) -> String {
        let model = profile?.model ?? "kimi-code/k3"
        let effort = profile?.thinking ?? "low"
        let permission = (profile?.permission ?? .auto).rawValue
        return """
            {"activity":"\(activity)","agent":{"model":\(quoted(model)),\
            "thinkingEffort":\(quoted(effort)),"permission":\(quoted(permission)),\
            "usage":{"byModel":{\(quoted(model)):{"inputOther":0,"output":0,"inputCacheRead":0,"inputCacheCreation":0}}},\
            "contextTokens":\(tokens),"maxContextTokens":262144,\
            "contextUsage":\(Double(tokens) / 262144)}}
            """
    }

    static func thinkingFrame(id: String, text: String) -> String {
        #"{"kind":"thinking","frameId":"\#(id)","text":\#(quoted(text))}"#
    }

    static func textFrame(id: String, text: String) -> String {
        #"{"kind":"text","frameId":"\#(id)","role":"assistant","text":\#(quoted(text))}"#
    }

    /// `input` 是已经拼好的 JSON 片段（对象），`output` 是纯文本。
    static func toolFrame(id: String, callID: String, name: String, input: String, output: String) -> String {
        #"{"kind":"tool","frameId":"\#(id)","toolCallId":"\#(callID)","name":"\#(name)","state":"done","input":\#(input),"output":\#(quoted(output))}"#
    }
}

extension DemoData {
    static let skills: [SkillInfo] = [
        SkillInfo(
            name: "code-review",
            description: "审查当前分支代码改动，检查潜在 Bug、并发隐患与代码规范",
            path: "/Users/demo/Projects/sample-project/.kimi/skills/code-review/SKILL.md",
            source: "project",
            type: nil,
            disableModelInvocation: false,
            scopes: ["tui", "web"]
        ),
        SkillInfo(
            name: "explain-arch",
            description: "梳理当前项目的模块边界、数据流与核心入口文件",
            path: "/Users/demo/Projects/sample-project/.kimi/skills/explain-arch/SKILL.md",
            source: "project",
            type: nil,
            disableModelInvocation: false,
            scopes: ["tui", "web"]
        ),
        SkillInfo(
            name: "unit-tests",
            description: "为近期修改的核心函数补齐边界条件单元测试并运行验证",
            path: "/Users/demo/.kimi-code/skills/unit-tests/SKILL.md",
            source: "user",
            type: nil,
            disableModelInvocation: false,
            scopes: ["tui", "web"]
        ),
        SkillInfo(
            name: "release-notes",
            description: "汇总最近提交记录，生成适合 App Store 与 GitHub 的中文更新日志",
            path: "/Users/demo/.kimi-code/skills/release-notes/SKILL.md",
            source: "user",
            type: nil,
            disableModelInvocation: false,
            scopes: ["tui", "web"]
        ),
        SkillInfo(
            name: "commit",
            description: "按约定式提交规范整理暂存区改动并生成清晰的 Commit Message",
            path: "builtin://commit",
            source: "builtin",
            type: nil,
            disableModelInvocation: false,
            scopes: ["tui", "web"]
        ),
    ]

    static func reply(to text: String) -> String {
        #if DEBUG
        // 调试 Markdown / LaTeX 渲染：发「md」回一段样例。
        if text.lowercased() == "md" { return markdownSample }
        #endif
        if text.hasPrefix("/") {
            let trimmed = String(text.dropFirst())
            let parts = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            if let skillName = parts.first {
                let extra = parts.count > 1 ? "\n\n附加说明：「\(parts[1])」" : ""
                return "已激活技能 **`/\(skillName)`**，正在按照该技能的指令规范为你处理。\(extra)\n\n（当前为本地体验模式，登录 Kimi 账号并连接电脑即可执行真实的电脑端技能。）"
            }
        }
        return "看起来你输入了「\(text)」，很高兴认识你，来和我交流体验吧！"
    }

    private static let markdownSample = #"""
## 二次方程

方程 $ax^2 + bx + c = 0$ 的解是 \(x = \frac{-b \pm \sqrt{b^2-4ac}}{2a}\)，价格 $5 和 $10 不是公式。

$$\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}$$

跨行的块级公式：

$$
A = \begin{pmatrix} 1 & 2 \\ 3 & 4 \end{pmatrix}, \quad \sum_{k=1}^{n} k = \frac{n(n+1)}{2}
$$

\[ f(x) = \begin{cases} x^2 & x \ge 0 \\ -x & x < 0 \end{cases} \]

很长的公式横向滚动：$$e^{i\pi} + 1 = 0$$ 这种写在句子里的按行内排。

$$\mathcal{L}(\theta) = -\frac{1}{N}\sum_{i=1}^{N}\left[y_i \log \hat{y}_i + (1-y_i)\log(1-\hat{y}_i)\right] + \lambda \lVert \theta \rVert_2^2$$

**粗体里的 $x_i^2$** 和 `代码里的 $x$` 不同。

常用派生式（1.7.3 不认、靠替换的写法）：

- 地表重力加速度 $g = \dfrac{GM}{R^2}$
- 圆轨道速度 $v = \sqrt{\dfrac{GM}{r}}$，逃逸速度 $v_e = \sqrt{\dfrac{2GM}{r}}$
- 引力势能 $U = -\dfrac{Gm_1m_2}{r}$（取无穷远为零）
- $\operatorname{argmax}_x f(x)$、$a \equiv b \pmod{n}$、$x \in \R$、$A \overset{f}{\to} B$
- 答案 $\boxed{42}$，范数 $\lVert x \rVert_2$

- **粗体**、*斜体*、~~删除线~~、`行内代码`
- 嵌套列表
  - 第二层 $\alpha + \beta$
1. 有序一
2. 有序二

> 引用里的公式 $E = mc^2$

| 符号 | 含义 |
|:---|---:|
| $\sum$ | 求和 |
| `\int` | 积分 |

```swift
let x = pow(2.0, 10) // $不是公式$
```

---

[链接](https://example.com)
"""#
}
