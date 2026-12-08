import Foundation

/// 会话后端。登录后真机走 `KapClient`（relay → 电脑）；体验模式走 `DemoClient`（纯内存，不连任何服务器）。
protocol KapServicing: Sendable {
    // 侧栏 / 元信息
    func serverMeta() async throws -> ServerMeta?
    func workspaces() async throws -> [Workspace]
    func addWorkspace(root: String) async throws -> Workspace
    func browseFs(_ path: String) async throws -> FsBrowse
    func fsHome() async throws -> FsHome
    func listFiles(_ sessionID: String, path: String) async throws -> FsList
    func readFile(_ sessionID: String, path: String) async throws -> FsContent
    func downloadFile(_ sessionID: String, path: String) async throws -> URL
    func sessions(pageSize: Int) async throws -> SessionList
    func models() async throws -> [ModelInfo]
    func configDefaults() async throws -> ServerConfigDefaults
    /// 改电脑上的新会话默认值（默认模型 / 权限 / 思考）。
    func updateConfig(_ patch: ServerConfigPatch) async throws -> ServerConfigDefaults

    // 模型供应商（模型面板 ⚙︎）
    func providers() async throws -> [ProviderItem]
    func provider(_ id: String) async throws -> ProviderItem
    func configModels() async throws -> [ConfigModelEntry]
    func createProvider(_ body: ProviderWriteBody) async throws
    func replaceProvider(_ id: String, body: ProviderWriteBody) async throws
    func deleteProvider(_ id: String) async throws
    func refreshProvider(_ id: String) async throws
    func catalogProviders() async throws -> [CatalogProvider]
    func importCatalogProvider(catalogID: String, id: String?, apiKey: String, baseURL: String?) async throws
    func usage() async throws -> PlanUsage
    func userInfo() async throws -> KimiUser?

    // 会话
    func status(_ sessionID: String) async throws -> SessionRuntimeStatus
    @discardableResult
    func updateProfile(_ sessionID: String, agentConfig: AgentConfigPatch) async throws -> SessionSummary
    @discardableResult
    func renameSession(_ sessionID: String, title: String) async throws -> SessionSummary
    func deleteSession(_ sessionID: String) async throws
    func transcript(_ sessionID: String, pageSize: Int, beforeTurn: String?) async throws -> TranscriptPage
    func transcript(
        _ sessionID: String, pageSize: Int, beforeTurn: String?, beforeOrdinal: Int?
    ) async throws -> TranscriptPage
    func undo(_ sessionID: String, count: Int) async throws
    func undo(_ sessionID: String, turnID: String) async throws
    func createSession(in workspace: Workspace, agentConfig: AgentConfigPatch) async throws -> SessionSummary

    // 发任务 / 打断
    func sendPrompt(_ body: PromptBody, to sessionID: String) async throws -> PromptAccepted
    func uploadFile(_ data: Data, name: String, mediaType: String) async throws -> UploadedFile
    func attachmentData(_ source: AttachmentSource, sessionID: String) async throws -> Data
    func abort(_ sessionID: String) async throws

    // Skills
    func sessionSkills(_ sessionID: String) async throws -> [SkillInfo]
    func workspaceSkills(_ workspaceID: String) async throws -> [SkillInfo]
    @discardableResult
    func activateSkill(
        _ name: String,
        in sessionID: String,
        args: String?,
        attachments: [PromptBody.Part]
    ) async throws -> SkillActivationResponse

    // 权限确认 / 提问
    /// 2.7+ 统一的 pending interactions 列表。旧版与体验模式默认抛出 404 走旧接口或 WS 帧。
    func pendingInteractions(_ sessionID: String) async throws -> PendingInteractionList
    func pendingApprovals(_ sessionID: String) async throws -> ApprovalList
    func resolve(approval approvalID: String, in sessionID: String, with decision: ApprovalDecisionBody) async throws -> Bool
    func pendingQuestions(_ sessionID: String) async throws -> QuestionList
    func answer(question questionID: String, in sessionID: String, with body: QuestionAnswerBody) async throws -> Bool
    func dismiss(question questionID: String, in sessionID: String) async throws
    /// 2.4+ 的统一 interaction 回写。默认回退到旧接口，体验模式无需实现新协议。
    func resolveInteraction(approval approvalID: String, in sessionID: String, with decision: ApprovalDecisionBody) async throws -> Bool
    func answerInteraction(question questionID: String, in sessionID: String, with body: QuestionAnswerBody) async throws -> Bool
    func dismissInteraction(question questionID: String, in sessionID: String) async throws
}

extension KapClient: KapServicing {}

extension KapServicing {
    func serverMeta() async throws -> ServerMeta? { nil }

    func pendingInteractions(_: String) async throws -> PendingInteractionList {
        throw KapError.http(status: 404, body: "")
    }

    func attachmentData(_ source: AttachmentSource, sessionID: String) async throws -> Data {
        throw KapError.api(code: -1, message: "图片暂时无法预览。")
    }

    func sessions() async throws -> SessionList {
        try await sessions(pageSize: 100)
    }

    func transcript(_ sessionID: String) async throws -> TranscriptPage {
        try await transcript(sessionID, pageSize: 30, beforeTurn: nil)
    }

    func transcript(_ sessionID: String, beforeTurn: String?) async throws -> TranscriptPage {
        try await transcript(sessionID, pageSize: 30, beforeTurn: beforeTurn)
    }

    func transcript(
        _ sessionID: String, pageSize: Int, beforeTurn: String?, beforeOrdinal _: Int?
    ) async throws -> TranscriptPage {
        try await transcript(sessionID, pageSize: pageSize, beforeTurn: beforeTurn)
    }

    func undo(_ sessionID: String, turnID _: String) async throws {
        try await undo(sessionID, count: 1)
    }

    func resolveInteraction(approval approvalID: String, in sessionID: String, with decision: ApprovalDecisionBody) async throws -> Bool {
        try await resolve(approval: approvalID, in: sessionID, with: decision)
    }

    func answerInteraction(question questionID: String, in sessionID: String, with body: QuestionAnswerBody) async throws -> Bool {
        try await answer(question: questionID, in: sessionID, with: body)
    }

    func dismissInteraction(question questionID: String, in sessionID: String) async throws {
        try await dismiss(question: questionID, in: sessionID)
    }
}
