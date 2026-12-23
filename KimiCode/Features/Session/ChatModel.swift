import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

/// composer 上那一排的选择：权限模式 / 模型 / 思考。新会话默认跟随电脑端 `/config` 配置。
struct ComposerConfig: Codable, Equatable, Sendable {
    var permission: PermissionMode
    var modelID: String?
    /// 请求里的 `thinking`：强度名（`low`…）或 `on` / `off`。字段名沿用旧的，免得丢掉已存的选择。
    var effort: String?

    var patch: AgentConfigPatch {
        AgentConfigPatch(model: modelID, thinking: effort, permissionMode: permission)
    }

    /// 由服务端默认配置解析新会话的初始 composer 配置（未设默认权限时与网页端一致按 `.manual`）。
    static func resolved(
        models: [ModelInfo],
        defaultModelID: String?,
        defaultThinking: ServerConfigDefaults.ThinkingConfig?,
        defaultPermissionMode: PermissionMode?
    ) -> ComposerConfig {
        let model = defaultModelID.flatMap { id in models.first { $0.model == id } } ?? models.first
        return ComposerConfig(
            permission: defaultPermissionMode ?? .manual,
            modelID: model?.model,
            effort: model.map { ServerConfigDefaults.thinkingOption(defaultThinking, for: $0) }
        )
    }
}

/// 服务端排队中的消息（来自 `GET /sessions/{id}/prompts`，含提交中的短暂本地占位项）。
struct QueuedPrompt: Identifiable, Hashable, Sendable {
    /// 服务端 `prompt_id`（本地提交中尚未拿到回执时为临时占位 id）。
    let id: String
    /// 提取出的正文文本（已去除首尾空白；纯附件消息可能为空）。
    let text: String
    /// 附件数量（图片 / 文件 / 视频）。
    let attachmentCount: Int
    /// 可选技能名（不含前导 `/`）。
    let skillName: String?
    let createdAt: Date?
    /// `true` 表示 `PUT /prompts/{id}` 仍在上传/发送中，尚未拿到服务端 `prompt_id`。
    let isPending: Bool
    private let fallbackAttachmentSummary: String?

    init(
        id: String,
        text: String,
        attachmentCount: Int = 0,
        skillName: String? = nil,
        createdAt: Date? = nil,
        isPending: Bool = false,
        fallbackAttachmentSummary: String? = nil
    ) {
        self.id = id
        self.text = text
        self.attachmentCount = attachmentCount
        self.skillName = skillName
        self.createdAt = createdAt
        self.isPending = isPending
        self.fallbackAttachmentSummary = fallbackAttachmentSummary
    }

    /// 供队列管理页展示的简洁摘要。
    var displaySummary: String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let skillName, !skillName.isEmpty { return "/\(skillName)" }
        if let fallbackAttachmentSummary, !fallbackAttachmentSummary.isEmpty {
            return fallbackAttachmentSummary
        }
        if attachmentCount > 0 { return "[\(attachmentCount) 个附件]" }
        return "空消息"
    }
}

/// 主页正在看的那条对话。
///
/// 两种形态：
///   - 已有会话：`session != nil`
///   - 新对话草稿：只知道在哪个文件夹（工作区），第一条消息发出时才 `POST /sessions`
///
/// 运行时与官方网页端一致：
///   - 正文：2.6+ 用 turns REST + turns/items WS；旧版用 transcript REST + subscribe_v2 增量
///   - 是否在跑：新版读全量 agent.status / agent.compacting；旧版用 transcript meta / turn，重试读 step.retry 或旧 phase
///   - 配置与用量：新版读全量 agent / context（2.5–2.6 为 usage）；旧版回退到 REST status 与 transcript meta
///   - 权限确认、提问：2.7+ 支持 `GET /interactions` + `interaction` 帧与统一回写；2.4–2.6 用 `interaction` 帧；旧版用 REST pending 列表与旧回写
///   - 2.10.1+ 使用 PUT 提交排队或插话，WS queue 同步全量队列；旧版回退到 POST 和 GET。
///   - 队列立即发送仍走 POST /prompts:steer；停止走 2.7+ :cancel（旧版回退 :abort）。
@MainActor
@Observable
final class ChatModel {
    private(set) var session: SessionSummary?
    let workspace: Workspace?

    /// 权威正文状态机（仅内部同步维护，不直接触发全页观察；UI 读 `entries`、`liveStream` 与细粒度派生状态）。
    @ObservationIgnored private(set) var transcript = TranscriptState()
    /// 2.6+ 保留原始 turns 状态，增量同步到 `transcript`。
    @ObservationIgnored private var conversation: ConversationState?
    /// 按轮次缓存视图模型，结构重建时只重算变化的轮次。
    @ObservationIgnored private var projectionCache = ConversationProjectionCache()
    /// 由 transcript 派生的对话流（用户气泡 / 助手消息 / 压缩分隔）。
    private(set) var entries: [ChatEntry] = []
    /// 当前活跃流式块的独立状态槽：高频 delta 只更新这里，不触发整条对话列表 diff。
    let liveStream = LiveStreamStore()
    @ObservationIgnored private let pacer: StreamPacer

    // 细粒度派生状态：仅值真正变化时写回，避免流式输出期间无效触发 composer / 列表头部重绘。
    private(set) var hasMoreOlder = false
    private(set) var isWorking = false
    private(set) var isCompacting = false
    private(set) var retry: RetryState?
    private(set) var lastTurnEnd: TurnEnd?

    var pendingApprovals: [ApprovalRequest] { interactions.approvals }
    var pendingQuestions: [QuestionRequest] { interactions.questions }
    private(set) var isLoading = false
    /// 在后台待超过 30 秒回来：这段时间连接多半断过，屏幕上的正文不再可信，先换成骨架屏，重拉完再显示。
    private(set) var isRefreshingStale = false
    private(set) var isLoadingOlder = false
    private(set) var isSending = false
    /// `PUT /prompts/{id}` 已经返回、但正文里这一轮还没开始跑：接住这段空档，「请求中…」不中途消失。
    @ObservationIgnored private var awaitingTurn = false
    @ObservationIgnored private var awaitingTurnTimeout: Task<Void, Never>?
    private(set) var connectionState: ConnectionState = .idle
    var errorMessage: String?
    /// 最近一次错误是否疑似上游 Kimi Code 协议不兼容（弹窗附带「使用网页版」按钮）。
    var isCompatibilityError = false
    /// 撤销后放回输入框的原文（官方：「已撤销，原文已放回输入框」）。
    var restoredDraft: String?

    struct RetryState: Equatable, Sendable {
        let next: Int
        let max: Int
    }

    // composer
    private(set) var config: ComposerConfig
    private(set) var contextTokens: Int?
    private(set) var maxContextTokens: Int?
    private(set) var contextUsage: Double?
    var attachments: [Attachment] = []
    /// 当前选中的待激活 Skill（通过 `+` 菜单或 `/` 快捷栏导入）。
    var selectedSkill: SkillInfo?
    private(set) var skills: [SkillInfo] = []
    private(set) var isLoadingSkills = false
    private(set) var skillsError: String?

    /// 正在发送但还没出现在正文里的用户消息，先乐观显示。
    private(set) var optimisticPrompts: [OptimisticPrompt] = []
    /// 服务端排队中的消息（同步自 `GET /sessions/{id}/prompts`，含提交中的短暂占位项）。
    private(set) var queuedPrompts: [QueuedPrompt] = []
    private(set) var isRefreshingQueue = false
    /// 用户主动触发发送（普通发送 / 插话 / 立即发送排队消息）的递增序号，供 UI 识别用户本次发起的运行态。
    private(set) var userSendSequence = 0

    enum ConnectionState: Sendable, Equatable {
        case idle
        case connecting
        case live
        case offline(String)
    }

    struct OptimisticPrompt: Identifiable, Sendable {
        let id = UUID()
        let text: String
        /// 发送失败后重试需要原始附件；正文确认收到后随乐观消息一起释放。
        let attachments: [Attachment]
        var skill: SkillInfo? = nil
        var skillArgs: String? = nil
        var wasSteer = false
        var wasQueued = false
        /// 已上传的文件 ID、配置及提交 ID 随失败气泡保留，重试不重新组装请求。
        var retryBody: PromptBody?
        var attachmentCount: Int { attachments.count }
        var promptID: String?
        var userMessageID: String?
        /// 服务端返回成功但未提供 promptID/userMessageID（如 activateSkill 或旧版无回执响应）时，在下次正文更新或轮次结束时自动清理，避免永久残留并阻塞流式节拍器。
        var submittedWithoutReceipt = false
        var submittedAtRevision = 0
        var failed = false
    }

    private enum SubmitMode {
        case normal
        case steer
    }

    private let client: any KapServicing
    private let endpoint: Endpoint
    private let tokenProvider: @Sendable () async -> String?
    /// 是否开 WS 事件流。体验模式的内存后端没有事件流，一轮还在跑时改成轮询。
    private let liveUpdates: Bool
    private let onSessionCreated: (SessionSummary) -> Void
    private let onSessionEvent: (String, SessionSummary) -> Void
    private let onPromptSent: (String, String) -> Void
    private let onConfigChanged: (ComposerConfig) -> Void

    /// 草稿刚建成会话、第一条消息还没发出：服务端此时还是默认配置（建会话时不采纳 agent_config），
    /// 别让它覆盖 composer 上选好的值 —— 第一条消息会把模型 / 思考强度 / 权限一起带上。
    @ObservationIgnored private var holdsLocalConfig = false
    /// 当前空白草稿里由用户手动改过的配置项：同步服务端最新默认值时不覆盖这些显式选择。
    @ObservationIgnored private var draftOverrides: DraftConfigOverrides = []

    private struct DraftConfigOverrides: OptionSet {
        let rawValue: Int
        static let permission = Self(rawValue: 1 << 0)
        static let model = Self(rawValue: 1 << 1)
        static let effort = Self(rawValue: 1 << 2)
    }
    /// 只有收到严格解码的 agent 全量帧，才确认新版状态协议；usage/context 不能单独证明配置通道可用。
    @ObservationIgnored private var usesStateStream = false
    @ObservationIgnored private var legacyStatusUnavailable = false
    @ObservationIgnored private var detectedWireProtocol: TranscriptProtocol?
    @ObservationIgnored private var agentState: SessionAgentState?
    private var interactions = PendingInteractions()
    @ObservationIgnored private var interactionProtocol: InteractionProtocol = .unknown
    @ObservationIgnored private var subscriptionError: String?
    /// 现场量到的思考时长（官方 `thinkingTiming`），只在本次打开期间有效。
    @ObservationIgnored private var thinkingTiming: [String: ThinkingTiming] = [:]

    private enum InteractionProtocol {
        case unknown
        case legacyREST
        case frames
    }

    @ObservationIgnored private var stream: EventStream?
    @ObservationIgnored private var streamTask: Task<Void, Never>?
    @ObservationIgnored private var foregroundTask: Task<Void, Never>?
    @ObservationIgnored private var backgroundTask: Task<Void, Never>?
    /// 进后台时向系统要的那段执行时间（约 30 秒）：短暂切出去时连接不断，正文照常往下收。
    #if canImport(UIKit)
    @ObservationIgnored private var backgroundTimeID: UIBackgroundTaskIdentifier = .invalid
    #endif
    @ObservationIgnored private var backgroundedAt: ContinuousClock.Instant?
    /// 后台时间用完了（系统马上要挂起 App），连接多半会被掐掉。
    @ObservationIgnored private var backgroundTimeExpired = false
    /// 在后台待了超过这么久（约等于系统给的后台时间），回来就不信任旧连接和旧正文：直接重连、骨架屏重拉。
    private static let backgroundGrace: Duration = .seconds(30)
    /// 正在全量重拉的次数。期间收到的正文增量先存着，拉完再按顺序补上（网页端 `buffered`），
    /// 否则会先应用到旧数据上、再被重拉结果整个盖掉。
    @ObservationIgnored private var activeReloads = 0
    @ObservationIgnored private var bufferedTranscript: [TranscriptWireEvent] = []
    @ObservationIgnored private var bufferedConversation: [ConversationWireEvent] = []
    /// 连续收到「空快照」的次数，用来退避重拉（网页端 `emptyResetRetries`）。
    @ObservationIgnored private var emptyResetRetries = 0
    @ObservationIgnored private let interactionRefresh = RefreshScheduler()
    @ObservationIgnored private let queueRefresh = RefreshScheduler()
    @ObservationIgnored private let transcriptReload = RefreshScheduler()
    @ObservationIgnored private let seqReporter = RefreshScheduler()
    @ObservationIgnored private var pendingReportedSeq: Int?
    @ObservationIgnored private var activeSendCount = 0
    @ObservationIgnored private var sessionCreationTask: Task<SessionSummary, any Error>?
    @ObservationIgnored private var serverQueuedPrompts: [QueuedPrompt] = []
    @ObservationIgnored private var pendingQueuedPrompts: [QueuedPrompt] = []
    @ObservationIgnored private var knownQueuedSkillNames: [String: String] = [:]
    @ObservationIgnored private var queueRefreshSequence = 0
    @ObservationIgnored private var transcriptRevision = 0
    @ObservationIgnored private let attachmentCache: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()

    func attachmentData(_ attachment: AttachmentRef) async throws -> Data {
        guard let source = attachment.source, let sessionID else {
            throw KapError.api(code: -1, message: "这张图片没有可读取的预览。")
        }
        if let data = attachmentCache.object(forKey: source.cacheKey as NSString) { return data as Data }
        let data = try await client.attachmentData(source, sessionID: sessionID)
        attachmentCache.setObject(data as NSData, forKey: source.cacheKey as NSString, cost: data.count)
        return data
    }

    var isDraft: Bool { session == nil }
    var sessionID: String? { session?.id }

    var title: String {
        if let session { return session.displayTitle }
        return workspace?.displayName ?? "新对话"
    }

    init(
        session: SessionSummary?,
        workspace: Workspace?,
        config: ComposerConfig,
        client: any KapServicing,
        endpoint: Endpoint,
        tokenProvider: @escaping @Sendable () async -> String?,
        liveUpdates: Bool,
        onSessionCreated: @escaping (SessionSummary) -> Void,
        onSessionEvent: @escaping (String, SessionSummary) -> Void = { _, _ in },
        onPromptSent: @escaping (String, String) -> Void = { _, _ in },
        onConfigChanged: @escaping (ComposerConfig) -> Void = { _ in }
    ) {
        self.session = session
        self.workspace = workspace
        self.config = config
        self.client = client
        self.endpoint = endpoint
        self.tokenProvider = tokenProvider
        self.liveUpdates = liveUpdates
        self.onSessionCreated = onSessionCreated
        self.onSessionEvent = onSessionEvent
        self.onPromptSent = onPromptSent
        self.onConfigChanged = onConfigChanged
        self.pacer = StreamPacer(liveStream: liveStream)
        self.pacer.onStructuralFlush = { [weak self] in
            self?.rebuild()
        }
    }

    // MARK: 运行态

    /// composer 用：忙时只给「停止」。
    var isBusy: Bool { isWorking }

    /// 上一轮怎么结束的：`cancelled` 画「已手动终止」，`blocked` 画 Hook 拦截卡片（无继续），`failed` 画失败卡片 + 继续。
    enum TurnEnd: Equatable, Sendable {
        case cancelled
        case blocked(message: String?)
        case failed(maxSteps: Bool, message: String?, meta: String?)
    }

    /// 统一收敛派生运行态，只在值实际改变时通知 SwiftUI，避免流式输出期间无关视图重绘。
    private func syncDerivedState() {
        let wasWorking = isWorking

        let nextHasMore = transcript.hasMoreOlder
        if hasMoreOlder != nextHasMore { hasMoreOlder = nextHasMore }

        let serverActive = agentState?.isWorking ?? transcript.isTurnActive
        let nextWorking = serverActive || isSending || awaitingTurn
        if isWorking != nextWorking { isWorking = nextWorking }

        let nextCompacting: Bool = if let agentState {
            agentState.isCompacting
        } else {
            transcriptCompactingFlag()
        }
        if isCompacting != nextCompacting { isCompacting = nextCompacting }

        let nextRetry = computeRetry()
        if retry != nextRetry { retry = nextRetry }

        let nextTurnEnd = computeLastTurnEnd(working: nextWorking)
        if lastTurnEnd != nextTurnEnd { lastTurnEnd = nextTurnEnd }

        if wasWorking, !nextWorking {
            if optimisticPrompts.contains(where: { $0.submittedWithoutReceipt && !$0.failed }) {
                reconcileOptimisticPrompts()
            }
        }
    }

    private func transcriptCompactingFlag() -> Bool {
        for item in transcript.items.reversed() {
            guard case let .marker(marker) = item, marker.marker == "compaction" else { continue }
            return marker.payload?["phase"]?.stringValue == "started"
        }
        return false
    }

    /// 新旧 transcript 都有 step.retry；旧版再回退到 meta.agent.phase。
    private func computeRetry() -> RetryState? {
        if let retry = transcript.lastTurn?.steps.reversed().compactMap(\.retry).first {
            return RetryState(next: retry.nextAttempt, max: retry.maxAttempts)
        }
        guard let phase = transcript.phase, phase["kind"]?.stringValue == "retrying" else { return nil }
        return RetryState(
            next: phase["nextAttempt"]?.intValue ?? 0,
            max: phase["maxAttempts"]?.intValue ?? 0
        )
    }

    private func computeLastTurnEnd(working: Bool) -> TurnEnd? {
        guard !working, let last = transcript.lastTurn else { return nil }
        let phase = transcript.phase
        let phaseKind = phase?["kind"]?.stringValue
        let reason = phase?["reason"]?.stringValue
        let matchesLast = phase?["turnId"]?.intValue == nil || phase?["turnId"]?.intValue == last.ordinal
        if phaseKind == "interrupted", matchesLast {
            switch reason {
            case "aborted": return .cancelled
            case "max_steps": return .failed(maxSteps: true, message: phase?["message"]?.stringValue, meta: "loop.max_steps_exceeded")
            default: return .failed(maxSteps: false, message: phase?["message"]?.stringValue ?? last.error, meta: nil)
            }
        }
        if last.endReason == "blocked" {
            return .blocked(message: last.error)
        }
        switch last.state {
        case "cancelled":
            return .cancelled
        case "failed":
            let maxSteps = last.endReason == "max_steps"
                || last.error?.contains("maxSteps") == true || last.error?.contains("max_steps") == true
            return .failed(maxSteps: maxSteps, message: last.error, meta: maxSteps ? "loop.max_steps_exceeded" : nil)
        default:
            return nil
        }
    }

    // MARK: 生命周期

    func start() async {
        guard let sessionID else { return }
        await reload()
        // 没有事件流的后端（体验模式）：reload 拿到的就是全部，不用再连 WS。
        guard liveUpdates else {
            connectionState = .live
            return
        }
        guard streamTask == nil else { return }
        connectionState = .connecting
        let wireProtocol: TranscriptProtocol
        if let detectedWireProtocol {
            wireProtocol = detectedWireProtocol
        } else if (try? await client.serverMeta())?.usesConversationProtocol == true {
            wireProtocol = .conversation
            detectedWireProtocol = .conversation
            if conversation == nil { conversation = ConversationState() }
        } else {
            wireProtocol = .legacy
        }
        let stream = EventStream(
            endpoint: endpoint,
            wireProtocol: wireProtocol,
            tokenProvider: tokenProvider
        )
        self.stream = stream
        let signals = await stream.start()
        // 会话事件（权限确认 / 提问的通知）+ 正文增量。
        await stream.subscribe(to: sessionID)
        if wireProtocol == .legacy {
            await stream.subscribeTranscript(sessionID, since: transcript.seq)
        }
        streamTask = Task { [weak self] in
            for await signal in signals {
                await self?.handle(signal)
            }
        }
        #if canImport(UIKit)
        // 进后台：先要一段执行时间，期间连接不断。
        backgroundTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: UIApplication.didEnterBackgroundNotification) {
                self?.beginBackgroundTime()
            }
        }
        // 回到前台：在后台待超了（或后台时间用完被挂起过）就直接重连；否则检查一下连接，断了才重连（网页端 focus 时同样处理）。
        // 从控制中心、通知栏回来也会走到这里，那时没进过后台，只做检查。
        foregroundTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification) {
                await self?.returnToForeground()
            }
        }
        #endif
    }

    private func beginBackgroundTime() {
        pacer.flushPendingText()
        endBackgroundTime()
        backgroundedAt = .now
        backgroundTimeExpired = false
        #if canImport(UIKit)
        backgroundTimeID = UIApplication.shared.beginBackgroundTask(withName: "kimi.stream") { [weak self] in
            // 系统在时间到之前回调这里，必须马上把这段时间还回去，否则 App 会被杀掉。
            MainActor.assumeIsolated {
                self?.backgroundTimeExpired = true
                self?.endBackgroundTime()
            }
        }
        #endif
    }

    private func endBackgroundTime() {
        #if canImport(UIKit)
        guard backgroundTimeID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTimeID)
        backgroundTimeID = .invalid
        #endif
    }

    private func returnToForeground() async {
        let away = backgroundedAt.map { ContinuousClock.now - $0 }
        let expired = backgroundTimeExpired
        backgroundedAt = nil
        backgroundTimeExpired = false
        endBackgroundTime()
        if expired || (away ?? .zero) > Self.backgroundGrace {
            await stream?.reconnectNow()
            // 体验模式没有连接可断，正文一直是对的，不用重拉。
            guard liveUpdates, sessionID != nil else { return }
            isRefreshingStale = true
            scheduleTranscriptReload(after: .zero)
        } else {
            await stream?.reconnectIfStale()
            if sessionID != nil {
                scheduleQueueRefresh(after: .zero)
            }
        }
    }

    func stop() {
        pacer.stop()
        streamTask?.cancel()
        streamTask = nil
        foregroundTask?.cancel()
        foregroundTask = nil
        backgroundTask?.cancel()
        backgroundTask = nil
        awaitingTurnTimeout?.cancel()
        awaitingTurnTimeout = nil
        sessionCreationTask?.cancel()
        sessionCreationTask = nil
        endBackgroundTime()
        interactionRefresh.cancel()
        queueRefresh.cancel()
        transcriptReload.cancel()
        seqReporter.cancel()
        let stream = stream
        self.stream = nil
        Task { await stream?.stop() }
    }

    // MARK: 读

    func clearError() {
        errorMessage = nil
        isCompatibilityError = false
    }

    private func presentError(_ error: any Error) {
        guard !Task.isCancelled, !KapError.isCancellation(error) else { return }
        if KapError.isProtocolMismatch(error) {
            isCompatibilityError = true
            errorMessage = KapError.protocolMismatchMessage
        } else {
            isCompatibilityError = false
            errorMessage = error.localizedDescription
        }
    }

    /// 全量重拉：正文尾部一页 + 待处理的确认/提问 + composer 状态。
    func reload() async {
        guard let sessionID else { return }
        clearError()
        // 只在屏幕上什么都没有时显示骨架屏（打开已有会话的首屏）。草稿发出第一条后建会话再重拉，
        // 那条消息已经乐观显示着，不该在它上面再冒骨架。
        isLoading = isRefreshingStale || (entries.isEmpty && optimisticPrompts.isEmpty)
        activeReloads += 1
        defer {
            isLoading = false
            activeReloads -= 1
            if activeReloads == 0 {
                let pending = bufferedTranscript
                let pendingConversation = bufferedConversation
                bufferedTranscript = []
                bufferedConversation = []
                for event in pending { apply(event) }
                for event in pendingConversation { apply(event) }
            }
        }
        do {
            async let page = client.transcript(sessionID)
            async let status = legacyStatus(sessionID)
            let loaded = try await page
            detectedWireProtocol = loaded.wireProtocol
            if let page = loaded.conversation {
                if conversation == nil { conversation = ConversationState() }
                conversation?.replaceLatest(page)
                transcript = conversation?.transcriptState ?? TranscriptState()
            } else {
                conversation = nil
                transcript = TranscriptState(page: loaded)
            }
            transcriptRevision += 1
            pacer.reset(clearLiveStream: true)
            rebuild()
            // 正文一到就撤骨架：后面的 status / 确认拉取还在路上，不该挡着已到的内容。
            isLoading = false
            isRefreshingStale = false
            if let seq = transcript.seq { await stream?.noteTranscriptSeq(sessionID, seq: seq) }
            if let status = try await status, !usesStateStream { apply(status) }
            async let interactionsSync: Void = refreshInteractions()
            async let queueSync: Void = refreshQueue()
            _ = await (interactionsSync, queueSync)

            // 没有事件流的后端（体验模式）不会推增量：一轮还在跑时自己轮询，直到它落完。
            if !liveUpdates, transcript.isTurnActive {
                transcriptReload.schedule(after: .milliseconds(400)) { [weak self] in
                    await self?.reload()
                }
            }
        } catch {
            // 切换会话/停止订阅取消的是读取任务，不代表出错。
            guard !Task.isCancelled, !KapError.isCancellation(error) else { return }
            // 重拉失败就把旧正文放回来，总比一直挂着骨架强。
            isRefreshingStale = false
            presentError(error)
        }
    }

    /// 「加载更早的消息」。
    func loadOlder() async {
        guard let sessionID, transcript.hasMoreOlder, !isLoadingOlder,
              let first = transcript.firstTurn else { return }
        isLoadingOlder = true
        defer { isLoadingOlder = false }
        do {
            let page = try await client.transcript(
                sessionID, pageSize: 30, beforeTurn: first.turnId, beforeOrdinal: first.ordinal
            )
            if let older = page.conversation {
                conversation?.prepend(older: older)
                transcript = conversation?.transcriptState ?? transcript
            } else {
                transcript.prepend(older: page)
            }
            pacer.reset(clearLiveStream: true)
            rebuild()
        } catch {
            guard !Task.isCancelled, !KapError.isCancellation(error) else { return }
            presentError(error)
        }
    }

    private func refreshInteractions() async {
        guard let sessionID, interactionProtocol != .frames else { return }
        if interactionProtocol == .unknown {
            do {
                let list = try await client.pendingInteractions(sessionID)
                guard interactionProtocol != .frames else { return }
                interactionProtocol = .frames
                interactions.replaceLegacy(approvals: list.approvals, questions: list.questions)
                return
            } catch KapError.http(status: 404, body: _) {
            } catch let KapError.api(code, _) where code == KapErrorCode.notFound {
            } catch {
                guard interactionProtocol != .frames else { return }
                presentError(error)
                return
            }
        }
        do {
            async let approvals = client.pendingApprovals(sessionID)
            async let questions = client.pendingQuestions(sessionID)
            let result = try await (approvals: approvals.items, questions: questions.items)
            guard interactionProtocol != .frames else { return }
            interactionProtocol = .legacyREST
            interactions.replaceLegacy(approvals: result.approvals, questions: result.questions)
        } catch KapError.http(status: 404, body: _) {
            guard interactionProtocol != .frames else { return }
            interactionProtocol = .frames
            interactions.reset()
        } catch {
            guard interactionProtocol != .frames else { return }
            presentError(error)
        }
    }

    private func scheduleInteractionRefresh() {
        interactionRefresh.schedule(after: .milliseconds(150)) { [weak self] in
            await self?.refreshInteractions()
        }
    }

    /// 仅旧 status 的 HTTP 404 可降级；正文请求、鉴权和其它错误仍正常报错。
    private func legacyStatus(_ sessionID: String) async throws -> SessionRuntimeStatus? {
        guard !usesStateStream, !legacyStatusUnavailable else { return nil }
        do {
            return try await client.status(sessionID)
        } catch KapError.http(status: 404, body: _) {
            legacyStatusUnavailable = true
            return nil
        }
    }

    private func apply(_ status: SessionRuntimeStatus) {
        contextTokens = status.contextTokens
        maxContextTokens = status.maxContextTokens
        contextUsage = status.contextUsage
        guard !holdsLocalConfig else { return }
        config = ComposerConfig(
            permission: status.permission ?? config.permission,
            modelID: status.model.nonEmpty ?? config.modelID,
            effort: status.thinkingLevel.nonEmpty ?? config.effort
        )
    }

    private func apply(_ state: SessionAgentState) {
        let wasWorking = isWorking
        let wasServerWorking = agentState?.isWorking == true
        usesStateStream = true
        agentState = state
        if awaitingTurn, state.isWorking || wasServerWorking {
            setAwaitingTurn(false)
        }
        syncDerivedState()
        // 轮次刚从运行切到空闲：立即把实时槽位落回 entries，页脚与最终文本一步到位。
        if wasWorking, !isWorking, pacer.currentAnchor != nil || pacer.hasPendingWork {
            pacer.reset(clearLiveStream: true)
            rebuild(allowLiveStream: false)
        }
        if wasWorking != isWorking || wasServerWorking != state.isWorking {
            scheduleQueueRefresh()
        }
        guard !holdsLocalConfig else { return }
        let nextConfig = ComposerConfig(
            permission: state.permission ?? config.permission,
            modelID: state.model,
            effort: state.thinkingLevel
        )
        if config != nextConfig { config = nextConfig }
    }

    private func apply(_ usage: SessionContextUsage) {
        if contextTokens != usage.contextTokens { contextTokens = usage.contextTokens }
        if maxContextTokens != usage.maxContextTokens { maxContextTokens = usage.maxContextTokens }
        let ratio = usage.ratio
        if contextUsage != ratio { contextUsage = ratio }
    }

    /// 旧版 `meta.agent` 里带着配置和用量；新版全量 agent / usage 帧优先，不能被旧投影覆盖。
    private func applyAgentMeta() {
        guard !usesStateStream, let agent = transcript.meta["agent"] else { return }
        if let tokens = agent["contextTokens"]?.intValue, contextTokens != tokens { contextTokens = tokens }
        if let max = agent["maxContextTokens"]?.intValue, maxContextTokens != max { maxContextTokens = max }
        if case let .number(usage)? = agent["contextUsage"], contextUsage != usage { contextUsage = usage }
        guard !holdsLocalConfig else { return }
        var next = config
        if let raw = agent["permission"]?.stringValue, let permission = PermissionMode(rawValue: raw) {
            next.permission = permission
        }
        if let model = agent["model"]?.stringValue, !model.isEmpty { next.modelID = model }
        if let effort = agent["thinkingEffort"]?.stringValue, !effort.isEmpty { next.effort = effort }
        if next != config { config = next }
    }

    private func rebuild(initialBurst: String? = nil, allowLiveStream: Bool = true) {
        ConversationBuilder.updateTiming(&thinkingTiming, state: transcript)
        let nextEntries = projectionCache.build(from: transcript, timing: thinkingTiming)
        if entries != nextEntries {
            entries = nextEntries
        }
        applyAgentMeta()
        reconcileOptimisticPrompts()
        // 这一轮已经跑起来了，或者跑得太快、回复/终态失败（含无 items 的 Hook 拦截）已经落进正文：空档结束。
        let settledLastTurn = optimisticPrompts.isEmpty && (
            entries.last?.isAssistant == true
                || transcript.lastTurn?.state == "failed"
                || transcript.lastTurn?.endReason == "blocked"
        )
        if awaitingTurn, transcript.isTurnActive || settledLastTurn {
            setAwaitingTurn(false)
        }
        syncDerivedState()

        if allowLiveStream, liveUpdates, optimisticPrompts.isEmpty,
           let anchor = ConversationBuilder.liveAnchor(state: transcript, entries: entries, isWorking: isWorking) {
            pacer.attach(anchor, initialBurst: initialBurst)
        } else {
            pacer.reset(clearLiveStream: true)
        }
    }

    private func reconcileOptimisticPrompts() {
        guard !optimisticPrompts.isEmpty else { return }
        // 按服务端收据确认，不能用正文相同来判断；纯图片和重复文字也必须能对应上。
        var known = Set<String>()
        for item in transcript.items {
            if case let .turn(turn) = item {
                if let id = turn.triggerPromptId {
                    known.insert(id)
                }
                for step in turn.steps {
                    for frame in step.frames {
                        if let ids = frame.promptIds {
                            known.formUnion(ids)
                        }
                    }
                }
            }
        }
        for prompt in transcript.prompts.values {
            known.insert(prompt.promptId)
            if let userMessageId = prompt.userMessageId { known.insert(userMessageId) }
        }
        let serverActive = agentState?.isWorking ?? transcript.isTurnActive
        optimisticPrompts.removeAll { prompt in
            // 回执丢失后，服务端正文也可以通过调用方指定的 prompt_id / PUT ID 确认提交。
            if known.contains(prompt.retryBody?.submissionID ?? prompt.id.uuidString) { return true }
            guard !prompt.failed else { return false }
            if [prompt.promptID, prompt.userMessageID].compactMap({ $0 }).contains(where: known.contains) {
                return true
            }
            if prompt.submittedWithoutReceipt {
                return transcriptRevision > prompt.submittedAtRevision || (!serverActive && !isSending)
            }
            return false
        }
    }

    /// 兜底 15s：服务端迟迟不报这一轮开始（排队、断线）时不让「请求中…」一直挂着。
    private func setAwaitingTurn(_ value: Bool) {
        awaitingTurn = value
        awaitingTurnTimeout?.cancel()
        awaitingTurnTimeout = nil
        syncDerivedState()
        guard value else { return }
        awaitingTurnTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard let self, !Task.isCancelled else { return }
            self.awaitingTurn = false
            self.syncDerivedState()
        }
    }

    /// 侧栏改了名：换上服务端回来的会话摘要（导航栏标题跟着变）。
    func replaceSession(_ updated: SessionSummary) {
        guard updated.id == session?.id else { return }
        session = updated
    }

    // MARK: composer 配置

    func setPermission(_ permission: PermissionMode) async {
        await update { $0.permission = permission }
    }

    func setModel(_ model: ModelInfo, effort: String?) async {
        await update {
            $0.modelID = model.model
            $0.effort = effort
        }
    }

    /// 仅在未发消息的草稿上同步电脑端最新默认配置，不改已有会话，也不覆盖当前草稿里用户手动改过的项。
    func applyDefaults(
        _ defaults: ComposerConfig,
        defaultThinking: ServerConfigDefaults.ThinkingConfig?,
        models: [ModelInfo]
    ) {
        guard isDraft else { return }
        var next = config
        if !draftOverrides.contains(.permission) {
            next.permission = defaults.permission
        }
        let modelChanged = !draftOverrides.contains(.model) && next.modelID != defaults.modelID
        if !draftOverrides.contains(.model) {
            next.modelID = defaults.modelID
        }
        let activeModel = next.modelID.flatMap { id in models.first { $0.model == id } }
        if !draftOverrides.contains(.effort) {
            if let activeModel {
                next.effort = ServerConfigDefaults.thinkingOption(defaultThinking, for: activeModel)
            } else {
                next.effort = defaults.effort
            }
        } else if modelChanged, let activeModel {
            next.effort = activeModel.normalizedThinking(next.effort)
        }
        if next != config {
            config = next
        }
    }

    private func update(_ change: (inout ComposerConfig) -> Void) async {
        let previous = config
        var next = config
        change(&next)
        guard next != previous else { return }
        if isDraft {
            if next.permission != previous.permission { draftOverrides.insert(.permission) }
            if next.modelID != previous.modelID {
                draftOverrides.insert(.model)
            } else if next.effort != previous.effort {
                draftOverrides.insert(.effort)
            }
        }
        config = next
        onConfigChanged(next)
        // 草稿还没有会话，等第一条消息时连同配置一起建。
        guard let sessionID else { return }
        do {
            try await client.updateProfile(sessionID, agentConfig: diff(from: previous, to: next))
            if let status = try? await legacyStatus(sessionID), !usesStateStream { apply(status) }
        } catch {
            config = previous
            presentError(error)
        }
    }

    private func diff(from old: ComposerConfig, to new: ComposerConfig) -> AgentConfigPatch {
        AgentConfigPatch(
            model: new.modelID != old.modelID ? new.modelID : nil,
            thinking: new.effort != old.effort || new.modelID != old.modelID ? new.effort : nil,
            permissionMode: new.permission != old.permission ? new.permission : nil
        )
    }

    // MARK: 写

    /// 文件预览「添加到会话」：同一个文件只加一次。
    func addMention(_ entry: FsEntry) {
        let exists = attachments.contains {
            if case let .mention(_, existing) = $0 { return existing.path == entry.path }
            return false
        }
        if !exists { attachments.append(.mention(entry: entry)) }
    }

    /// 拉取当前会话或工作区可用的 Skills（优先会话接口，草稿态走工作区接口）。
    func loadSkills(force: Bool = false) async {
        guard !isLoadingSkills else { return }
        if !force, !skills.isEmpty { return }
        isLoadingSkills = true
        skillsError = nil
        defer { isLoadingSkills = false }
        do {
            if let sessionID {
                skills = try await client.sessionSkills(sessionID)
            } else if let workspaceID = workspace?.id {
                skills = try await client.workspaceSkills(workspaceID)
            } else {
                skills = []
            }
        } catch KapError.http(status: 404, _) {
            skills = []
        } catch {
            guard !Task.isCancelled, !KapError.isCancellation(error) else { return }
            skillsError = error.localizedDescription
        }
    }

    /// 发送消息：
    /// - 空闲时直接发送（忽略 `runningBehavior`）。
    /// - 运行中时：按 `runningBehavior` 决定插话（`.steer`）、加入服务端排队（`.queue`）或忽略（`nil`）。
    func send(_ text: String, runningBehavior: RunningSendBehavior? = nil) async {
        if isWorking {
            switch runningBehavior {
            case .steer:
                await steer(text)
            case .queue:
                await enqueue(text)
            case nil:
                return
            }
            return
        }
        guard let optimistic = makeOptimisticPrompt(
            text: text,
            attachments: attachments,
            skill: selectedSkill,
            wasSteer: false
        ) else { return }

        userSendSequence += 1
        optimisticPrompts.append(optimistic)
        attachments = []
        selectedSkill = nil
        await submit(optimistic, mode: .normal)
    }

    /// 运行中排队：直接提交到服务端 `PUT /sessions/{id}/prompts/{prompt_id}`（由电脑端 Kimi Code 持久化排队执行）。
    /// 排队期间不向聊天正文插入 `OptimisticPrompt`，改为同步展示在 `queuedPrompts` 中。
    func enqueue(_ text: String) async {
        guard isWorking else {
            await send(text)
            return
        }
        let rawTrimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawAttachments = attachments
        let skill = selectedSkill
        guard var prepared = makeOptimisticPrompt(
            text: text,
            attachments: rawAttachments,
            skill: skill,
            wasSteer: false
        ) else { return }

        prepared.wasQueued = true
        let pendingID = prepared.id.uuidString
        let attachmentNames = rawAttachments.compactMap { attachment -> String? in
            switch attachment {
            case .image: "图片"
            case let .file(_, name, _, _): name
            case let .mention(_, entry): entry.name
            }
        }
        let placeholder = QueuedPrompt(
            id: pendingID,
            text: rawTrimmed,
            attachmentCount: rawAttachments.count,
            skillName: skill?.name,
            createdAt: Date(),
            isPending: true,
            fallbackAttachmentSummary: attachmentNames.isEmpty ? nil : attachmentNames.joined(separator: "、")
        )

        attachments = []
        selectedSkill = nil
        pendingQueuedPrompts.append(placeholder)
        syncQueuedPrompts()

        do {
            let revisionBeforeSubmit = transcriptRevision
            let sessionID = try await ensureSession()
            let uploaded = try await uploadAttachments(prepared.attachments)
            let skillRefs = prepared.skill.map {
                [PromptBody.SkillRef(name: $0.name, args: prepared.skillArgs?.isEmpty == false ? prepared.skillArgs : nil)]
            }
            var body = PromptBody.make(
                text: prepared.text,
                images: uploaded.images,
                files: uploaded.files,
                config: config.patch,
                skills: skillRefs
            )
            body.submissionID = pendingID
            prepared.retryBody = body
            let accepted: PromptAccepted
            do {
                accepted = try await client.sendPrompt(body, to: sessionID)
            } catch let KapError.api(code, _) where code == KapErrorCode.validationFailed && skillRefs != nil {
                body.skills = nil
                prepared.retryBody = body
                accepted = try await client.sendPrompt(body, to: sessionID)
            }

            // WS 可能先于回执确认或撤销该项，不能让迟到的回执把它重新插入。
            guard pendingQueuedPrompts.contains(where: { $0.id == pendingID }) else {
                onPromptSent(sessionID, prepared.text)
                holdsLocalConfig = false
                return
            }
            pendingQueuedPrompts.removeAll { $0.id == pendingID }

            if accepted.wasAborted {
                syncQueuedPrompts()
                holdsLocalConfig = false
                return
            }

            if accepted.isQueued {
                let resolvedID = accepted.promptID?.isEmpty == false
                    ? accepted.promptID!
                    : (accepted.userMessageID?.isEmpty == false ? accepted.userMessageID! : pendingID)
                if let skillName = skill?.name {
                    knownQueuedSkillNames[resolvedID] = skillName
                }
                let confirmed = QueuedPrompt(
                    id: resolvedID,
                    text: rawTrimmed,
                    attachmentCount: rawAttachments.count,
                    skillName: skill?.name,
                    createdAt: placeholder.createdAt,
                    isPending: accepted.promptID?.isEmpty != false,
                    fallbackAttachmentSummary: attachmentNames.isEmpty ? nil : attachmentNames.joined(separator: "、")
                )
                if !serverQueuedPrompts.contains(where: { $0.id == resolvedID }) {
                    serverQueuedPrompts.append(confirmed)
                }
                syncQueuedPrompts()
                onPromptSent(sessionID, prepared.text)
                holdsLocalConfig = false
                await refreshQueue()
            } else {
                // 请求到达服务端时上一轮恰好结束，服务端已直接开始执行。
                syncQueuedPrompts()
                var launched = prepared
                launched.retryBody = nil
                launched.promptID = accepted.promptID
                launched.userMessageID = accepted.userMessageID
                if accepted.promptID == nil && accepted.userMessageID == nil {
                    launched.submittedWithoutReceipt = true
                    launched.submittedAtRevision = revisionBeforeSubmit
                }
                userSendSequence += 1
                optimisticPrompts.append(launched)
                onPromptSent(sessionID, prepared.text)
                holdsLocalConfig = false
                setAwaitingTurn(true)
                rebuild()
                scheduleOfflineReload()
            }
        } catch {
            guard pendingQueuedPrompts.contains(where: { $0.id == pendingID }) else { return }
            pendingQueuedPrompts.removeAll { $0.id == pendingID }
            syncQueuedPrompts()
            guard !Task.isCancelled, !KapError.isCancellation(error) else { return }
            prepared.failed = true
            optimisticPrompts.append(prepared)
            reconcileOptimisticPrompts()
            if optimisticPrompts.contains(where: { $0.id == prepared.id }) { presentError(error) }
        }
    }

    /// 运行中插话：立即将当前输入（含待发附件与已选技能）插话发送到当前会话；空闲时退化为普通发送。
    func steer(_ text: String) async {
        let shouldSteer = isWorking
        guard let optimistic = makeOptimisticPrompt(
            text: text,
            attachments: attachments,
            skill: selectedSkill,
            wasSteer: shouldSteer
        ) else { return }

        userSendSequence += 1
        optimisticPrompts.append(optimistic)
        attachments = []
        selectedSkill = nil
        await submit(optimistic, mode: shouldSteer ? .steer : .normal)
    }

    func applyQueue(_ frame: PromptQueueFrame, sessionID: String) {
        guard self.sessionID == sessionID else { return }
        queueRefreshSequence += 1
        isRefreshingQueue = false
        let canceled = frame.canceledPromptIDs ?? []
        var seen = Set<String>()
        let items = frame.inputs.filter { !canceled.contains($0.promptID) && seen.insert($0.promptID).inserted }
        let confirmed = seen.union(canceled)
        pendingQueuedPrompts.removeAll { confirmed.contains($0.id) }
        optimisticPrompts.removeAll { confirmed.contains($0.promptID ?? $0.id.uuidString) }
        replaceQueue(items)
    }

    private func replaceQueue(_ items: [ServerPromptItem]) {
        let validIDs = Set(items.map(\.promptID))
        knownQueuedSkillNames = knownQueuedSkillNames.filter { validIDs.contains($0.key) }
        serverQueuedPrompts = items.map(queuedPrompt(from:))
        syncQueuedPrompts()
    }

    /// 从服务端同步当前会话的排队消息（`GET /sessions/{id}/prompts`）。
    func refreshQueue() async {
        guard let sessionID else {
            if !serverQueuedPrompts.isEmpty {
                serverQueuedPrompts = []
                syncQueuedPrompts()
            }
            return
        }
        queueRefreshSequence += 1
        let seq = queueRefreshSequence
        isRefreshingQueue = true
        defer {
            if queueRefreshSequence == seq {
                isRefreshingQueue = false
            }
        }
        do {
            let response = try await client.listPrompts(in: sessionID)
            guard queueRefreshSequence == seq, self.sessionID == sessionID else { return }
            replaceQueue(response.queued)
        } catch {
            // 后台队列同步静默容错（如旧服务端 404 或切换会话取消），不干扰正文阅读。
        }
    }

    /// 立即发送服务端队列中的指定消息：调用 `POST /sessions/{id}/prompts:steer` 并刷新队列。
    func sendQueuedPromptImmediately(_ id: String) async {
        guard let sessionID else { return }
        guard let index = serverQueuedPrompts.firstIndex(where: { $0.id == id }) else { return }
        let sequence = queueRefreshSequence
        let removed = serverQueuedPrompts.remove(at: index)
        syncQueuedPrompts()
        userSendSequence += 1
        do {
            try await client.steerQueuedPrompts([id], in: sessionID)
            knownQueuedSkillNames.removeValue(forKey: id)
            await refreshQueue()
            scheduleOfflineReload()
        } catch {
            if queueRefreshSequence == sequence, !serverQueuedPrompts.contains(where: { $0.id == removed.id }) {
                serverQueuedPrompts.insert(removed, at: min(index, serverQueuedPrompts.count))
                syncQueuedPrompts()
            }
            presentError(error)
            await refreshQueue()
        }
    }

    private func scheduleQueueRefresh(after delay: Duration = .milliseconds(150)) {
        queueRefresh.schedule(after: delay) { [weak self] in
            await self?.refreshQueue()
        }
    }

    private func syncQueuedPrompts() {
        let serverIDs = Set(serverQueuedPrompts.map(\.id))
        let merged = serverQueuedPrompts + pendingQueuedPrompts.filter { !serverIDs.contains($0.id) }
        if queuedPrompts != merged {
            queuedPrompts = merged
        }
    }

    private func queuedPrompt(from item: ServerPromptItem) -> QueuedPrompt {
        var text = item.text
        var skillName = item.skillName ?? knownQueuedSkillNames[item.promptID]
        if skillName == nil, text.hasPrefix("/") {
            for skill in skills {
                let prefix = "/\(skill.name)"
                if text == prefix || text.hasPrefix(prefix + " ") || text.hasPrefix(prefix + "\n") {
                    skillName = skill.name
                    break
                }
            }
        }
        if let skillName {
            let prefix = "/\(skillName)"
            if text == prefix {
                text = ""
            } else if text.hasPrefix(prefix + " ") || text.hasPrefix(prefix + "\n") {
                text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        let names = item.attachmentNames
        let attachmentSummary = names.isEmpty
            ? (item.attachmentCount > 0 ? "[\(item.attachmentCount) 个附件]" : nil)
            : names.joined(separator: "、")
        return QueuedPrompt(
            id: item.promptID,
            text: text,
            attachmentCount: item.attachmentCount,
            skillName: skillName,
            createdAt: item.createdAt?.date,
            isPending: false,
            fallbackAttachmentSummary: attachmentSummary
        )
    }

    private func uploadAttachments(_ attachments: [Attachment]) async throws -> (images: [UploadedFile], files: [UploadedFile]) {
        var images: [UploadedFile] = []
        var files: [UploadedFile] = []
        for attachment in attachments {
            switch attachment {
            case let .image(id, jpeg, _):
                let file = try await client.uploadFile(
                    jpeg, name: "image-\(id.uuidString).jpg", mediaType: "image/jpeg"
                )
                images.append(file)
                for source in [AttachmentSource.file(file.id), .sessionMedia(file.id)] {
                    attachmentCache.setObject(jpeg as NSData, forKey: source.cacheKey as NSString, cost: jpeg.count)
                }
            case let .file(_, name, mediaType, data):
                files.append(try await client.uploadFile(data, name: name, mediaType: mediaType))
            case .mention:
                break
            }
        }
        return (images, files)
    }

    private func makeOptimisticPrompt(
        text: String,
        attachments rawAttachments: [Attachment],
        skill: SkillInfo?,
        wasSteer: Bool
    ) -> OptimisticPrompt? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var pending = rawAttachments
        guard !trimmed.isEmpty || !pending.isEmpty || skill != nil else { return nil }

        // 文件提及不上传，照网页端写进正文开头。
        let mentions = pending.compactMap { attachment -> String? in
            if case let .mention(_, entry) = attachment { return entry.mentionMarkdown }
            return nil
        }
        if !mentions.isEmpty {
            trimmed = (mentions + (trimmed.isEmpty ? [] : [trimmed])).joined(separator: " ")
            pending.removeAll { if case .mention = $0 { true } else { false } }
        }

        let displayText: String
        if let skill {
            displayText = trimmed.isEmpty ? "/\(skill.name)" : "/\(skill.name) \(trimmed)"
        } else {
            displayText = trimmed
        }

        return OptimisticPrompt(
            text: displayText,
            attachments: pending,
            skill: skill,
            skillArgs: skill != nil ? trimmed : nil,
            wasSteer: wasSteer
        )
    }

    private func ensureSession() async throws -> String {
        if let sessionID { return sessionID }
        if let inFlight = sessionCreationTask {
            return try await inFlight.value.id
        }
        guard let workspace else {
            throw KapError.api(code: -1, message: "先在侧栏选一个文件夹。")
        }
        let task = Task<SessionSummary, any Error> { @MainActor [weak self] in
            guard let self else { throw KapError.cancelled }
            let rawCreated = try await self.client.createSession(in: workspace, agentConfig: self.config.patch)
            let created = rawCreated.workspaceID == nil
                ? rawCreated.updating(workspaceID: .some(workspace.id))
                : rawCreated
            self.holdsLocalConfig = true
            self.session = created
            self.onSessionCreated(created)
            await self.start()
            return created
        }
        sessionCreationTask = task
        defer { sessionCreationTask = nil }
        return try await task.value.id
    }

    private func recordReceipt(for id: UUID, accepted: PromptAccepted?, revisionBeforeSubmit: Int) {
        guard let index = optimisticPrompts.firstIndex(where: { $0.id == id }) else { return }
        optimisticPrompts[index].retryBody = nil
        optimisticPrompts[index].promptID = accepted?.promptID
        optimisticPrompts[index].userMessageID = accepted?.userMessageID
        if accepted?.promptID == nil && accepted?.userMessageID == nil {
            optimisticPrompts[index].submittedWithoutReceipt = true
            optimisticPrompts[index].submittedAtRevision = revisionBeforeSubmit
        }
    }

    private func submitBody(_ body: PromptBody, for prompt: OptimisticPrompt, in sessionID: String) async throws -> PromptAccepted {
        if let index = optimisticPrompts.firstIndex(where: { $0.id == prompt.id }) {
            optimisticPrompts[index].retryBody = body
        }
        do {
            if !prompt.wasSteer { return try await client.sendPrompt(body, to: sessionID) }
            return try await client.steerPrompt(body, to: sessionID)
        } catch let KapError.api(code, _) where code == KapErrorCode.validationFailed && body.skills != nil {
            var fallback = body
            fallback.skills = nil
            return try await submitBody(fallback, for: prompt, in: sessionID)
        }
    }

    private func submit(_ optimistic: OptimisticPrompt, mode: SubmitMode) async {
        activeSendCount += 1
        isSending = activeSendCount > 0
        syncDerivedState()
        defer {
            activeSendCount = max(0, activeSendCount - 1)
            isSending = activeSendCount > 0
            syncDerivedState()
        }

        do {
            let revisionBeforeSubmit = transcriptRevision
            // 草稿：先在对应文件夹里建会话（带上 composer 里选好的配置），再发消息。
            let sessionID = try await ensureSession()
            let accepted: PromptAccepted?
            if let body = optimistic.retryBody {
                accepted = try await submitBody(body, for: optimistic, in: sessionID)
            } else {
                let uploaded = try await uploadAttachments(optimistic.attachments)
                let refs = optimistic.skill.map {
                    [PromptBody.SkillRef(name: $0.name, args: optimistic.skillArgs?.isEmpty == false ? optimistic.skillArgs : nil)]
                }
                var body = PromptBody.make(
                    text: optimistic.text, images: uploaded.images, files: uploaded.files,
                    config: config.patch, skills: refs
                )
                body.submissionID = optimistic.id.uuidString
                if mode == .normal, !optimistic.wasQueued, let skill = optimistic.skill {
                    let parts = uploaded.images.map(PromptBody.Part.image) + uploaded.files.map(PromptBody.Part.file)
                    do {
                        let activation = try await client.activateSkill(
                            skill.name,
                            in: sessionID,
                            args: optimistic.skillArgs,
                            attachments: parts,
                            promptID: optimistic.id.uuidString
                        )
                        accepted = activation.promptAccepted
                    } catch KapError.http(status: 404, _) {
                        body.skills = nil
                        accepted = try await submitBody(body, for: optimistic, in: sessionID)
                    }
                } else {
                    accepted = try await submitBody(body, for: optimistic, in: sessionID)
                }
            }
            if accepted?.wasAborted == true {
                optimisticPrompts.removeAll { $0.id == optimistic.id }
                holdsLocalConfig = false
                return
            }
            if accepted?.isQueued == true {
                optimisticPrompts.removeAll { $0.id == optimistic.id }
                onPromptSent(sessionID, optimistic.text)
                holdsLocalConfig = false
                await refreshQueue()
                return
            }
            recordReceipt(for: optimistic.id, accepted: accepted, revisionBeforeSubmit: revisionBeforeSubmit)
            onPromptSent(sessionID, optimistic.text)
            holdsLocalConfig = false
            let serverActive = agentState?.isWorking ?? transcript.isTurnActive
            if mode != .steer || !serverActive {
                setAwaitingTurn(true)
            }
            // 回显可能先于 HTTP 响应到达；拿到服务端 id 后立即再核对一次。
            rebuild()
            scheduleOfflineReload()
        } catch {
            // WS 已确认或撤销时，迟到的传输错误不再覆盖队列状态。
            if let index = optimisticPrompts.firstIndex(where: { $0.id == optimistic.id }) {
                optimisticPrompts[index].failed = true
                presentError(error)
            }
        }
    }

    /// 失败卡片上的「继续」：发一条「继续」（官方 `turnFailedResumeText`）。
    func resume() async {
        await send("继续")
    }

    func retry(_ prompt: OptimisticPrompt) async {
        guard !isWorking || prompt.wasSteer || prompt.wasQueued,
              let index = optimisticPrompts.firstIndex(where: { $0.id == prompt.id && $0.failed }) else { return }
        optimisticPrompts[index].failed = false
        await submit(optimisticPrompts[index], mode: prompt.wasSteer ? .steer : .normal)
    }

    func discard(_ prompt: OptimisticPrompt) {
        optimisticPrompts.removeAll { $0.id == prompt.id }
    }

    func abort() async {
        guard let sessionID else { return }
        setAwaitingTurn(false)
        do {
            try await client.abort(sessionID)
        } catch {
            presentError(error)
        }
        scheduleQueueRefresh()
        scheduleOfflineReload()
    }

    /// 撤销这条用户消息及其后的内容，原文放回输入框。
    func undo(_ entry: UserEntry) async {
        guard let sessionID, entry.undoCount != nil, !isWorking else { return }
        do {
            if conversation != nil, let turnID = entry.undoTurnID {
                try await client.undo(sessionID, turnID: turnID)
            } else if let count = entry.undoCount {
                try await client.undo(sessionID, count: count)
            }
            restoredDraft = entry.text
        } catch {
            presentError(error)
        }
        scheduleOfflineReload()
    }

    /// 没有事件流的后端（体验模式）：写操作后没有 WS 推送，手动补一次重拉（忙时会自动续轮询）。
    private func scheduleOfflineReload() {
        guard !liveUpdates else { return }
        transcriptReload.schedule(after: .milliseconds(200)) { [weak self] in
            await self?.reload()
        }
    }

    func resolve(_ approval: ApprovalRequest, decision: ApprovalDecisionBody) async {
        guard let sessionID else { return }
        let snapshot = interactions
        interactions.replaceLegacy(
            approvals: snapshot.approvals.filter { $0.approvalID != approval.approvalID },
            questions: snapshot.questions
        )
        do {
            let resolved = if interactionProtocol == .frames {
                try await client.resolveInteraction(approval: approval.approvalID, in: sessionID, with: decision)
            } else {
                try await client.resolve(approval: approval.approvalID, in: sessionID, with: decision)
            }
            if !resolved { errorMessage = "这条确认已经在别处处理过了。" }
        } catch {
            presentError(error)
            interactions = snapshot
        }
    }

    func answer(_ question: QuestionRequest, answers: [String: QuestionAnswer]) async {
        guard let sessionID else { return }
        let snapshot = interactions
        interactions.replaceLegacy(
            approvals: snapshot.approvals,
            questions: snapshot.questions.filter { $0.questionID != question.questionID }
        )
        let body = QuestionAnswerBody(answers: answers)
        do {
            let resolved = if interactionProtocol == .frames {
                try await client.answerInteraction(question: question.questionID, in: sessionID, with: body)
            } else {
                try await client.answer(question: question.questionID, in: sessionID, with: body)
            }
            if !resolved { errorMessage = "这个问题已经在别处回答过了。" }
        } catch {
            presentError(error)
            interactions = snapshot
        }
    }

    func dismiss(_ question: QuestionRequest) async {
        guard let sessionID else { return }
        let snapshot = interactions
        interactions.replaceLegacy(
            approvals: snapshot.approvals,
            questions: snapshot.questions.filter { $0.questionID != question.questionID }
        )
        do {
            if interactionProtocol == .frames {
                try await client.dismissInteraction(question: question.questionID, in: sessionID)
            } else {
                try await client.dismiss(question: question.questionID, in: sessionID)
            }
        } catch {
            presentError(error)
            interactions = snapshot
        }
    }

    // MARK: 事件

    private func handle(_ signal: StreamSignal) async {
        switch signal {
        case .connected:
            connectionState = .live
            legacyStatusUnavailable = false
            async let interactionsSync: Void = refreshInteractions()
            async let queueSync: Void = refreshQueue()
            _ = await (interactionsSync, queueSync)

        case let .disconnected(reason):
            connectionState = .offline(reason)

        case let .resyncRequired(sessions):
            if sessions.isEmpty || sessions.contains(sessionID ?? "") {
                scheduleTranscriptReload()
            }

        case let .queue(eventSession, frame):
            guard eventSession == sessionID else { return }
            if let frame { applyQueue(frame, sessionID: eventSession) }
            else { scheduleQueueRefresh(after: .zero) }

        case let .agentState(eventSession, state):
            guard eventSession == sessionID else { return }
            apply(state)

        case let .agentUsage(eventSession, usage):
            guard eventSession == sessionID else { return }
            apply(usage)

        case let .interaction(frame):
            guard frame.sessionID == sessionID else { return }
            if interactionProtocol != .frames {
                interactionProtocol = .frames
                interactions.reset()
            }
            interactions.apply(frame)
            if pacer.hasPendingWork {
                pacer.flushPendingText()
            }

        case let .interactionsReset(eventSession):
            guard eventSession == sessionID else { return }
            if errorMessage == subscriptionError { errorMessage = nil }
            subscriptionError = nil
            interactions.reset()
            if interactionProtocol != .frames {
                await refreshInteractions()
            }

        case let .subscriptionFailed(eventSession, message):
            guard eventSession == sessionID else { return }
            let text = "会话订阅暂时失败：\(message)。正在重试。"
            subscriptionError = text
            errorMessage = text

        case let .transcript(eventSession, event):
            guard eventSession == sessionID else { return }
            if activeReloads > 0 {
                bufferedTranscript.append(event)
            } else {
                apply(event)
            }

        case let .conversation(eventSession, event):
            guard eventSession == sessionID else { return }
            if activeReloads > 0 {
                bufferedConversation.append(event)
            } else {
                apply(event)
            }

        case let .event(event):
            if event.type == "session", let change = event.change, let summary = event.session {
                if summary.id == sessionID, change == "updated" || change == "created" || change == "restored" {
                    session = summary
                }
                onSessionEvent(change, summary)
            }
            guard event.sessionID == nil || event.sessionID == sessionID else { return }
            if event.type == "session" || event.type.contains("approval") || event.type.contains("question")
                || event.type.contains("interaction") || event.type == "event.session.work_changed" {
                scheduleInteractionRefresh()
            }
            if event.type == "session" || event.type.contains("prompt") || event.type.contains("queue")
                || event.type.contains("steer") || event.type.contains("turn")
                || event.type == "event.session.work_changed" {
                scheduleQueueRefresh()
            }
        }
    }

    private func apply(_ event: TranscriptWireEvent) {
        switch event {
        case let .reset(agentId, snapshot, hasMoreOlder, seq):
            guard agentId == "main" else { return }
            // 服务端推的 reset 快照一轮都不带（`TRANSCRIPT_RESET_TAIL_TURNS = 0`），只是「请重拉」的信号。
            // 冷会话首屏 REST 没有 seq，订阅时就会收到它 —— 照单全收会把已经显示的正文清空，
            // 只剩一行「加载更早的消息」。照网页端：不替换，退避后走 REST 重拉。
            let hasTurns = snapshot.items.contains { if case .turn = $0 { true } else { false } }
            if !hasTurns, snapshot.hasMoreOlder ?? hasMoreOlder {
                emptyResetRetries += 1
                scheduleTranscriptReload(after: .seconds(min(emptyResetRetries * 2, 15)))
                return
            }
            emptyResetRetries = 0
            pacer.reset(clearLiveStream: true)
            transcript = TranscriptState(snapshot: snapshot, hasMoreOlder: hasMoreOlder, seq: seq)
            transcriptRevision += 1
            rebuild()
            scheduleInteractionRefresh()
            scheduleQueueRefresh()
            if let seq { reportTranscriptSeq(seq, immediate: true) }

        case let .ops(agentId, ops, seq):
            guard agentId == "main" else { return }
            if let seq, let current = transcript.seq {
                // 已经应用过的批次（重连补发时会重叠）跳过。
                if seq <= current { return }
                // 批次序号是逐批 +1 的：跳号 = 中间漏了，全量重拉（网页端 onGap）。
                // 不能硬接着应用：漏掉的可能正是这一轮的开头，后面的增量会凭空建出一个没有用户消息的空壳。
                guard seq == current + 1 else {
                    scheduleTranscriptReload()
                    return
                }
            }
            let wasActive = transcript.isTurnActive
            let activeAnchor = pacer.currentAnchor
            var pureAnchorDelta: String? = activeAnchor != nil ? "" : nil
            var singleAppendBurst: String? = nil

            var shouldRefreshQueue = false
            for op in ops {
                if case .interactionUpsert = op { scheduleInteractionRefresh() }
                if case .promptUpsert = op { shouldRefreshQueue = true }
                if case .turnUpsert = op { shouldRefreshQueue = true }
                if let activeAnchor, pureAnchorDelta != nil,
                   case let .append(.frame(turnId, stepId, frameId), _, _) = op,
                   activeAnchor.matches(turnID: turnId, stepID: stepId, frameID: frameId),
                   let oldUTF8 = transcript.frameTextUTF8Count(turnID: turnId, stepID: stepId, frameID: frameId) {
                    guard transcript.apply(op) else {
                        scheduleTranscriptReload()
                        return
                    }
                    let added = transcript.frameTextSuffix(
                        turnID: turnId, stepID: stepId, frameID: frameId, fromUTF8Offset: oldUTF8
                    )
                    if !added.isEmpty { pureAnchorDelta?.append(added) }
                } else {
                    pureAnchorDelta = nil
                    if ops.count == 1, case let .append(.frame(_, _, _), _, text) = op {
                        singleAppendBurst = text
                    }
                    guard transcript.apply(op) else {
                        // offset 对不上 = 丢了增量：全量重拉。
                        scheduleTranscriptReload()
                        return
                    }
                }
            }
            if let seq {
                transcript.seq = seq
                reportTranscriptSeq(seq, immediate: pureAnchorDelta == nil)
            }
            if !ops.isEmpty {
                transcriptRevision += 1
            }
            if let activeAnchor, let delta = pureAnchorDelta {
                // 整批 ops 都只追加到当前已绑定的活跃流式块：直接喂给节拍器，跳过整页重建。
                _ = pacer.acceptDelta(
                    turnID: activeAnchor.turnID,
                    stepID: activeAnchor.stepID,
                    frameID: activeAnchor.frameID,
                    delta: delta
                )
                return
            }
            pacer.reset(clearLiveStream: true)
            rebuild(initialBurst: singleAppendBurst)
            if shouldRefreshQueue || wasActive != transcript.isTurnActive {
                scheduleQueueRefresh()
            }
            if wasActive, !transcript.isTurnActive, let sessionID {
                // 一轮结束：刷新 composer 状态（上下文圈）和确认列表。
                Task { [weak self] in
                    guard let self else { return }
                    if let status = try? await self.legacyStatus(sessionID), !self.usesStateStream {
                        self.apply(status)
                    }
                }
                scheduleInteractionRefresh()
            }
        }
    }

    private func apply(_ event: ConversationWireEvent) {
        if conversation == nil, detectedWireProtocol == .conversation {
            conversation = ConversationState()
        }
        guard conversation != nil else { return }
        switch event {
        case let .failed(code, message):
            errorMessage = "对话加载失败（\(code)）：\(message)"
        case let .notice(level, title, detail) where level == "error":
            errorMessage = detail.map { "\(title)：\($0)" } ?? title
        case .turns, .turnStarted, .turnEnded, .turnsRemoved:
            scheduleQueueRefresh()
        case let .itemStarted(_, item) where item.type == "user_message":
            scheduleQueueRefresh()
        default:
            break
        }
        let change = conversation!.apply(event)
        let sync = conversation!.sync(to: &transcript, change: change)

        switch sync {
        case .unchanged:
            return

        case let .textDelta(turnID, stepID, frameID, _, delta):
            transcriptRevision += 1
            // 99% 的流式 token 命中这里：不触发任何投影、不重建 entries、直接交给节拍器平滑推进。
            if pacer.acceptDelta(turnID: turnID, stepID: stepID, frameID: frameID, delta: delta) {
                return
            }
            // 新块首次出现非空白内容（或切换了活跃帧）：做一次增量重建并绑定新锚点。
            pacer.reset(clearLiveStream: true)
            rebuild(initialBurst: delta)

        case .structural:
            transcriptRevision += 1
            if case .itemDelta = change {
                // 工具入参 / 输出的流式增量：合并到 ~30Hz 节拍刷新，避免高频工具日志拖垮主线程。
                if pacer.currentAnchor != nil {
                    pacer.reset(clearLiveStream: true)
                }
                pacer.scheduleStructuralRebuild()
                return
            }
            pacer.reset(clearLiveStream: true)
            rebuild()
        }
    }

    /// 合并回报已应用的 legacy `seq`，避免每个 delta 都新建 Task 跳一次 actor。
    private func reportTranscriptSeq(_ seq: Int, immediate: Bool) {
        pendingReportedSeq = seq
        let delay: Duration = immediate ? .zero : .milliseconds(250)
        seqReporter.schedule(after: delay) { [weak self] in
            guard let self, let sessionID = self.sessionID, let latest = self.pendingReportedSeq else { return }
            await self.stream?.noteTranscriptSeq(sessionID, seq: latest)
        }
    }

    private func scheduleTranscriptReload(after delay: Duration = .milliseconds(300)) {
        transcriptReload.schedule(after: delay) { [weak self] in
            await self?.reload()
            guard let self, let sessionID = self.sessionID else { return }
            if self.conversation == nil {
                await self.stream?.subscribeTranscript(sessionID, since: self.transcript.seq)
            } else {
                await self.stream?.subscribe(to: sessionID)
            }
        }
    }
}

private extension Optional where Wrapped == String {
    /// 服务端对「没设置」有时给 nil、有时给空串，统一当 nil。
    var nonEmpty: String? {
        guard let self, !self.isEmpty else { return nil }
        return self
    }
}
