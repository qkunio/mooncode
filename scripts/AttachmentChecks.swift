import Foundation

/// Uses the actual ChatModel with a recording demo backend; no real account or model calls.
private actor AttachmentCheckClient: KapServicing {
    struct Upload: Sendable {
        let data: Data
        let name: String
        let mediaType: String
        let file: UploadedFile
    }

    let base = DemoClient(deviceID: "demo-macbook-pro")
    var uploads: [Upload] = []
    var prompts: [PromptBody] = []
    var failNextPrompt = false
    var nextPromptAccepted: PromptAccepted?
    var nextTranscriptPage: TranscriptPage?
    var lastActivatedSkillPromptID: String?
    var nextSkillActivation: SkillActivationResponse?
    var failUploadAt: Int?
    var uploadAttempts = 0
    var beforeResponse: (@Sendable () async -> Void)?

    func failPromptOnce() { failNextPrompt = true }
    func respondNextPrompt(_ accepted: PromptAccepted) { nextPromptAccepted = accepted }
    func respondNextTranscript(_ page: TranscriptPage) { nextTranscriptPage = page }
    func respondNextSkillActivation(_ response: SkillActivationResponse) { nextSkillActivation = response }
    func failUploadOnce(at attempt: Int) { failUploadAt = attempt }
    func echoBeforeResponse(_ callback: @escaping @Sendable () async -> Void) { beforeResponse = callback }

    func uploadFile(_ data: Data, name: String, mediaType: String) async throws -> UploadedFile {
        uploadAttempts += 1
        if uploadAttempts == failUploadAt {
            failUploadAt = nil
            throw KapError.api(code: 50001, message: "test upload failure")
        }
        let file = UploadedFile(id: "upload-\(uploadAttempts)", name: name, mediaType: mediaType, size: data.count)
        uploads.append(Upload(data: data, name: name, mediaType: mediaType, file: file))
        return file
    }

    func sendPrompt(_ body: PromptBody, to sessionID: String) async throws -> PromptAccepted {
        prompts.append(body)
        if failNextPrompt {
            failNextPrompt = false
            throw KapError.api(code: 50001, message: "test prompt failure")
        }
        if let override = nextPromptAccepted {
            nextPromptAccepted = nil
            if let callback = beforeResponse { beforeResponse = nil; await callback() }
            return override
        }
        let accepted = try await base.sendPrompt(body, to: sessionID)
        if let callback = beforeResponse { beforeResponse = nil; await callback() }
        return accepted
    }

    var beforeQueueResponse: (@Sendable () async -> Void)?
    func queueUpdateBeforeResponse(_ callback: @escaping @Sendable () async -> Void) {
        beforeQueueResponse = callback
    }
    func listPrompts(in sessionID: String) async throws -> PromptListResponse {
        let response = try await base.listPrompts(in: sessionID)
        if let callback = beforeQueueResponse { beforeQueueResponse = nil; await callback() }
        return response
    }

    func workspaces() async throws -> [Workspace] { try await base.workspaces() }
    func addWorkspace(root: String) async throws -> Workspace { try await base.addWorkspace(root: root) }
    func browseFs(_ path: String) async throws -> FsBrowse { try await base.browseFs(path) }
    func fsHome() async throws -> FsHome { try await base.fsHome() }
    func listFiles(_ sessionID: String, path: String) async throws -> FsList {
        try await base.listFiles(sessionID, path: path)
    }
    func readFile(_ sessionID: String, path: String) async throws -> FsContent {
        try await base.readFile(sessionID, path: path)
    }
    func downloadFile(_ sessionID: String, path: String) async throws -> URL {
        try await base.downloadFile(sessionID, path: path)
    }
    func sessions(pageSize: Int) async throws -> SessionList { try await base.sessions(pageSize: pageSize) }
    func models() async throws -> [ModelInfo] { try await base.models() }
    func configDefaults() async throws -> ServerConfigDefaults { try await base.configDefaults() }
    func updateConfig(_ patch: ServerConfigPatch) async throws -> ServerConfigDefaults {
        try await base.updateConfig(patch)
    }
    func providers() async throws -> [ProviderItem] { try await base.providers() }
    func provider(_ id: String) async throws -> ProviderItem { try await base.provider(id) }
    func configModels() async throws -> [ConfigModelEntry] { try await base.configModels() }
    func createProvider(_ body: ProviderWriteBody) async throws { try await base.createProvider(body) }
    func replaceProvider(_ id: String, body: ProviderWriteBody) async throws {
        try await base.replaceProvider(id, body: body)
    }
    func deleteProvider(_ id: String) async throws { try await base.deleteProvider(id) }
    func refreshProvider(_ id: String) async throws { try await base.refreshProvider(id) }
    func catalogProviders() async throws -> [CatalogProvider] { try await base.catalogProviders() }
    func importCatalogProvider(catalogID: String, id: String?, apiKey: String, baseURL: String?) async throws {
        try await base.importCatalogProvider(catalogID: catalogID, id: id, apiKey: apiKey, baseURL: baseURL)
    }
    func usage() async throws -> PlanUsage { try await base.usage() }
    func userInfo() async throws -> KimiUser? { try await base.userInfo() }
    func status(_ id: String) async throws -> SessionRuntimeStatus { try await base.status(id) }
    func updateProfile(_ id: String, agentConfig: AgentConfigPatch) async throws -> SessionSummary {
        try await base.updateProfile(id, agentConfig: agentConfig)
    }
    func renameSession(_ id: String, title: String) async throws -> SessionSummary {
        try await base.renameSession(id, title: title)
    }
    func deleteSession(_ id: String) async throws { try await base.deleteSession(id) }
    func transcript(_ id: String, pageSize: Int, beforeTurn: String?) async throws -> TranscriptPage {
        if let override = nextTranscriptPage {
            nextTranscriptPage = nil
            return override
        }
        return try await base.transcript(id, pageSize: pageSize, beforeTurn: beforeTurn)
    }
    func undo(_ id: String, count: Int) async throws { try await base.undo(id, count: count) }
    func createSession(in workspace: Workspace, agentConfig: AgentConfigPatch) async throws -> SessionSummary {
        try await base.createSession(in: workspace, agentConfig: agentConfig)
    }
    func abort(_ id: String) async throws { try await base.abort(id) }
    func activateSkill(
        _ name: String,
        in sessionID: String,
        args: String?,
        attachments: [PromptBody.Part],
        promptID: String?
    ) async throws -> SkillActivationResponse {
        lastActivatedSkillPromptID = promptID
        if let override = nextSkillActivation {
            nextSkillActivation = nil
            return override
        }
        return try await base.activateSkill(
            name, in: sessionID, args: args, attachments: attachments, promptID: promptID
        )
    }
    func pendingApprovals(_ id: String) async throws -> ApprovalList { try await base.pendingApprovals(id) }
    func resolve(approval id: String, in session: String, with decision: ApprovalDecisionBody) async throws -> Bool {
        try await base.resolve(approval: id, in: session, with: decision)
    }
    func pendingQuestions(_ id: String) async throws -> QuestionList { try await base.pendingQuestions(id) }
    func answer(question id: String, in session: String, with body: QuestionAnswerBody) async throws -> Bool {
        try await base.answer(question: id, in: session, with: body)
    }
    func dismiss(question id: String, in session: String) async throws {
        try await base.dismiss(question: id, in: session)
    }
}

/// 每种 session 路径对应一个固定响应，不使用全局可变状态，也不访问真实服务器。
private final class PromptProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        let path = url.path
        let put = request.httpMethod == "PUT"
        var status = 200
        var json = #"{"code":0,"msg":"ok","data":{"prompt_id":"p","status":"running","accepted_as":"turn","turn_id":"t"}}"#
        if path.contains(":activate") {
            precondition(request.httpMethod == "POST")
            if path.contains("/held-skill:activate") {
                json = #"{"code":0,"msg":"ok","data":{"activated":true,"skill_name":"held-skill","held":true,"prompt_id":"skill-held"}}"#
            } else if path.contains("/legacy-skill:activate") {
                json = #"{"code":0,"msg":"ok","data":{"activated":true,"skill_name":"legacy-skill"}}"#
            } else {
                json = #"{"code":0,"msg":"ok","data":{"activated":true,"skill_name":"summarize","prompt_id":"skill-p1"}}"#
            }
        } else if path.contains("/old/") || path.contains("/old-steer/") {
            if put {
                status = path.contains("/old/") ? 404 : 405
            } else {
                precondition(request.httpMethod == "POST")
                precondition(path.hasSuffix("/old/prompts") || path.hasSuffix("/old-steer/steer"))
                json = #"{"code":0,"msg":"ok","data":{"prompt_id":"legacy","status":"queued"}}"#
            }
        } else {
            precondition(put && path.hasSuffix("/prompts/p"))
            if path.contains("/conflict/") {
                json = #"{"code":40927,"msg":"conflict","data":null}"#
            } else if path.contains("/limit/") {
                json = #"{"code":41307,"msg":"too large","data":null,"details":{"limit_bytes":1048576}}"#
            } else if path.contains("/ack/") {
                json = #"{"code":0,"msg":"ok","data":{"prompt_id":"p","user_message_id":"p","content":[{"type":"text","text":"check"}],"created_at":"2026-12-23T10:00:00Z","accepted_as":"turn","submitted":true}}"#
            } else if path.contains("/aborted/") {
                json = #"{"code":0,"msg":"ok","data":{"prompt_id":"p","user_message_id":"p","content":[{"type":"text","text":"check"}],"created_at":"2026-12-23T10:00:00Z","submitted":false,"aborted":true}}"#
            } else if path.contains("/queue/") {
                json = #"{"code":0,"msg":"ok","data":{"prompt_id":"p","accepted_as":"queue"}}"#
            } else if path.contains("/timeout/") {
                client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
                return
            } else {
                precondition(path.contains("/turn/"))
            }
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@main
struct AttachmentChecks {
    @MainActor
    static func main() async throws {
        let endpoint = Endpoint(baseURL: URL(string: "http://127.0.0.1:1")!, deviceID: "test", displayName: "Test")
        let config = ComposerConfig(permission: .manual, modelID: nil, effort: nil)
        let client = AttachmentCheckClient()
        let workspace = try await client.workspaces().first!
        let session = try await client.createSession(in: workspace, agentConfig: config.patch)
        func makeChat(_ backend: AttachmentCheckClient, session: SessionSummary) -> ChatModel {
            ChatModel(session: session, workspace: workspace, config: config, client: backend,
                      endpoint: endpoint, tokenProvider: { nil }, liveUpdates: false,
                      onSessionCreated: { _ in }, onConfigChanged: { _ in })
        }

        let network = URLSessionConfiguration.ephemeral
        network.protocolClasses = [PromptProtocol.self]
        let transport = URLSession(configuration: network)
        defer { transport.invalidateAndCancel() }
        let kap = KapClient(endpoint: endpoint, tokenProvider: { nil }, session: transport)
        var request = PromptBody.make(text: "check", images: [], files: [], config: config.patch)
        request.submissionID = "p"
        let turn = try await kap.sendPrompt(request, to: "turn")
        let queued = try await kap.sendPrompt(request, to: "queue")
        let legacy = try await kap.sendPrompt(request, to: "old")
        let legacySteer = try await kap.steerPrompt(request, to: "old-steer")
        precondition(turn.turnID == "t" && !turn.isQueued && queued.isQueued)
        precondition(legacy.isQueued && legacySteer.promptID == "legacy")
        do {
            _ = try await kap.sendPrompt(request, to: "conflict")
            preconditionFailure("Conflicting PUT must not fall back")
        } catch KapError.api(code: 40927, message: _) {}
        do {
            _ = try await kap.sendPrompt(request, to: "timeout")
            preconditionFailure("Ambiguous PUT must not fall back")
        } catch let error as URLError where error.code == .timedOut {}
        do {
            _ = try await kap.sendPrompt(request, to: "limit")
            preconditionFailure("Expected server limit")
        } catch let error as KapError {
            precondition(error.localizedDescription.contains("1 MiB"))
        }
        var probe = PromptBody(content: [.text("x")], model: nil, thinking: nil, permissionMode: nil)
        probe.delivery = .queue
        let sample = try JSONEncoder().encode(probe)
        precondition(!String(decoding: sample, as: UTF8.self).contains("submissionID"))
        let overhead = sample.count - 1
        let exact = String(repeating: "x", count: KapClient.promptBodyLimit - overhead)
        var atLimit = PromptBody(content: [.text(exact)], model: nil, thinking: nil, permissionMode: nil)
        atLimit.submissionID = "p"
        let atLimitReceipt = try await kap.sendPrompt(atLimit, to: "turn")
        precondition(atLimitReceipt.turnID == "t")
        let large = String(repeating: "中", count: KapClient.promptBodyLimit / 3 + 1)
        do {
            _ = try await kap.sendPrompt(.make(text: large, images: [], files: [], config: config.patch), to: "oversize")
            preconditionFailure("Expected local byte limit")
        } catch let error as KapError {
            precondition(error.localizedDescription.contains("8 MiB"))
        }

        let queueChat = makeChat(client, session: session)
        defer { queueChat.stop() }
        func snapshot(_ json: String) throws -> PromptQueueFrame {
            try JSONDecoder().decode(PromptQueueFrame.self, from: Data(json.utf8))
        }
        let first = try snapshot(#"{"inputs":[{"prompt_id":"a","skills":[{"name":"summarize"}]},{"prompt_id":"b","content":[{"type":"text","text":"hello"}]}]}"#)
        queueChat.applyQueue(first, sessionID: "other")
        precondition(queueChat.queuedPrompts.isEmpty)
        await client.queueUpdateBeforeResponse {
            await queueChat.applyQueue(first, sessionID: session.id)
        }
        await queueChat.refreshQueue()
        precondition(!queueChat.isRefreshingQueue)
        precondition(queueChat.queuedPrompts.map(\.id) == ["a", "b"])
        precondition(queueChat.queuedPrompts.first?.skillName == "summarize")
        let changed = try snapshot(#"{"inputs":[{"prompt_id":"b"},{"prompt_id":"c"}],"canceled_prompt_ids":["a"]}"#)
        queueChat.applyQueue(changed, sessionID: session.id)
        precondition(queueChat.queuedPrompts.map(\.id) == ["b", "c"])
        queueChat.applyQueue(try snapshot(#"{"inputs":[]}"#), sessionID: session.id)
        precondition(queueChat.queuedPrompts.isEmpty)

        // An in-flight queue submission can be acknowledged and withdrawn before HTTP returns.
        let raceBackend = AttachmentCheckClient()
        let queueSession = try await raceBackend.createSession(in: workspace, agentConfig: config.patch)
        let busy = makeChat(raceBackend, session: queueSession)
        defer { busy.stop() }
        await busy.send("start")
        await raceBackend.echoBeforeResponse {
            let id = await raceBackend.prompts.last!.submissionID
            await busy.applyQueue(PromptQueueFrame(inputs: [ServerPromptItem(promptID: id)], canceledPromptIDs: nil), sessionID: queueSession.id)
            await busy.applyQueue(PromptQueueFrame(inputs: [], canceledPromptIDs: [id]), sessionID: queueSession.id)
        }
        await busy.enqueue("withdrawn")
        precondition(busy.queuedPrompts.isEmpty)
        await raceBackend.failPromptOnce()
        await busy.enqueue("retry queued")
        let failedQueue = busy.optimisticPrompts.first { $0.failed && $0.wasQueued }!
        await busy.retry(failedQueue)
        let queuedAttempts = await raceBackend.prompts.suffix(2)
        precondition(queuedAttempts.count == 2 && queuedAttempts.first?.submissionID == queuedAttempts.last?.submissionID)
        precondition(!busy.optimisticPrompts.contains { $0.id == failedQueue.id && $0.failed })

        // Four images exceed the JSON parser limit even without base64 inflation.
        let imageBytes = (0..<4).map { Data(repeating: UInt8($0 + 1), count: 1024 * 1024) }
        let chat = makeChat(client, session: session)
        defer { chat.stop() }
        chat.attachments = imageBytes.map { .image(jpeg: $0, thumbnail: Data()) }
            + [.file(name: "notes.txt", mediaType: "text/plain", data: Data("notes".utf8))]
        await chat.send("inspect the images")
        let uploads = await client.uploads
        let prompts = await client.prompts
        precondition(chat.errorMessage == nil && chat.attachments.isEmpty)
        precondition(uploads.count == 5 && prompts.count == 1)
        for i in 0..<4 {
            precondition(uploads[i].data == imageBytes[i] && uploads[i].mediaType == "image/jpeg")
            precondition(uploads[i].name.hasSuffix(".jpg"))
        }
        let encoded = try JSONEncoder().encode(prompts[0])
        precondition(encoded.count < 2048, "Image bytes must not inflate the prompt JSON")
        let content = try JSONDecoder().decode(JSONValue.self, from: encoded)["content"]!.arrayValue!
        precondition(content.count == 6)
        for i in 0..<4 {
            precondition(content[i]["type"]?.stringValue == "image")
            precondition(content[i]["source"]?["kind"]?.stringValue == "file")
            precondition(content[i]["source"]?["file_id"]?.stringValue == uploads[i].file.id)
            precondition(content[i]["source"]?["data"] == nil)
        }
        precondition(content[4]["type"]?.stringValue == "file")
        precondition(content[5]["text"]?.stringValue == "inspect the images")

        // A failed prompt keeps its attachments. Retry must not consume an unrelated new draft.
        let retryClient = AttachmentCheckClient()
        await retryClient.failPromptOnce()
        let retrySession = try await retryClient.createSession(in: workspace, agentConfig: config.patch)
        let retryChat = makeChat(retryClient, session: retrySession)
        defer { retryChat.stop() }
        let image = Attachment.image(jpeg: imageBytes[0], thumbnail: Data())
        retryChat.attachments = [image]
        await retryChat.send("retry the image")
        let failed = retryChat.optimisticPrompts.first!
        precondition(failed.failed && failed.attachmentCount == 1)
        let nextDraft = Attachment.file(name: "next.txt", mediaType: "text/plain", data: Data())
        retryChat.attachments = [nextDraft]
        await retryChat.retry(failed)
        let retryUploads = await retryClient.uploads
        let retryPrompts = await retryClient.prompts
        precondition(retryUploads.count == 1 && retryUploads.allSatisfy { $0.data == imageBytes[0] })
        precondition(retryPrompts.count == 2)
        precondition(retryPrompts[0].submissionID == retryPrompts[1].submissionID)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let attempts = try retryPrompts.map { try encoder.encode($0) }
        precondition(attempts[0] == attempts[1])
        precondition(retryChat.attachments.map(\.id) == [nextDraft.id])
        precondition(retryChat.optimisticPrompts.count == 1 && !retryChat.optimisticPrompts[0].failed)

        // Interrupted uploads do not submit a partial prompt; all attachments survive the retry.
        let uploadClient = AttachmentCheckClient()
        await uploadClient.failUploadOnce(at: 2)
        let uploadSession = try await uploadClient.createSession(in: workspace, agentConfig: config.patch)
        let uploadChat = makeChat(uploadClient, session: uploadSession)
        defer { uploadChat.stop() }
        uploadChat.attachments = [image, nextDraft]
        await uploadChat.send("both attachments")
        let beforeRetry = await uploadClient.prompts
        precondition(beforeRetry.isEmpty && uploadChat.optimisticPrompts[0].failed)
        precondition(uploadChat.optimisticPrompts[0].attachmentCount == 2)
        await uploadChat.retry(uploadChat.optimisticPrompts[0])
        let afterRetry = await uploadClient.prompts
        precondition(afterRetry.count == 1 && afterRetry[0].content.count == 3)

        // Reject an oversized attachment before any network request.
        let realClient = KapClient(endpoint: endpoint, tokenProvider: { nil })
        do {
            _ = try await realClient.uploadFile(Data(count: Attachment.maxUploadBytes + 1), name: "large.jpg", mediaType: "image/jpeg")
            preconditionFailure("Oversized upload was not rejected")
        } catch let KapError.api(code, message) {
            precondition(code == -1 && message.contains("9 MB"))
        }

        // The original image-only bug: an empty prompt needs receipt identity, not text equality.
        let onlyClient = AttachmentCheckClient()
        let onlySession = try await onlyClient.createSession(in: workspace, agentConfig: config.patch)
        let onlyChat = makeChat(onlyClient, session: onlySession)
        defer { onlyChat.stop() }
        onlyChat.attachments = [image, image]
        await onlyChat.send("")
        precondition(onlyChat.optimisticPrompts.count == 1)
        await onlyChat.reload()
        precondition(onlyChat.optimisticPrompts.isEmpty, "Accepted image-only bubble must disappear")
        let userImages = onlyChat.entries.compactMap { entry -> UserEntry? in
            if case let .user(user) = entry.kind { return user }
            return nil
        }
        precondition(userImages.count == 1 && userImages[0].text.isEmpty && userImages[0].attachments.count == 2)
        precondition(Set(userImages[0].attachments.map(\.id)).count == 2, "Same filenames must keep distinct image identities")
        precondition(userImages[0].attachments.allSatisfy { $0.source != nil })

        // A historical identical message must not swallow the current pending bubble.
        let repeatedClient = AttachmentCheckClient()
        let repeatedSession = try await repeatedClient.createSession(in: workspace, agentConfig: config.patch)
        let repeatedChat = makeChat(repeatedClient, session: repeatedSession)
        defer { repeatedChat.stop() }
        await repeatedChat.send("repeat")
        await repeatedChat.reload()
        await repeatedChat.abort()
        await repeatedChat.reload()
        await repeatedChat.send("repeat")
        precondition(repeatedChat.optimisticPrompts.count == 1, "Old text cannot acknowledge a new submission")
        await repeatedChat.reload()
        precondition(repeatedChat.optimisticPrompts.isEmpty)

        // WS echo can arrive before HTTP acceptance; reconcile again when the receipt arrives.
        let raceClient = AttachmentCheckClient()
        let raceSession = try await raceClient.createSession(in: workspace, agentConfig: config.patch)
        let raceChat = makeChat(raceClient, session: raceSession)
        defer { raceChat.stop() }
        await raceClient.echoBeforeResponse { await raceChat.reload() }
        raceChat.attachments = [image]
        await raceChat.send("")
        precondition(raceChat.optimisticPrompts.isEmpty)

        // Upstream file mentions coexist with uploaded images and survive failed-prompt retries.
        let mentionClient = AttachmentCheckClient()
        await mentionClient.failPromptOnce()
        let mentionSession = try await mentionClient.createSession(in: workspace, agentConfig: config.patch)
        let mentionChat = makeChat(mentionClient, session: mentionSession)
        defer { mentionChat.stop() }
        let mentionedFile = FsEntry(path: "docs/notes.md", name: "notes.md")
        mentionChat.addMention(mentionedFile)
        mentionChat.addMention(mentionedFile)
        mentionChat.attachments.append(image)
        await mentionChat.send("inspect together")
        let failedMention = mentionChat.optimisticPrompts.first!
        precondition(failedMention.failed && failedMention.attachments.count == 1)
        let splitMention = ConversationBuilder.splitMentions(failedMention.text)
        precondition(splitMention.text == "inspect together" && splitMention.mentions.count == 1)
        precondition(splitMention.mentions[0].previewEntry?.path == mentionedFile.path)
        precondition(splitMention.mentions[0].source == nil)
        mentionChat.attachments = [nextDraft]
        await mentionClient.echoBeforeResponse { await mentionChat.reload() }
        await mentionChat.retry(failedMention)
        let mentionUploads = await mentionClient.uploads
        let mentionPrompts = await mentionClient.prompts
        precondition(mentionUploads.count == 1 && mentionUploads.allSatisfy { $0.mediaType == "image/jpeg" })
        precondition(mentionPrompts.count == 2)
        precondition(mentionPrompts[0].content.count == 2 && mentionPrompts[1].content.count == 2)
        precondition(mentionChat.attachments.map(\.id) == [nextDraft.id])
        precondition(mentionChat.optimisticPrompts.isEmpty, "Mention and image echo must acknowledge by receipt")
        let mentionUsers = mentionChat.entries.compactMap { entry -> UserEntry? in
            if case let .user(user) = entry.kind { return user }
            return nil
        }
        precondition(mentionUsers.count == 1 && mentionUsers[0].text == "inspect together")
        precondition(mentionUsers[0].attachments.count == 2)
        precondition(mentionUsers[0].attachments[0].previewEntry?.path == mentionedFile.path)
        precondition(mentionUsers[0].attachments[1].isImage && mentionUsers[0].attachments[1].source != nil)
        precondition(Set(mentionUsers[0].attachments.map(\.id)).count == 2)
        let repeatedMentions = ConversationBuilder.splitMentions("[notes](docs/notes.md) [notes](docs/notes.md)").mentions
        precondition(Set(repeatedMentions.map(\.id)).count == 2)
        let folderMention = ConversationBuilder.splitMentions("[docs](docs/)").mentions.first!
        precondition(folderMention.previewEntry == nil)

        let localLink = FsEntry(markdownLink: URL(string: "docs/hello%20world.md#L12")!)
        precondition(localLink?.path == "docs/hello world.md" && localLink?.name == "hello world.md")
        let parsedMarkdown = try AttributedString(markdown: "[说明](docs/hello%20world.md#L12)")
        let parsedLink = parsedMarkdown.runs.compactMap(\.link).first!
        precondition(FsEntry(markdownLink: parsedLink) == localLink)
        let absoluteLink = FsEntry(markdownLink: URL(string: "file:///tmp/Moon%20Code.md")!)
        precondition(absoluteLink?.path == "/tmp/Moon Code.md" && absoluteLink?.name == "Moon Code.md")
        let windowsLink = FsEntry(markdownLink: URL(string: #"C:\Projects\Moon%20Code.md"#)!)
        precondition(windowsLink?.path == #"C:\Projects\Moon Code.md"# && windowsLink?.name == "Moon Code.md")
        let windowsSlashLink = FsEntry(markdownLink: URL(string: "C:/Projects/Moon%20Code.md")!)
        precondition(windowsSlashLink?.path == "C:/Projects/Moon Code.md")
        for external in ["https://kimi.com/README.md", "//kimi.com/README.md", "#section", "mailto:dev@kimi.com"] {
            precondition(FsEntry(markdownLink: URL(string: external)!) == nil)
        }
        precondition(FsEntry(markdownLink: URL(string: "docs/")!) == nil)

        let notice = #"Attached file "简历.pdf" (application/pdf, 265902 bytes): /Users/test/.kimi-code/sessions/attachments/f_1-简历.pdf — open it with the Read tool"#
        precondition(ConversationBuilder.stripInjected(notice, attachmentCount: 1).isEmpty)
        precondition(ConversationBuilder.stripInjected(notice + "\n请总结这份简历", attachmentCount: 1) == "请总结这份简历")
        precondition(ConversationBuilder.stripInjected(notice + "\n" + notice, attachmentCount: 1) == notice)
        precondition(ConversationBuilder.stripInjected(notice, attachmentCount: 0) == notice)
        let encodedNotice = String(data: try JSONEncoder().encode(notice), encoding: .utf8)!
        let attachmentPage = try JSONDecoder().decode(TranscriptPage.self, from: Data("""
            {"items":[{"kind":"turn","turnId":"t_1","ordinal":1,"state":"completed",\
            "prompt":\(encodedNotice),"attachmentIds":["file-1"],"steps":[]}],\
            "attachments":[{"attachmentId":"file-1","mediaType":"application/pdf","name":"简历.pdf","size":265902}],\
            "meta":{},"has_more":false}
            """.utf8))
        let attachmentUsers = ConversationBuilder.build(TranscriptState(page: attachmentPage)).compactMap { entry -> UserEntry? in
            if case let .user(user) = entry.kind { return user }
            return nil
        }
        precondition(attachmentUsers.count == 1)
        precondition(attachmentUsers[0].text.isEmpty && attachmentUsers[0].attachments.map(\.name) == ["简历.pdf"])
        let outside = KapError.api(code: KapErrorCode.filePathEscapesWorkspace, message: #"path "../secret" escapes workspace"#)
        precondition(outside.localizedDescription == "无法访问此文件：路径超出当前工作区，或符号链接指向工作区外。请选择工作区内的文件。")
        let other = KapError.api(code: KapErrorCode.fileNotFound, message: "Path outside workspace (read): /tmp/test")
        precondition(other.localizedDescription == "Path outside workspace (read): /tmp/test（code 40409）")
        precondition(KapError.http(status: 0, body: "Not connected").localizedDescription == "当前设备已离线。")
        precondition(KapError.api(code: -1, message: "Not connected").localizedDescription == "当前设备已离线。")
        precondition(KapError.notConnected.localizedDescription == "当前设备已离线。")
        precondition(KapError.http(status: 500, body: "other failure").localizedDescription == "HTTP 500：other failure")
        precondition(KapError.isCancellation(CancellationError()))
        precondition(KapError.isCancellation(KapError.cancelled))
        precondition(KapError.isCancellation(URLError(.cancelled)))
        precondition(KapError.isCancellation(NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)))
        precondition(!KapError.isCancellation(URLError(.timedOut)))
        precondition(!KapError.isCancellation(KapError.notConnected))

        let mediaSource = AttachmentSource(.object(["kind": .string("session_media"), "fileId": .string("f_photo")]))
        precondition(mediaSource == .sessionMedia("f_photo"))
        let inline = try await realClient.attachmentData(.url(URL(string: "data:image/png;base64,AQID")!), sessionID: "test")
        precondition(inline == Data([1, 2, 3]))
        do {
            _ = try await realClient.attachmentData(.url(URL(string: "file:///tmp/not-an-image")!), sessionID: "test")
            preconditionFailure("Local file URL must not be loaded from a transcript")
        } catch {}
        // 2.11.0: server meta capabilities.prompt_submit_ack
        let meta211 = try JSONDecoder().decode(ServerMeta.self, from: Data("""
            {"product":"kimi-code","backend":"kap","kimi_agent_protocol_version":"2.11.0","server_version":"2.11.0",\
            "capabilities":{"websocket":true,"prompt_submit_ack":true}}
            """.utf8))
        precondition(meta211.usesConversationProtocol && meta211.capabilities?.promptSubmitAck == true)
        let metaLegacy = try JSONDecoder().decode(ServerMeta.self, from: Data("""
            {"product":"kimi-code","backend":"kap","server_version":"2.10.2","capabilities":{"websocket":true}}
            """.utf8))
        precondition(metaLegacy.usesConversationProtocol && metaLegacy.capabilities?.promptSubmitAck == false)

        // 2.11.0: immediate prompt admission ack & preparation-phase abort
        let ack = try await kap.sendPrompt(request, to: "ack")
        precondition(ack.submitted == true && ack.acceptedAs == "turn" && ack.turnID == nil && ack.status == nil)
        precondition(!ack.wasAborted && !ack.isQueued)
        let aborted = try await kap.sendPrompt(request, to: "aborted")
        precondition(aborted.submitted == false && aborted.aborted == true && aborted.wasAborted && !aborted.isQueued)

        let abortClient = AttachmentCheckClient()
        let abortSession = try await abortClient.createSession(in: workspace, agentConfig: config.patch)
        let abortChat = makeChat(abortClient, session: abortSession)
        defer { abortChat.stop() }
        await abortClient.respondNextPrompt(PromptAccepted(submitted: false, aborted: true, promptID: "aborted-1"))
        await abortChat.send("aborted during preparation")
        precondition(abortChat.optimisticPrompts.isEmpty && abortChat.queuedPrompts.isEmpty)
        precondition(!abortChat.isWorking && abortChat.errorMessage == nil)
        await abortChat.send("start busy")
        precondition(abortChat.isWorking)
        await abortClient.respondNextPrompt(PromptAccepted(submitted: false, aborted: true, promptID: "aborted-q1"))
        await abortChat.enqueue("queued then aborted")
        precondition(abortChat.queuedPrompts.isEmpty && abortChat.errorMessage == nil)

        // 2.11.0: itemless hook-blocked turn (end_reason = "blocked", turn-level prompt_ids)
        let blockedPage = try JSONDecoder().decode(ConversationPage.self, from: Data("""
            {"turns":[{"turn_id":"t_blocked_1","ordinal":1,"kind":"agent","status":"ended","outcome":"failed",\
            "end_reason":"blocked","prompt_ids":["blocked-e2e"],"started_at":"2026-12-23T10:00:00Z",\
            "ended_at":"2026-12-23T10:00:01Z","error":{"message":"Blocked by policy hook"},\
            "steps":[],"items":[]}],"has_more":false}
            """.utf8))
        let blockedTranscript = ConversationState(page: blockedPage).transcriptPage
        precondition(blockedTranscript.prompts.first?.promptId == "blocked-e2e")
        precondition(blockedTranscript.prompts.first?.status == "blocked")
        let blockedEvent = try JSONDecoder().decode(ConversationWireEvent.self, from: Data("""
            {"type":"turn.ended","turn":{"turn_id":"t_blocked_ws","ordinal":2,"kind":"agent","status":"ended","outcome":"failed",\
            "end_reason":"blocked","prompt_ids":["blocked-ws-1"],"started_at":"2026-12-23T10:01:00Z",\
            "error":{"message":"Blocked over WS"},"steps":[],"items":[]}}
            """.utf8))
        var blockedConvState = ConversationState()
        blockedConvState.apply(blockedEvent)
        let blockedWsPage = blockedConvState.transcriptPage
        precondition(blockedWsPage.prompts.first?.promptId == "blocked-ws-1")
        if case let .turn(blockedTurn)? = blockedWsPage.items.first {
            precondition(blockedTurn.triggerPromptId == "blocked-ws-1" && blockedTurn.endReason == "blocked")
        } else {
            preconditionFailure("Expected blocked turn item from WS event")
        }

        let blockedClient = AttachmentCheckClient()
        let blockedSession = try await blockedClient.createSession(in: workspace, agentConfig: config.patch)
        let blockedChat = makeChat(blockedClient, session: blockedSession)
        defer { blockedChat.stop() }
        await blockedClient.respondNextPrompt(
            PromptAccepted(acceptedAs: "turn", submitted: true, promptID: "blocked-e2e")
        )
        await blockedChat.send("blocked message")
        precondition(blockedChat.optimisticPrompts.count == 1)
        precondition(blockedChat.optimisticPrompts[0].promptID == "blocked-e2e")
        precondition(blockedChat.isWorking)
        await blockedClient.respondNextTranscript(blockedTranscript)
        await blockedChat.reload()
        precondition(blockedChat.optimisticPrompts.isEmpty, "Turn-level prompt_ids must reconcile blocked optimistic bubble")
        precondition(!blockedChat.isWorking, "Itemless blocked turn must clear awaitingTurn")
        precondition(blockedChat.entries.isEmpty)
        precondition(blockedChat.lastTurnEnd == .blocked(message: "Blocked by policy hook"))

        // 2.11.0: skill activation prompt_id & held admission receipts
        let skillBodyJSON = try JSONDecoder().decode(
            JSONValue.self,
            from: try JSONEncoder().encode(SkillActivationBody(args: "all", promptID: "client-skill-1", attachments: nil))
        )
        precondition(skillBodyJSON["prompt_id"]?.stringValue == "client-skill-1")
        let activatedSkill = try await kap.activateSkill(
            "summarize", in: "s1", args: "all", attachments: [], promptID: "client-skill-1"
        )
        precondition(activatedSkill.promptAccepted?.promptID == "skill-p1")
        precondition(activatedSkill.promptAccepted?.isQueued == false && activatedSkill.promptAccepted?.wasAborted == false)
        let heldSkill = try await kap.activateSkill(
            "held-skill", in: "s1", args: nil, attachments: [], promptID: "client-skill-2"
        )
        precondition(heldSkill.held == true && heldSkill.promptAccepted?.isQueued == true)
        precondition(heldSkill.promptAccepted?.promptID == "skill-held")
        let legacySkill = try await kap.activateSkill(
            "legacy-skill", in: "s1", args: nil, attachments: [], promptID: "client-skill-3"
        )
        precondition(legacySkill.promptAccepted == nil)

        let skillInfo = try JSONDecoder().decode(SkillInfo.self, from: Data("""
            {"name":"summarize","description":"Summarize","path":"/skills/summarize","source":"project"}
            """.utf8))
        let skillClient = AttachmentCheckClient()
        let skillSession = try await skillClient.createSession(in: workspace, agentConfig: config.patch)
        let skillChat = makeChat(skillClient, session: skillSession)
        defer { skillChat.stop() }
        await skillClient.respondNextSkillActivation(
            SkillActivationResponse(activated: true, skillName: "summarize", promptID: "srv-skill-1", held: nil)
        )
        skillChat.selectedSkill = skillInfo
        await skillChat.send("notes")
        let sentSkillPromptID = await skillClient.lastActivatedSkillPromptID
        precondition(sentSkillPromptID != nil && !sentSkillPromptID!.isEmpty)
        precondition(skillChat.optimisticPrompts.count == 1)
        precondition(skillChat.optimisticPrompts[0].promptID == "srv-skill-1")
        precondition(!skillChat.optimisticPrompts[0].submittedWithoutReceipt)

        let heldClient = AttachmentCheckClient()
        let heldSession = try await heldClient.createSession(in: workspace, agentConfig: config.patch)
        let heldChat = makeChat(heldClient, session: heldSession)
        defer { heldChat.stop() }
        await heldClient.respondNextSkillActivation(
            SkillActivationResponse(activated: true, skillName: "summarize", promptID: "srv-held-1", held: true)
        )
        heldChat.selectedSkill = skillInfo
        await heldChat.send("wait for worktree")
        precondition(heldChat.optimisticPrompts.isEmpty && !heldChat.isWorking)

        // 2.11.0: registry-managed providers, off_effort & max_output_size
        let registryProvider = try JSONDecoder().decode(ProviderItem.self, from: Data("""
            {"id":"corp-openai","type":"openai","base_url":"https://corp.example/v1","has_api_key":true,\
            "status":"connected","models":["gpt-5"],"registry":{"id":"corp-reg","url":"https://corp.example/api.json","excluded":["legacy"]}}
            """.utf8))
        precondition(registryProvider.isRegistryManaged)
        precondition(registryProvider.registry?.id == "corp-reg")
        precondition(registryProvider.registry?.url == "https://corp.example/api.json")
        precondition(registryProvider.registry?.excluded == ["legacy"])
        let normalProvider = try JSONDecoder().decode(ProviderItem.self, from: Data("""
            {"id":"custom","type":"openai","has_api_key":false,"status":"unconfigured","models":["m1"]}
            """.utf8))
        precondition(!normalProvider.isRegistryManaged && normalProvider.registry == nil)
        let cfgModels = try JSONDecoder().decode(ServerConfigModels.self, from: Data("""
            {"models":{"corp-openai/gpt-5":{"provider":"corp-openai","model":"gpt-5","maxContextSize":256000,\
            "maxOutputSize":16384,"offEffort":"none","supportEfforts":["none","low","high"]}}}
            """.utf8))
        precondition(cfgModels.items.count == 1)
        precondition(cfgModels.items[0].maxOutputSize == 16384 && cfgModels.items[0].offEffort == "none")
        let encodedModelInput = try JSONDecoder().decode(
            JSONValue.self,
            from: try JSONEncoder().encode(
                ProviderModelInput(
                    model: "gpt-5",
                    maxContextSize: 256000,
                    maxOutputSize: 16384,
                    displayName: "GPT-5",
                    capabilities: nil,
                    supportEfforts: ["none", "low", "high"],
                    offEffort: "none",
                    adaptiveThinking: nil
                )
            )
        )
        precondition(encodedModelInput["max_output_size"]?.intValue == 16384)
        precondition(encodedModelInput["off_effort"]?.stringValue == "none")

        print("PASS: PUT receipts, fallback, queue snapshots, cancellation, retries, 8 MiB and 41307")
        print("PASS: image uploads, bounded JSON, retry preservation, image-only receipt reconciliation, repeated text, echo-before-response, preview sources, unique attachment identities, upstream file mentions and Markdown file links")
        print("PASS: Kimi Code 2.11.0 prompt ack/abort, itemless hook-blocked turns, skill prompt_id/held receipts, registry providers and model pass-through")
    }
}
