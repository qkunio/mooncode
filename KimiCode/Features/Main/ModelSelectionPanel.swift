import SwiftUI

/// 点 composer 上的「模型名 High」弹出的模型选择面板，默认三排横向选择滑动圈；
/// 当可用模型数 ≥ 10 时，底部提供灰色按钮在「滚轮」与「列表」两种形式间切换：
/// - 滚轮模式：自上而下「模型」「思考强度」「供应商」三排横向选择滑动圈，底部提供「切换到列表形式」；
/// - 列表模式：首页三行（模型 / 思考强度 / 供应商），每行点入二级列表单选生效并返回，底部提供「切换到滚轮形式」。
/// 右上角 ⚙︎ 管理模型供应商；面板高度随模式与当前页自适应。
struct ModelPanel: View {
    let models: [ModelInfo]
    let config: ComposerConfig
    let client: (any KapServicing)?
    let applyModel: (ModelInfo, String?) -> Void
    let applyEffort: (ModelInfo, String) -> Void
    var onProvidersChanged: () async -> Void = {}
    @Binding var isExpanded: Bool
    /// 第二参数表示本次高度变化是否需要动画（首次开页为 false，后续切模式/切子页为 true）。
    var onHeight: ((CGFloat, Bool) -> Void)?

    private enum PickerStyle: String {
        case wheel
        case list
    }

    private enum Page: Equatable {
        case home
        case models
        case thinking
        case providers
    }

    @Environment(\.dismiss) private var dismiss
    @AppStorage("kimi.modelPickerStyle") private var styleRawValue = PickerStyle.wheel.rawValue
    @State private var page = Page.home
    /// 往里推还是往回退，决定二级页从哪边滑进来。
    @State private var goingBack = false
    /// 刚滑动/点选、会话配置尚未回写时先用本地值，避免滑动圈或勾选闪回。
    @State private var pendingModelID: String?
    @State private var pendingEffort: String?
    /// 记住每个供应商最近一次选中的模型，切供应商再切回时无缝恢复。
    @State private var lastModelByProvider: [String: String] = [:]
    @State private var showsSettings = false
    @State private var hasReportedInitialHeight = false
    @State private var modelSearchText = ""
    @FocusState private var isModelSearchFocused: Bool
    @State private var modelsListHeight: CGFloat = 0
    @State private var providersListHeight: CGFloat = 0

    private static let maxSubpageListHeight: CGFloat = 360
    private static let listModeThreshold = 10

    private var allowsListStyle: Bool {
        models.count >= Self.listModeThreshold
    }

    private var style: PickerStyle {
        guard allowsListStyle else { return .wheel }
        return PickerStyle(rawValue: styleRawValue) ?? .wheel
    }

    private var groups: [ModelCatalog.ProviderGroup] {
        ModelCatalog.groups(from: models)
    }

    private var selectedModelID: String? {
        pendingModelID ?? config.modelID ?? models.first?.model
    }

    private var selectedModel: ModelInfo? {
        models.first { $0.model == selectedModelID } ?? models.first
    }

    private var activeProvider: ModelCatalog.ProviderGroup? {
        ModelCatalog.activeGroup(in: groups, selectedModelID: selectedModel?.model)
    }

    /// 「关闭」永远在最左 / 最前（只有开 / 关的模型服务端给的是 on、off）。
    private var thinkingOptions: [String] {
        guard let selectedModel else { return [] }
        return selectedModel.thinkingOptions.filter { $0 == "off" }
            + selectedModel.thinkingOptions.filter { $0 != "off" }
    }

    private var activeEffort: String? {
        guard let selectedModel else { return nil }
        return pendingEffort ?? selectedModel.normalizedThinking(config.effort)
    }

    private var thinkingTitle: String {
        guard let selectedModel else { return "思考强度" }
        return selectedModel.efforts.isEmpty ? "思考" : "思考强度"
    }

    private var thinkingReadOnlyLabel: String? {
        guard let selectedModel, thinkingOptions.count <= 1 else { return nil }
        switch selectedModel.thinkingKind {
        case .alwaysOn:
            if let only = selectedModel.efforts.first {
                return only.thinkingOptionLabel
            }
            return "始终开启"
        case .unsupported:
            return "不支持"
        case .toggle:
            return nil
        }
    }

    private var thinkingRowValue: String {
        if let thinkingReadOnlyLabel { return thinkingReadOnlyLabel }
        return activeEffort?.thinkingOptionLabel ?? "未设置"
    }

    private var trimmedModelSearch: String {
        modelSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSearchingModels: Bool {
        !trimmedModelSearch.isEmpty
    }

    private var matchedModelGroups: [ModelCatalog.ProviderGroup] {
        ModelCatalog.search(
            query: trimmedModelSearch,
            in: groups,
            prioritizingProviderID: activeProvider?.id
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            switch page {
            case .home:
                homePage
                    .background(Color(.systemGroupedBackground))
                    .reportHeight(when: page == .home, to: reportPanelHeight)
                    .transition(.push(from: goingBack ? .leading : .trailing))
            case .models:
                modelsListPage
                    .background(Color(.systemGroupedBackground))
                    .reportHeight(when: page == .models && !isExpanded, to: reportPanelHeight)
                    .transition(.push(from: goingBack ? .leading : .trailing))
            case .thinking:
                thinkingListPage
                    .background(Color(.systemGroupedBackground))
                    .reportHeight(when: page == .thinking, to: reportPanelHeight)
                    .transition(.push(from: goingBack ? .leading : .trailing))
            case .providers:
                providersListPage
                    .background(Color(.systemGroupedBackground))
                    .reportHeight(when: page == .providers, to: reportPanelHeight)
                    .transition(.push(from: goingBack ? .leading : .trailing))
            }
        }
        .clipped()
        .frame(maxWidth: .infinity, maxHeight: isExpanded && page == .models ? .infinity : nil, alignment: .top)
        .background(Color(.systemGroupedBackground))
        .onAppear {
            if let current = selectedModel {
                lastModelByProvider[current.provider] = current.model
            }
        }
        .onChange(of: config.modelID) {
            pendingModelID = nil
            pendingEffort = nil
        }
        .onChange(of: config.effort) {
            pendingEffort = nil
        }
        .onChange(of: allowsListStyle) { _, allowed in
            if !allowed, page != .home {
                isModelSearchFocused = false
                modelSearchText = ""
                isExpanded = false
                page = .home
            }
        }
        .onChange(of: isModelSearchFocused) { _, focused in
            guard page == .models else { return }
            if focused {
                withAnimation(.snappy(duration: 0.26)) {
                    isExpanded = true
                }
            } else if trimmedModelSearch.isEmpty {
                withAnimation(.snappy(duration: 0.26)) {
                    isExpanded = false
                }
            }
        }
        .onChange(of: isExpanded) { _, expanded in
            if !expanded {
                isModelSearchFocused = false
            }
        }
        .sheet(isPresented: $showsSettings) {
            if let client {
                ProviderSettingsSheet(client: client, onChange: onProvidersChanged)
                    .presentationDetents([.large])
            }
        }
    }

    /// 先定方向、下一帧再切页：离开的那页要先拿到新的滑出方向（前进往左推，返回往右退）。
    private func go(_ next: Page) {
        if next != .models {
            isModelSearchFocused = false
            modelSearchText = ""
            if isExpanded {
                isExpanded = false
            }
        }
        goingBack = next == .home
        DispatchQueue.main.async {
            withAnimation(.spring(duration: 0.36, bounce: 0.05)) { page = next }
        }
    }

    private func reportPanelHeight(_ height: CGFloat) {
        let shouldAnimate = hasReportedInitialHeight
        hasReportedInitialHeight = true
        onHeight?(height, shouldAnimate)
    }

    private func togglePickerStyle() {
        let next: PickerStyle = style == .wheel ? .list : .wheel
        // 禁用内容自身的交叉淡化，避免旧文字/卡片虚影；高度变化交由外层弹窗原生高低过渡完成。
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            styleRawValue = next.rawValue
        }
    }

    // MARK: 首页（滚轮模式 / 列表模式）

    private var homePage: some View {
        VStack(alignment: .leading, spacing: 18) {
            header(title: "模型", back: false, showsSettings: true)

            if models.isEmpty {
                Text("暂无可用模型")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
                    .padding(.horizontal, 20)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Group {
                        switch style {
                        case .wheel:
                            wheelHomeContent
                        case .list:
                            listHomeContent
                        }
                    }

                    if allowsListStyle {
                        modeToggleButton
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.bottom, allowsListStyle ? 10 : 24)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var wheelHomeContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            dialSection(title: "模型") {
                let providerModels = activeProvider?.models ?? []
                HorizontalDial(
                    label: "模型",
                    options: providerModels.map { .init(id: $0.model, title: $0.name) },
                    selection: selectedModel?.model,
                    onCommit: selectModel(id:)
                )
                .id((activeProvider?.id ?? "empty-models") + ":" + providerModels.map(\.model).joined(separator: ","))
                .transition(.opacity)
            }

            dialSection(title: thinkingTitle) {
                HorizontalDial(
                    label: thinkingTitle,
                    options: thinkingOptions.map { .init(id: $0, title: $0.thinkingOptionLabel) },
                    selection: activeEffort,
                    emptyLabel: thinkingReadOnlyLabel,
                    onCommit: selectEffort(_:)
                )
                .id(thinkingOptions.joined(separator: ",") + (thinkingReadOnlyLabel ?? ""))
                .transition(.opacity)
            }

            dialSection(title: "供应商") {
                HorizontalDial(
                    label: "供应商",
                    options: groups.map { .init(id: $0.id, title: $0.label) },
                    selection: activeProvider?.id,
                    onCommit: selectProvider(id:)
                )
                .id(groups.map(\.id).joined(separator: ","))
            }
        }
        .animation(.snappy(duration: 0.24), value: activeProvider?.id)
    }

    private var listHomeContent: some View {
        let canPickThinking = thinkingOptions.count > 1
        return VStack(spacing: 0) {
            listEntryRow(
                title: "模型",
                value: selectedModel?.name ?? "未设置",
                enabled: !(activeProvider?.models.isEmpty ?? true)
            ) {
                go(.models)
            }

            Divider().padding(.horizontal, 20)

            listEntryRow(
                title: thinkingTitle,
                value: thinkingRowValue,
                enabled: canPickThinking
            ) {
                go(.thinking)
            }

            Divider().padding(.horizontal, 20)

            listEntryRow(
                title: "供应商",
                value: activeProvider?.label ?? "未设置",
                enabled: !groups.isEmpty
            ) {
                go(.providers)
            }
        }
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
    }

    private func listEntryRow(
        title: String,
        value: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .fixedSize()
                Spacer(minLength: 12)
                HStack(spacing: 6) {
                    Text(value)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if enabled {
                        MoonIcon("mc-chevron-right", size: 13)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private var modeToggleButton: some View {
        Button(action: togglePickerStyle) {
            Text(style == .wheel ? "切换到列表形式" : "切换到滚轮形式")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .contentTransition(.identity)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: 二级列表：模型 / 思考强度 / 供应商

    private var modelsListPage: some View {
        let providerModels = activeProvider?.models ?? []
        let fallbackHeight = min(CGFloat(max(providerModels.count, 1)) * 53 + 28, Self.maxSubpageListHeight)
        let resolvedHeight = modelsListHeight > 0 ? min(modelsListHeight, Self.maxSubpageListHeight) : fallbackHeight

        return VStack(spacing: 14) {
            header(title: "模型", back: true, showsSettings: true)

            modelSearchBar
                .padding(.horizontal, 20)

            if isExpanded {
                ScrollViewReader { proxy in
                    ScrollView {
                        modelsListContent
                            .padding(.horizontal, 20)
                            .padding(.bottom, 20)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .frame(maxHeight: .infinity)
                    .onAppear { scrollToSelectedModel(with: proxy) }
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        modelsListContent
                            .padding(.horizontal, 20)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { modelsListHeight = $0 }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: resolvedHeight)
                    .onAppear { scrollToSelectedModel(with: proxy) }
                }
            }
        }
        .padding(.bottom, isExpanded ? 0 : 28)
        .frame(maxHeight: isExpanded ? .infinity : nil, alignment: .top)
        .fixedSize(horizontal: false, vertical: !isExpanded)
    }

    private func scrollToSelectedModel(with proxy: ScrollViewProxy) {
        guard !isSearchingModels, let currentID = selectedModel?.model else { return }
        proxy.scrollTo(currentID, anchor: .center)
    }

    @ViewBuilder
    private var modelsListContent: some View {
        if isSearchingModels {
            if matchedModelGroups.isEmpty {
                Text("未找到匹配的模型")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(matchedModelGroups) { group in
                        modelGroupCard(group)
                    }
                }
            }
        } else if let group = activeProvider {
            modelGroupCard(group)
        }
    }

    private func modelGroupCard(_ group: ModelCatalog.ProviderGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(group.label)
            VStack(spacing: 0) {
                ForEach(group.models) { model in
                    if model.id != group.models.first?.id {
                        Divider().padding(.horizontal, 20)
                    }
                    choiceRow(
                        title: model.name,
                        selected: selectedModel?.model == model.model
                    ) {
                        selectModel(id: model.model)
                        go(.home)
                    }
                    .id(model.model)
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
        }
    }

    private var modelSearchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                MoonIcon("mc-search", size: 16)
                    .foregroundStyle(.secondary)
                TextField("搜索模型", text: $modelSearchText)
                    .font(.body)
                    .focused($isModelSearchFocused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                if !modelSearchText.isEmpty {
                    Button {
                        modelSearchText = ""
                    } label: {
                        MoonIcon("mc-close-circle", size: 16)
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清除搜索")
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 42)
            .background(Color(.secondarySystemGroupedBackground), in: .capsule)

            if isModelSearchFocused || isSearchingModels {
                Button("取消") {
                    modelSearchText = ""
                    isModelSearchFocused = false
                    withAnimation(.snappy(duration: 0.26)) {
                        isExpanded = false
                    }
                }
                .font(.body)
                .foregroundStyle(Palette.kimi)
                .buttonStyle(.plain)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.2), value: isModelSearchFocused || isSearchingModels)
    }

    private var thinkingListPage: some View {
        VStack(spacing: 16) {
            header(title: thinkingTitle, back: true, showsSettings: false)

            VStack(spacing: 0) {
                ForEach(thinkingOptions, id: \.self) { option in
                    if option != thinkingOptions.first {
                        Divider().padding(.horizontal, 20)
                    }
                    choiceRow(
                        title: option.thinkingOptionLabel,
                        selected: activeEffort == option
                    ) {
                        selectEffort(option)
                        go(.home)
                    }
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 28)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var providersListPage: some View {
        let fallbackHeight = min(CGFloat(max(groups.count, 1)) * 53, Self.maxSubpageListHeight)
        let resolvedHeight = providersListHeight > 0 ? min(providersListHeight, Self.maxSubpageListHeight) : fallbackHeight

        return VStack(spacing: 16) {
            header(title: "供应商", back: true, showsSettings: true)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(groups) { group in
                            if group.id != groups.first?.id {
                                Divider().padding(.horizontal, 20)
                            }
                            choiceRow(
                                title: group.label,
                                detail: "\(group.models.count) 个模型",
                                selected: activeProvider?.id == group.id
                            ) {
                                selectProvider(id: group.id)
                                go(.home)
                            }
                            .id(group.id)
                        }
                    }
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
                    .padding(.horizontal, 20)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { providersListHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: resolvedHeight)
                .onAppear {
                    if let providerID = activeProvider?.id {
                        proxy.scrollTo(providerID, anchor: .center)
                    }
                }
            }
        }
        .padding(.bottom, 28)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: 顶栏与通用行

    private func header(title: String, back: Bool, showsSettings: Bool) -> some View {
        ZStack {
            Text(title)
                .font(.headline)
            HStack {
                Button(action: { if back { go(.home) } else { dismiss() } }) {
                    MoonIcon(back ? "mc-chevron-left" : "mc-close", size: 18)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel(back ? "返回" : "关闭")
                Spacer()
                if showsSettings, client != nil {
                    Button(action: {
                        isModelSearchFocused = false
                        self.showsSettings = true
                    }) {
                        MoonIcon("mc-settings", size: 18)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("管理模型供应商")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
    }

    private func dialSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(title)
            content()
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
    }

    private func choiceRow(
        title: String,
        detail: String? = nil,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 12)
                if let detail {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                MoonIcon("mc-check", size: 16)
                    .foregroundStyle(Palette.kimi)
                    .opacity(selected ? 1 : 0)
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: 联动提交

    private func selectModel(id modelID: String) {
        guard let model = models.first(where: { $0.model == modelID }),
              model.model != selectedModel?.model else { return }
        if model.provider != activeProvider?.id {
            modelsListHeight = 0
        }
        let nextEffort = model.normalizedThinking(activeEffort)
        pendingModelID = model.model
        pendingEffort = nextEffort
        lastModelByProvider[model.provider] = model.model
        applyModel(model, nextEffort)
    }

    private func selectEffort(_ option: String) {
        guard let model = selectedModel, option != activeEffort else { return }
        pendingEffort = option
        applyEffort(model, option)
    }

    private func selectProvider(id providerID: String) {
        guard let group = groups.first(where: { $0.id == providerID }),
              group.id != activeProvider?.id else { return }
        if let current = selectedModel {
            lastModelByProvider[current.provider] = current.model
        }
        guard let target = ModelCatalog.targetModel(
            in: group,
            rememberedModelID: lastModelByProvider[group.id]
        ) else { return }
        let nextEffort = target.normalizedThinking(activeEffort)
        pendingModelID = target.model
        pendingEffort = nextEffort
        lastModelByProvider[target.provider] = target.model
        modelsListHeight = 0
        applyModel(target, nextEffort)
    }
}

private extension View {
    /// 只有当前页把内容高度报给外层 detent，避免切页动画中旧页把高度改回去。
    func reportHeight(when active: Bool, to report: ((CGFloat) -> Void)?) -> some View {
        onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            if active, height > 0 { report?(height) }
        }
    }
}
