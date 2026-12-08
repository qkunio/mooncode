import AVFoundation
import Foundation
import Observation
import Speech

struct VoiceNotice: Identifiable, Equatable, Sendable {
    let id = UUID()
    let message: String
}

/// 苹果原生语音识别控制器（`SFSpeechRecognizer` + `AVAudioEngine`）。
///
/// 按住开始流式采集与端侧识别，实时输出 32 段波形电平与转写文本；
/// 松手结束识别并回填文字，上滑取消则立刻丢弃本次录音。
@MainActor
@Observable
final class VoiceInputController {
    enum State: Equatable {
        case idle
        case preparing
        case recording
        case finishing
    }

    enum ReleaseAction: Equatable, Sendable {
        case send
        case cancel
        case edit
    }

    private(set) var state: State = .idle
    private(set) var levels = [Float](repeating: 0.08, count: 32)
    private(set) var partialText = ""
    private(set) var releaseAction: ReleaseAction = .send
    private(set) var notice: VoiceNotice?

    var isActive: Bool { state != .idle }
    var isCapturing: Bool { state == .preparing || state == .recording }

    @ObservationIgnored private var session: NativeSpeechSession?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var operation = 0
    @ObservationIgnored private var onComplete: ((String, ReleaseAction) -> Void)?

    func start(onComplete: @escaping (String, ReleaseAction) -> Void) {
        guard !isActive else { return }
        operation += 1
        let currentOperation = operation
        self.onComplete = onComplete
        state = .preparing
        partialText = ""
        releaseAction = .send
        notice = nil
        levels = [Float](repeating: 0.08, count: 32)

        task = Task { [weak self] in
            guard let self else { return }

            let micGranted = await AVAudioApplication.requestRecordPermission()
            guard self.operation == currentOperation, !Task.isCancelled else { return }
            guard micGranted else {
                self.fail("无法使用麦克风，请在系统设置中允许访问")
                return
            }

            let speechStatus = await Self.requestSpeechAuthorization()
            guard self.operation == currentOperation, !Task.isCancelled else { return }
            guard speechStatus == .authorized else {
                self.fail("无法使用系统语音识别，请在系统设置中允许访问")
                return
            }

            do {
                let speechSession = try await Task.detached(priority: .userInitiated) { [weak self] in
                    try NativeSpeechSession(
                        onLevels: { levels in
                            Task { @MainActor in
                                guard let self, self.operation == currentOperation, self.state == .recording else { return }
                                self.levels = levels
                            }
                        },
                        onPartial: { text in
                            Task { @MainActor in
                                guard let self, self.operation == currentOperation, self.state == .recording else { return }
                                self.partialText = text
                            }
                        },
                        onLimit: {
                            Task { @MainActor in
                                guard let self, self.operation == currentOperation, self.state == .recording else { return }
                                self.notice = VoiceNotice(message: "单次录音已达上限，松手即可发送")
                            }
                        }
                    )
                }.value
                guard self.operation == currentOperation, !Task.isCancelled else {
                    speechSession.cancel()
                    return
                }
                self.session = speechSession
                self.state = .recording
                self.task = nil
            } catch {
                guard self.operation == currentOperation, !Task.isCancelled else { return }
                self.fail(error.localizedDescription)
            }
        }
    }

    /// 根据手指在窗口中的位置与相对起点的纵向位移，切换「发送 / 取消 / 编辑」三区状态（带滞回防抖）。
    func updateHold(location: CGPoint, initialLocation: CGPoint, windowSize: CGSize) {
        guard isCapturing else { return }
        let lift = initialLocation.y - location.y
        let domeTop = windowSize.height - 130
        let inUpperZones: Bool
        switch releaseAction {
        case .send:
            inUpperZones = lift > 48 || location.y < domeTop - 16
        case .cancel, .edit:
            inUpperZones = lift > 32 && location.y < domeTop + 8
        }

        guard inUpperZones else {
            releaseAction = .send
            return
        }

        let midX = windowSize.width / 2
        switch releaseAction {
        case .cancel:
            if location.x > midX + 16 { releaseAction = .edit }
        case .edit:
            if location.x < midX - 16 { releaseAction = .cancel }
        case .send:
            releaseAction = location.x < midX ? .cancel : .edit
        }
    }

    func releaseHold() {
        guard isCapturing else { return }
        let action = releaseAction
        guard action != .cancel, let session else {
            cancel()
            return
        }

        self.session = nil
        state = .finishing
        let currentOperation = operation
        let fallbackPartial = partialText
        let completion = onComplete

        task = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.operation == currentOperation { self.reset() }
            }
            let recognized = await session.finish(fallback: fallbackPartial)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard self.operation == currentOperation, !Task.isCancelled else { return }
            if recognized.isEmpty {
                self.notice = VoiceNotice(message: "未识别到语音内容")
            } else {
                completion?(recognized, action)
            }
        }
    }

    func cancel() {
        operation += 1
        session?.cancel()
        session = nil
        task?.cancel()
        reset()
    }

    func showNotice(_ message: String) {
        notice = VoiceNotice(message: message)
    }

    func clearNotice() {
        notice = nil
    }

    private func reset() {
        task = nil
        state = .idle
        releaseAction = .send
        partialText = ""
        onComplete = nil
        levels = [Float](repeating: 0.08, count: 32)
    }

    private func fail(_ message: String) {
        notice = VoiceNotice(message: message)
        cancel()
    }

    private nonisolated static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        let current = SFSpeechRecognizer.authorizationStatus()
        if current != .notDetermined {
            return current
        }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }
}

/// 封装 `AVAudioEngine` + `SFSpeechAudioBufferRecognitionRequest` 的线程安全会话。
///
/// 支持按住说话期间中途停顿：当系统端侧识别在静音后提前 `isFinal`、静音超时或重置当前句时，
/// 自动将已说内容固化到 `committedText` 并无缝续接新一轮识别请求，确保文字绝不因停顿消失。
private final class NativeSpeechSession: @unchecked Sendable {
    private static let maxDuration: TimeInterval = 58

    private let engine = AVAudioEngine()
    private let recognizer: SFSpeechRecognizer
    private let lock = NSLock()
    private let onLevels: @Sendable ([Float]) -> Void
    private let onPartial: @Sendable (String) -> Void
    private let onLimit: @Sendable () -> Void

    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var requestGeneration = 0

    /// 停顿前已固化的历史段落 + 当前正在识别的句子，合并为完整展示文本。
    private var committedText = ""
    private var currentUtterance = ""
    private var lastTextUpdateAt = Date.distantPast

    private var isFinished = false
    private var isAudioStopped = false
    private var tapInstalled = false
    private var sessionActive = false
    private var reachedLimit = false
    private var startedAt = Date.now
    private var finalWaiter: ((String) -> Void)?

    enum SpeechError: LocalizedError {
        case unavailable
        case invalidAudioFormat

        var errorDescription: String? {
            switch self {
            case .unavailable: "当前设备暂不可用系统语音识别，请稍后重试"
            case .invalidAudioFormat: "无法启动麦克风输入，请检查设备权限"
            }
        }
    }

    init(
        onLevels: @escaping @Sendable ([Float]) -> Void,
        onPartial: @escaping @Sendable (String) -> Void,
        onLimit: @escaping @Sendable () -> Void
    ) throws {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
            ?? SFSpeechRecognizer(locale: .current)
            ?? SFSpeechRecognizer(),
              recognizer.isAvailable else {
            throw SpeechError.unavailable
        }
        self.recognizer = recognizer
        self.onLevels = onLevels
        self.onPartial = onPartial
        self.onLimit = onLimit

        do {
            try startCapture()
        } catch {
            cancel()
            throw error
        }
    }

    private func startCapture() throws {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
        try? audioSession.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        sessionActive = true

        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw SpeechError.invalidAudioFormat
        }

        startedAt = .now
        lock.withLock {
            startNewRecognitionLocked()
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.handleAudioBuffer(buffer)
        }
        tapInstalled = true

        engine.prepare()
        try engine.start()
    }

    /// 必须在持有 `lock` 时调用：创建新一轮流式识别请求，供首次启动或停顿后无缝续接。
    private func startNewRecognitionLocked() {
        recognitionTask?.cancel()
        recognitionTask = nil

        requestGeneration += 1
        let generation = requestGeneration
        let newRequest = SFSpeechAudioBufferRecognitionRequest()
        newRequest.shouldReportPartialResults = true
        newRequest.addsPunctuation = true
        newRequest.taskHint = .dictation
        if recognizer.supportsOnDeviceRecognition {
            newRequest.requiresOnDeviceRecognition = true
        }
        request = newRequest

        recognitionTask = recognizer.recognitionTask(with: newRequest) { [weak self] result, error in
            self?.handleRecognition(generation: generation, result: result, error: error)
        }
    }

    private func combinedTextLocked() -> String {
        Self.joinSegments(committedText, currentUtterance)
    }

    private static func joinSegments(_ head: String, _ tail: String) -> String {
        let a = head.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = tail.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        if a.last?.isASCII == true && b.first?.isASCII == true {
            return "\(a) \(b)"
        }
        return "\(a)\(b)"
    }

    private func handleAudioBuffer(_ buffer: AVAudioPCMBuffer) {
        var activeRequest: SFSpeechAudioBufferRecognitionRequest?
        var notifyLimit = false
        lock.lock()
        if !isAudioStopped && !isFinished {
            if !reachedLimit && Date.now.timeIntervalSince(startedAt) >= Self.maxDuration {
                reachedLimit = true
                notifyLimit = true
            }
            if !reachedLimit {
                activeRequest = request
            }
        }
        lock.unlock()

        if let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 {
            let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            onLevels(Self.makeLevels(samples))
        }
        activeRequest?.append(buffer)
        if notifyLimit {
            onLimit()
        }
    }

    private func handleRecognition(
        generation: Int,
        result: SFSpeechRecognitionResult?,
        error: (any Error)?
    ) {
        var waiterToResume: ((String) -> Void)?
        var resolvedText = ""
        var partialToEmit: String?

        lock.lock()
        guard generation == requestGeneration else {
            lock.unlock()
            return
        }

        let now = Date.now
        if let result {
            let trimmed = result.bestTranscription.formattedString
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                // 防止系统在停顿后隐式重置内部句段导致前文突然消失：
                // 若停顿超过 0.7s 后新文本明显变短且与前文无关，先固化前文再记录新句。
                if !currentUtterance.isEmpty,
                   now.timeIntervalSince(lastTextUpdateAt) > 0.7,
                   trimmed.count < max(2, currentUtterance.count / 2),
                   !currentUtterance.hasPrefix(trimmed),
                   !trimmed.hasPrefix(currentUtterance) {
                    committedText = Self.joinSegments(committedText, currentUtterance)
                }
                currentUtterance = trimmed
                lastTextUpdateAt = now
                partialToEmit = combinedTextLocked()
            }

            if result.isFinal {
                if isAudioStopped {
                    isFinished = true
                    resolvedText = combinedTextLocked()
                    waiterToResume = finalWaiter
                    finalWaiter = nil
                } else {
                    // 手指仍按着，只是停顿导致系统提前结束了本句：固化已识别文本并无缝开下一段识别。
                    committedText = combinedTextLocked()
                    currentUtterance = ""
                    if !committedText.isEmpty {
                        partialToEmit = committedText
                    }
                    startNewRecognitionLocked()
                }
            }
        }

        if error != nil {
            if isAudioStopped {
                isFinished = true
                resolvedText = combinedTextLocked()
                waiterToResume = finalWaiter
                finalWaiter = nil
            } else if !isFinished {
                // 按住停顿期间若系统抛出静音超时等瞬时错误，保留已说内容并静默重启识别器。
                committedText = combinedTextLocked()
                currentUtterance = ""
                if !committedText.isEmpty {
                    partialToEmit = committedText
                }
                startNewRecognitionLocked()
            }
        }
        lock.unlock()

        if let partialToEmit {
            onPartial(partialToEmit)
        }
        waiterToResume?(resolvedText)
    }

    /// 停止麦克风并通知识别器收尾，最多等待 900ms 拿最终标点结果，超时则立即返回已有文本。
    func finish(fallback: String) async -> String {
        stopAudio(endRecognitionAudio: true)

        let immediate: String? = lock.withLock {
            if isFinished {
                let text = combinedTextLocked()
                return text.isEmpty ? fallback : text
            }
            return nil
        }
        if let immediate {
            cleanupTask()
            return immediate
        }

        let result = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            var alreadyDone: String?
            lock.lock()
            if isFinished {
                let text = combinedTextLocked()
                alreadyDone = text.isEmpty ? fallback : text
            } else {
                finalWaiter = { text in
                    continuation.resume(returning: text.isEmpty ? fallback : text)
                }
            }
            lock.unlock()

            if let alreadyDone {
                continuation.resume(returning: alreadyDone)
                return
            }

            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.9) { [weak self] in
                guard let self else { return }
                var timedOutWaiter: ((String) -> Void)?
                var current = ""
                self.lock.lock()
                if let waiter = self.finalWaiter {
                    self.finalWaiter = nil
                    self.isFinished = true
                    current = self.combinedTextLocked()
                    timedOutWaiter = waiter
                }
                self.lock.unlock()
                timedOutWaiter?(current)
            }
        }

        cleanupTask()
        return result
    }

    func cancel() {
        var waiterToResume: ((String) -> Void)?
        lock.lock()
        isFinished = true
        requestGeneration += 1
        waiterToResume = finalWaiter
        finalWaiter = nil
        lock.unlock()

        stopAudio(endRecognitionAudio: false)
        cleanupTask()
        waiterToResume?("")
    }

    private func stopAudio(endRecognitionAudio: Bool) {
        let requestToEnd: SFSpeechAudioBufferRecognitionRequest? = lock.withLock {
            guard !isAudioStopped else { return nil }
            isAudioStopped = true
            return endRecognitionAudio ? request : nil
        }

        if engine.isRunning {
            engine.stop()
        }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        requestToEnd?.endAudio()
        if sessionActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            sessionActive = false
        }
    }

    private func cleanupTask() {
        let taskToCancel: SFSpeechRecognitionTask? = lock.withLock {
            let t = recognitionTask
            recognitionTask = nil
            request = nil
            return t
        }
        taskToCancel?.cancel()
    }

    private static func makeLevels(_ values: [Float]) -> [Float] {
        guard !values.isEmpty else { return [Float](repeating: 0.08, count: 32) }
        return (0 ..< 32).map { bar in
            let start = bar * values.count / 32
            let end = max(start + 1, (bar + 1) * values.count / 32)
            let slice = values[start ..< min(end, values.count)]
            let rms = sqrt(slice.reduce(0) { $0 + $1 * $1 } / Float(slice.count))
            return min(1, max(0.08, rms * 7))
        }
    }
}
