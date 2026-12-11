import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// 底部输入卡片：（+）（权限图标）K3·Low（↑）。上下文占用在会话右上角 ⋯ 里看。
///
///   - ＋        菜单：图片（当前模型不收图时禁用）/ 文件
///   - 权限图标  与网页端同三档：始终询问 / 必要时询问 / 完全自动，文字只在菜单里出现
///   - K3 Low    模型与思考强度
///   - ↑ / ■     发送；忙时非 Pro 仅停止，Pro 有输入内容时切换为发送（排队 / 插话）
struct ComposerView: View {
    let chat: ChatModel
    @Binding var draft: String
    let voice: VoiceInputController

    @Environment(AppModel.self) private var app
    @FocusState private var isFocused: Bool
    @State private var inputCardHeight: CGFloat = 96
    @State private var modelPanelHeight: CGFloat = 440
    @State private var modelPanelPreviousHeight: CGFloat?
    @State private var modelPanelDetent: PresentationDetent = .height(440)
    @State private var modelPanelHeightTask: Task<Void, Never>?
    @State private var isModelPanelExpanded = false
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var isPickingPhotos = false
    @State private var isPickingFiles = false
    @State private var isPickingSkills = false
    @State private var attachmentError: String?
    @State private var activePanel: ComposerPanel?
    @State private var pendingAttachment: AttachmentSource?

    private enum ComposerPanel: String, Identifiable {
        case model, attachment
        var id: String { rawValue }
    }
    private enum AttachmentSource { case photo, file, skills }

    private var currentModel: ModelInfo? { app.model(withID: chat.config.modelID) }

    /// 输入框中是否存在可发送内容（文字、附件或已选技能）。
    private var hasComposerContent: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !chat.attachments.isEmpty
            || chat.selectedSkill != nil
    }

    /// Agent 运行中：非 Pro 始终显示停止；Pro 仅在输入区为空时显示停止，有内容时切换为发送。
    private var showsStopButton: Bool {
        chat.isBusy && !(app.pro.isPro && hasComposerContent)
    }

    private var canSend: Bool {
        !voice.isActive && hasComposerContent && (!chat.isBusy || app.pro.isPro)
    }

    private var allowsVoiceHold: Bool {
        !isFocused && (!chat.isBusy || app.pro.isPro)
    }

    /// 斜杠技能候选浮层展示时收起上方透明下滑区，避免与浮层之间多出空隙。
    private var isShowingSlashSuggestions: Bool {
        (!chat.isBusy || app.pro.isPro) && chat.selectedSkill == nil && !voice.isCapturing
            && draft.hasPrefix("/") && !draft.contains("\n") && !draft.contains(" ")
    }

    var body: some View {
        VStack(spacing: 0) {
            if isFocused && !isShowingSlashSuggestions {
                Color.clear
                    .frame(height: inputCardHeight / 5)
                    .contentShape(.rect)
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .onEnded { value in
                                guard value.translation.height > 12,
                                      value.translation.height > abs(value.translation.width) * 1.5 else { return }
                                isFocused = false
                            }
                    )
                    .accessibilityHidden(true)
            }

            inputCard
        }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let skill = chat.selectedSkill {
                selectedSkillChip(skill)
            }

            if !chat.attachments.isEmpty {
                AttachmentStrip(chat: chat)
            }

            inputArea

            HStack(spacing: 6) {
                attachButton
                permissionMenu
                Spacer(minLength: 0)
                modelMenu
                    .padding(.trailing, 12)
                sendButton
            }
        }
        .padding(12)
        .background {
            if allowsVoiceHold {
                composerTouchSurface
            } else {
                Color.clear
                    .contentShape(.rect(cornerRadius: 26))
                    .onTapGesture { isFocused = true }
            }
        }
        .glassEffect(in: .rect(cornerRadius: 26))
        .opacity(voice.isCapturing ? 0.02 : 1)
        .animation(.easeInOut(duration: 0.18), value: voice.isCapturing)
        .accessibilityHidden(voice.isCapturing)
        .onGeometryChange(for: CGFloat.self) { geometry in
            geometry.size.height
        } action: { height in
            inputCardHeight = height
        }
        .sheet(item: $activePanel, onDismiss: {
            modelPanelHeightTask?.cancel()
            modelPanelHeightTask = nil
            modelPanelPreviousHeight = nil
            isModelPanelExpanded = false
            modelPanelDetent = .height(max(modelPanelHeight, 220))
            guard let source = pendingAttachment else { return }
            pendingAttachment = nil
            switch source {
            case .photo: isPickingPhotos = true
            case .file: isPickingFiles = true
            case .skills:
                if app.pro.requirePro(for: .skills) {
                    isPickingSkills = true
                }
            }
        }) { panel in
            switch panel {
            case .model:
                ModelPanel(
                    models: app.models,
                    config: chat.config,
                    client: app.client,
                    applyModel: { model, effort in Task { await chat.setModel(model, effort: effort) } },
                    applyEffort: { model, effort in Task { await chat.setModel(model, effort: effort) } },
                    onProvidersChanged: { await app.reloadModels() },
                    isExpanded: $isModelPanelExpanded,
                    onHeight: { height, animated in
                        updateModelPanelHeight(to: height, animated: animated)
                    }
                )
                .presentationDetents(modelPanelDetents, selection: $modelPanelDetent)
                .onChange(of: isModelPanelExpanded) { _, expanded in
                    if expanded {
                        modelPanelHeightTask?.cancel()
                        modelPanelPreviousHeight = nil
                        modelPanelDetent = .large
                    } else if modelPanelDetent == .large {
                        modelPanelDetent = .height(max(modelPanelHeight, 220))
                    }
                }
                .onChange(of: modelPanelDetent) { _, detent in
                    let expanded = (detent == .large)
                    if isModelPanelExpanded != expanded {
                        isModelPanelExpanded = expanded
                    }
                }
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
                .presentationBackground(Color(.systemGroupedBackground))
            case .attachment:
                attachmentPanel
                    .presentationDetents([.height(230)])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(32)
                    .presentationBackground(Color(.systemGroupedBackground))
            }
        }
        .photosPicker(
            isPresented: $isPickingPhotos,
            selection: $pickedPhotos,
            maxSelectionCount: 4,
            matching: .images
        )
        .fileImporter(
            isPresented: $isPickingFiles,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            if case let .success(urls) = result { loadFiles(urls) }
        }
        .sheet(isPresented: $isPickingSkills) {
            SkillsPickerSheet(
                skills: chat.skills,
                isLoading: chat.isLoadingSkills,
                errorMessage: chat.skillsError,
                onRefresh: { await chat.loadSkills(force: true) },
                onSelect: { skill in
                    chat.selectedSkill = skill
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .onChange(of: pickedPhotos) { _, items in
            guard !items.isEmpty else { return }
            pickedPhotos = []
            Task { await load(items) }
        }
        .alert(
            "无法添加",
            isPresented: .init(get: { attachmentError != nil }, set: { if !$0 { attachmentError = nil } })
        ) {
            Button("好") { attachmentError = nil }
        } message: {
            Text(attachmentError ?? "")
        }
    }

    // MARK: 按钮们

    private var attachButton: some View {
        Button {
            isFocused = false
            activePanel = .attachment
        } label: {
            MoonIcon("mc-plus", size: 18)
                .foregroundStyle(.primary)
                .frame(width: 30, height: 30)
                .padding(4)
                .glassEffect(in: .circle)
        }
        .tint(.primary)
        .accessibilityLabel("添加附件")
    }

    private var permissionMenu: some View {
        Menu {
            Picker(
                "权限",
                selection: Binding(
                    get: { chat.config.permission },
                    set: { mode in Task { await chat.setPermission(mode) } }
                )
            ) {
                ForEach(PermissionMode.allCases) { mode in
                    Label {
                        Text(mode.title)
                        Text(mode.subtitle)
                    } icon: {
                        Image(mode.symbolName)
                    }
                    .tag(mode)
                }
            }
            .pickerStyle(.inline)
        } label: {
            MoonIcon(chat.config.permission.symbolName, size: 18)
                .foregroundStyle(.primary)
                .frame(width: 30, height: 30)
                .padding(4)
                .glassEffect(in: .circle)
        }
        .tint(.primary)
        .accessibilityLabel("权限：\(chat.config.permission.title)")
    }

    /// 「模型名 High」一个按钮：点开三排横向选择滑动圈面板（模型 / 思考强度 / 供应商）。
    private var modelMenu: some View {
        Button {
            isFocused = false
            modelPanelPreviousHeight = nil
            modelPanelDetent = .height(max(modelPanelHeight, 220))
            activePanel = .model
        } label: {
            // 强度保留完整宽度，空间不足时只截断模型名；沿用原来的字号、颜色和间隔。
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(modelName)
                    .foregroundStyle(.primary)
                    .truncationMode(.tail)
                if !effortLabel.isEmpty {
                    Text(" \(effortLabel)")
                        .foregroundStyle(Color(.secondaryLabel))
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                }
            }
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .frame(height: 34)
        }
        .tint(.primary)
    }

    private var modelPanelDetents: Set<PresentationDetent> {
        var set: Set<PresentationDetent> = [.height(max(modelPanelHeight, 220)), .large]
        if let previous = modelPanelPreviousHeight {
            set.insert(.height(max(previous, 220)))
        }
        return set
    }

    /// 让 `UISheetPresentationController` 走原生高低弹簧动画：
    /// 先把旧高度与新高度同时放进 detents 集合，下一帧再切 selection 到新高度，动画结束后清理旧高度。
    private func updateModelPanelHeight(to rawHeight: CGFloat, animated: Bool) {
        let target = max(rawHeight.rounded(), 220)
        guard abs(modelPanelHeight - target) > 1 else { return }
        modelPanelHeightTask?.cancel()
        if !animated || isModelPanelExpanded {
            modelPanelPreviousHeight = nil
            modelPanelHeight = target
            if !isModelPanelExpanded {
                modelPanelDetent = .height(target)
            }
            return
        }
        let previous = modelPanelHeight
        modelPanelPreviousHeight = previous
        modelPanelHeight = target
        modelPanelDetent = .height(previous)
        modelPanelHeightTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(30))
            guard !Task.isCancelled, !isModelPanelExpanded else { return }
            modelPanelDetent = .height(target)
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            modelPanelPreviousHeight = nil
        }
    }

    private var attachmentPanel: some View {
        VStack(spacing: 20) {
            Text("添加")
                .font(.headline)
            HStack(spacing: 12) {
                attachmentCard("图片", symbol: "mc-photo", source: .photo)
                    .disabled(currentModel.map { !$0.acceptsImages } ?? false)
                attachmentCard("文件", symbol: "mc-file-preview", source: .file)
                attachmentCard("技能", symbol: "mc-skill-bolt", source: .skills, showsProBadge: !app.pro.isPro)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 12)
        .background(Color(.systemGroupedBackground))
    }

    private func attachmentCard(
        _ title: String,
        symbol: String,
        source: AttachmentSource,
        showsProBadge: Bool = false
    ) -> some View {
        Button {
            pendingAttachment = source
            activePanel = nil
        } label: {
            VStack(spacing: 12) {
                MoonIcon(symbol, size: 28)
                Text(title)
                    .font(.subheadline.weight(.medium))
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 112)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
            .overlay(alignment: .topTrailing) {
                if showsProBadge {
                    ProBadge()
                        .padding(10)
                }
            }
            .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
    }

    // MARK: 输入区（长按输入框直接进入语音识别）

    private var inputArea: some View {
        let placeholder = "发消息或按住说话"
        return TextField(
            placeholder,
            text: $draft,
            prompt: Text(placeholder).foregroundStyle(Color(.secondaryLabel)),
            axis: .vertical
        )
        .lineLimit(1 ... 6)
        .focused($isFocused)
        .padding(.horizontal, 4)
        .padding(.top, 8)
        .overlay {
            if allowsVoiceHold {
                composerTouchSurface
            }
        }
    }

    private var composerTouchSurface: some View {
        Color.clear
            .contentShape(.rect(cornerRadius: 24))
            .onTapGesture {
                if !voice.isCapturing {
                    isFocused = true
                }
            }
            .gesture(
                VoiceHoldGesture(
                    onStart: startVoiceCapture,
                    onMove: { location, initial, windowSize in
                        voice.updateHold(location: location, initialLocation: initial, windowSize: windowSize)
                    },
                    onRelease: { voice.releaseHold() },
                    onCancel: { if voice.isCapturing { voice.cancel() } }
                )
            )
            .accessibilityHidden(true)
    }

    private func selectedSkillChip(_ skill: SkillInfo) -> some View {
        HStack(spacing: 6) {
            MoonIcon("mc-skill-bolt", size: 13)
                .foregroundStyle(Palette.kimi)
            Text("/\(skill.name)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Palette.kimi)
                .lineLimit(1)
            Button {
                chat.selectedSkill = nil
            } label: {
                MoonIcon("mc-close", size: 10)
                    .foregroundStyle(Palette.kimi.opacity(0.8))
                    .frame(width: 18, height: 18)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("移除技能 \(skill.name)")
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .background(Palette.kimi.opacity(0.12), in: .capsule)
    }

    private func startVoiceCapture() {
        guard allowsVoiceHold, !voice.isActive else { return }
        guard app.pro.requirePro(for: .voiceInput) else { return }
        isFocused = false
        voice.start { recognized, action in
            let existing = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            let combined = existing.isEmpty ? recognized : "\(existing) \(recognized)"
            switch action {
            case .send:
                if chat.isBusy {
                    if app.pro.isPro {
                        let behavior = app.pro.runningSendBehavior
                        draft = ""
                        Task { await chat.send(combined, runningBehavior: behavior) }
                    } else {
                        draft = combined
                        voice.showNotice("当前任务运行中，语音已填入输入框")
                    }
                } else {
                    draft = ""
                    Task { await chat.send(combined) }
                }
            case .edit:
                draft = combined
                isFocused = true
            case .cancel:
                break
            }
        }
    }

    private var modelName: String {
        currentModel?.name
            ?? chat.config.modelID.map { ($0 as NSString).lastPathComponent }
            ?? "模型"
    }

    /// 「Max」/「Off」：只有能选的模型才显示；开着思考但没强度可选（`on`）时为空。
    private var effortLabel: String {
        guard let effort = chat.config.effort, effort != "on",
              let model = currentModel, model.thinkingOptions.count > 1 else { return "" }
        return effort.effortLabel
    }

    private var sendAccessibilityLabel: String {
        if showsStopButton { return "停止" }
        if chat.isBusy && app.pro.isPro {
            return app.pro.runningSendBehavior == .queue ? "加入排队" : "插话发送"
        }
        return "发送"
    }

    private var sendButton: some View {
        Button {
            if showsStopButton {
                Task { await chat.abort() }
            } else {
                let text = draft
                let behavior: RunningSendBehavior? = app.pro.isPro ? app.pro.runningSendBehavior : nil
                draft = ""
                Task { await chat.send(text, runningBehavior: behavior) }
            }
        } label: {
            ZStack {
                if showsStopButton {
                    MoonIcon("mc-stop", size: 16)
                        .transition(.scale(scale: 0.65).combined(with: .opacity))
                } else {
                    MoonIcon("mc-arrow-up", size: 18)
                        .transition(.scale(scale: 0.65).combined(with: .opacity))
                }
            }
            .frame(width: 30, height: 30)
            .padding(4)
            .foregroundStyle(.white)
            .contentShape(.circle)
            .animation(.snappy(duration: 0.2), value: showsStopButton)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(Palette.kimi), in: .circle)
        .disabled(!showsStopButton && !canSend)
        .accessibilityLabel(sendAccessibilityLabel)
    }

    // MARK: 图片

    /// 缩到长边 1600px 的 JPEG；发送时单独上传，不放进 prompt JSON。
    private func load(_ items: [PhotosPickerItem]) async {
        for item in items {
            guard
                let data = try? await item.loadTransferable(type: Data.self),
                let image = UIImage(data: data),
                let jpeg = image.resized(maxSide: 1600).jpegData(compressionQuality: 0.8),
                let thumbnail = image.resized(maxSide: 160).jpegData(compressionQuality: 0.7)
            else { continue }
            chat.attachments.append(.image(jpeg: jpeg, thumbnail: thumbnail))
        }
    }

    /// 文件在选中时就读进内存（安全作用域 URL 离开这个回调就可能失效），发送时再上传。
    private func loadFiles(_ urls: [URL]) {
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                attachmentError = "读不了「\(url.lastPathComponent)」。"
                continue
            }
            guard data.count <= Attachment.maxUploadBytes else {
                attachmentError = "「\(url.lastPathComponent)」超过 9 MB，远程控制传不了这么大的文件。"
                continue
            }
            let mediaType = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType
                ?? "application/octet-stream"
            chat.attachments.append(.file(name: url.lastPathComponent, mediaType: mediaType, data: data))
        }
    }
}

// MARK: - 待发送的图片

private struct AttachmentStrip: View {
    let chat: ChatModel

    @Environment(\.openFilePreview) private var openFilePreview

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chat.attachments) { attachment in
                    tile(for: attachment)
                        .overlay(alignment: .topTrailing) {
                            Button {
                                chat.attachments.removeAll { $0.id == attachment.id }
                            } label: {
                                MoonIcon("mc-close", size: 10)
                                    .foregroundStyle(.white)
                                    .frame(width: 18, height: 18)
                                    .background(.black.opacity(0.65), in: .circle)
                            }
                            .offset(x: 6, y: -6)
                            .accessibilityLabel("移除附件")
                        }
                }
            }
            .padding(.top, 6)
            .padding(.trailing, 6)
        }
    }

    @ViewBuilder
    private func tile(for attachment: Attachment) -> some View {
        switch attachment {
        case let .image(_, _, thumbnail):
            if let image = UIImage(data: thumbnail) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 56, height: 56)
                    .clipShape(.rect(cornerRadius: 12))
            }
        case let .file(_, name, _, data):
            HStack(spacing: 8) {
                MoonIcon("mc-file-preview", size: 18)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(Int64(data.count), format: .byteCount(style: .file))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .frame(width: 150, height: 56, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
        case let .mention(_, entry):
            HStack(spacing: 8) {
                MoonIcon(entry.symbolName, size: 18)
                    .foregroundStyle(.secondary)
                Text(entry.name)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 10)
            .frame(width: 150, height: 56, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
            .contentShape(.rect(cornerRadius: 12))
            .onTapGesture { openFilePreview?(entry) }
        }
    }
}

extension UIImage {
    func resized(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return self }
        let scale = maxSide / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
