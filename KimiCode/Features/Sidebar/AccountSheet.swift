import SwiftUI

/// 全屏个人设置入口（参考精简卡片分层结构，所有细节配置全部收纳到二级页面）：
/// - 顶部主卡：个人账户 / 订阅管理 / 用量与限额
/// - 偏好设置：消息排队与插话 / 默认模型配置 / 外观与个性化 / 多设备管理
/// - 其它：网页端 / 向作者反馈问题 / 开发者选项（仅 DEBUG）
struct AccountSheet: View {
    private static let feedbackURL = URL(string: "https://xhslink.com/o/Av2Hb7oFghu")!

    @Binding var showsDevicesInSidebar: Bool

    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    accountOverviewCard
                    preferencesSection
                    otherSection
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .refreshable {
                await app.reloadModels()
                await app.refreshDevices()
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SheetCloseButton()
                }
            }
        }
        .task(id: app.endpoint?.deviceID) {
            await app.reloadModels()
        }
        .sheet(
            item: Binding(
                get: { app.isAccountSheetPresented ? app.pro.paywallPresentation : nil },
                set: { if app.isAccountSheetPresented { app.pro.paywallPresentation = $0 } }
            )
        ) { presentation in
            ProPaywallView(highlightedFeature: presentation.feature)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: 顶部主卡片（账号 + 订阅管理 + 用量与限额）

    private var accountOverviewCard: some View {
        SettingsCard {
            VStack(spacing: 0) {
                NavigationLink {
                    AccountProfileDetailView()
                } label: {
                    HStack(spacing: 14) {
                        Avatar(url: app.user?.avatarURL, size: 46)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(app.user?.displayName ?? "Kimi 用户")
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if app.pro.isPro {
                                    ProBadge()
                                        .fixedSize()
                                }
                            }
                            Text(app.isDemoMode ? "体验账户" : "个人账户")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 8)

                        MoonIcon("mc-chevron-right", size: 13)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)

                rowDivider

                Button {
                    app.pro.presentPaywall()
                } label: {
                    SettingsNavRowLabel(
                        icon: "mc-credit-card",
                        title: "MoonCode 订阅管理",
                        trailing: app.pro.isPro ? "MoonCode Pro" : (app.pro.isEligibleForIntroOffer ? "首月 ¥6" : "升级 Pro")
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    PlanUsageView()
                } label: {
                    SettingsNavRowLabel(
                        icon: "mc-chart-line",
                        title: "用量与限额"
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: 偏好设置

    private var preferencesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("偏好设置")

            SettingsCard {
                VStack(spacing: 0) {
                    NavigationLink {
                        RunningSendSettingsView()
                    } label: {
                        SettingsNavRowLabel(
                            icon: "mc-message-queue",
                            title: "消息排队与插话",
                            showsProBadge: true,
                            trailing: app.pro.runningSendBehavior.title
                        )
                    }
                    .buttonStyle(.plain)

                    rowDivider

                    NavigationLink {
                        ModelAgentSettingsView()
                    } label: {
                        SettingsNavRowLabel(
                            icon: "mc-model",
                            title: "默认模型配置"
                        )
                    }
                    .buttonStyle(.plain)

                    rowDivider

                    NavigationLink {
                        AppearanceSettingsView()
                    } label: {
                        SettingsNavRowLabel(
                            icon: "mc-palette",
                            title: "外观与个性化"
                        )
                    }
                    .buttonStyle(.plain)

                    rowDivider

                    NavigationLink {
                        DevicesSettingsView(showsDevicesInSidebar: $showsDevicesInSidebar)
                    } label: {
                        SettingsNavRowLabel(
                            icon: "mc-devices",
                            title: "多设备管理"
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 其它

    private var otherSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("其它")

            SettingsCard {
                VStack(spacing: 0) {
                    if !app.isDemoMode {
                        Button {
                            if let url = app.webFallbackURL {
                                openURL(url)
                            }
                        } label: {
                            SettingsNavRowLabel(
                                icon: "mc-globe",
                                title: "网页端"
                            )
                            .opacity(app.webFallbackURL == nil ? 0.45 : 1)
                        }
                        .buttonStyle(.plain)
                        .disabled(app.webFallbackURL == nil)

                        rowDivider
                    }

                    Button {
                        openURL(Self.feedbackURL)
                    } label: {
                        SettingsNavRowLabel(
                            icon: "mc-session",
                            title: "向作者反馈问题"
                        )
                    }
                    .buttonStyle(.plain)

                    #if DEBUG
                    rowDivider

                    NavigationLink {
                        DeveloperOptionsView()
                    } label: {
                        SettingsNavRowLabel(
                            icon: "mc-terminal",
                            title: "开发者选项"
                        )
                    }
                    .buttonStyle(.plain)
                    #endif
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
    }

    private var rowDivider: some View {
        Divider()
            .padding(.vertical, 6)
    }
}

// MARK: - 复用卡片与导航行组件

private struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            }
    }
}

private struct SettingsNavRowLabel: View {
    let icon: String
    let title: String
    var showsProBadge = false
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            MoonIcon(icon, size: 18)
                .foregroundStyle(.primary)
                .frame(width: 24, alignment: .center)

            HStack(spacing: 6) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if showsProBadge {
                    ProBadge()
                        .fixedSize()
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                if let trailing {
                    Text(trailing)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                MoonIcon("mc-chevron-right", size: 13)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(minHeight: 40)
        .contentShape(.rect)
    }
}

// MARK: - 二级页 1：个人账户详情（含退出登录）

private struct AccountProfileDetailView: View {
    @Environment(AppModel.self) private var app
    @State private var isConfirmingSignOut = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SettingsCard {
                    HStack(spacing: 16) {
                        Avatar(url: app.user?.avatarURL, size: 56)
                        HStack(spacing: 8) {
                            Text(app.user?.displayName ?? "Kimi 用户")
                                .font(.title3.weight(.bold))
                            if app.pro.isPro {
                                ProBadge()
                                    .fixedSize()
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                }

                Button(role: .destructive) {
                    isConfirmingSignOut = true
                } label: {
                    Text(app.isDemoMode ? "退出体验模式" : "退出登录")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("个人账户")
        .navigationBarTitleDisplayMode(.inline)
        .alert(app.isDemoMode ? "退出体验模式？" : "是否退出登录？", isPresented: $isConfirmingSignOut) {
            Button("取消", role: .cancel) {}
            Button("退出", role: .destructive) { app.signOut() }
        }
    }
}

// MARK: - 二级页 2：用量与限额

private struct PlanUsageView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PlanUsageSections(showsFallbackHeader: false)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .refreshable {
            await app.refreshUsage()
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("用量与限额")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: app.endpoint?.deviceID) {
            await app.refreshUsage()
        }
    }
}

// MARK: - 二级页 3：消息排队与插话

private struct RunningSendSettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var selectionCount = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Agent 运行中发送消息行为")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)

                SettingsCard {
                    VStack(spacing: 0) {
                        ForEach(Array(RunningSendBehavior.allCases.enumerated()), id: \.element.id) { index, behavior in
                            behaviorRow(behavior)
                            if index + 1 < RunningSendBehavior.allCases.count {
                                Divider()
                                    .padding(.leading, 36)
                                    .padding(.vertical, 6)
                            }
                        }
                    }
                }

                Text("由于 Kimi Code 服务端暂未开放相关接口，已发送的队列消息不支持调整顺序、删除与编辑，仅支持立即发送。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("消息排队与插话")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: selectionCount)
    }

    private func behaviorRow(_ behavior: RunningSendBehavior) -> some View {
        let isSelected = app.pro.runningSendBehavior == behavior
        return Button {
            guard app.pro.requirePro(for: .steerAndQueue) else { return }
            guard app.pro.runningSendBehavior != behavior else { return }
            withAnimation(.snappy(duration: 0.2)) {
                app.pro.runningSendBehavior = behavior
            }
            selectionCount += 1
        } label: {
            HStack(spacing: 12) {
                MoonIcon(behavior.symbolName, size: 18)
                    .foregroundStyle(.primary)
                    .frame(width: 24, alignment: .center)

                Text(behavior.title)
                    .font(.body)
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if isSelected {
                    MoonIcon("mc-check", size: 16)
                        .foregroundStyle(app.pro.isPro ? Color.primary : Color(.tertiaryLabel))
                }
            }
            .frame(minHeight: 36)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(behavior.title)\(isSelected ? "，当前选择" : "")\(app.pro.isPro ? "" : "，需要 Pro")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - 二级页 4：默认模型配置（默认模型 / 默认强度 / 默认权限）

private struct ModelAgentSettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var isSavingDefault = false
    @State private var actionError: String?

    private var defaultModel: ModelInfo? { app.model(withID: app.defaultModelID) }

    private var defaultModelLabel: String {
        if let defaultModel { return defaultModel.name }
        if let raw = app.defaultModelID, !raw.isEmpty {
            return "\((raw as NSString).lastPathComponent)（不可用）"
        }
        return "未设置"
    }

    private var defaultThinkingLabel: String {
        guard let defaultModel else { return "未设置" }
        guard defaultModel.thinkingKind != .unsupported else { return "不支持" }
        return thinkingOption(for: defaultModel).thinkingOptionLabel
    }

    private func thinkingOption(for model: ModelInfo) -> String {
        ServerConfigDefaults.thinkingOption(app.defaultThinking, for: model)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SettingsCard {
                    VStack(spacing: 0) {
                        NavigationLink {
                            DefaultModelList(models: app.models, selected: app.defaultModelID, select: saveDefaultModel)
                        } label: {
                            settingRow(title: "默认模型", value: defaultModelLabel)
                        }
                        .buttonStyle(.plain)
                        .disabled(app.client == nil || app.models.isEmpty || isSavingDefault)

                        Divider().padding(.vertical, 6)

                        NavigationLink {
                            if let defaultModel {
                                DefaultThinkingList(
                                    model: defaultModel,
                                    selected: thinkingOption(for: defaultModel),
                                    select: saveDefaultThinking
                                )
                            }
                        } label: {
                            settingRow(title: "默认强度", value: defaultThinkingLabel)
                        }
                        .buttonStyle(.plain)
                        .disabled(
                            app.client == nil || defaultModel == nil
                                || (defaultModel?.thinkingOptions.count ?? 0) <= 1 || isSavingDefault
                        )

                        Divider().padding(.vertical, 6)

                        Menu {
                            DefaultPermissionOptions(
                                mode: app.defaultPermissionMode ?? .manual,
                                select: saveDefaultPermission
                            )
                        } label: {
                            settingRow(
                                title: "默认权限",
                                value: (app.defaultPermissionMode ?? .manual).title,
                                accessory: "mc-chevron-up-down"
                            )
                        }
                        .buttonStyle(.plain)
                        .tint(.primary)
                        .disabled(app.client == nil || isSavingDefault)
                    }
                }

                Text("以上默认配置会同步到当前电脑端，仅对新建对话生效，不改变已打开会话的设置。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .refreshable {
            await app.reloadModels()
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("默认模型配置")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: app.endpoint?.deviceID) {
            await app.reloadModels()
        }
        .alert(
            "操作失败",
            isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })
        ) {
            Button("好", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    private func settingRow(title: String, value: String, accessory: String = "mc-chevron-right") -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.body)
                .foregroundStyle(Color(.label))
                .fixedSize()
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Text(value)
                    .font(.body)
                    .foregroundStyle(Color(.secondaryLabel))
                    .lineLimit(1)
                if isSavingDefault {
                    ProgressView().controlSize(.small)
                } else {
                    MoonIcon(accessory, size: 13)
                        .foregroundStyle(Color(.tertiaryLabel))
                }
            }
        }
        .frame(minHeight: 36)
        .contentShape(.rect)
    }

    private func saveDefaultModel(_ id: String) {
        Task {
            isSavingDefault = true
            defer { isSavingDefault = false }
            do {
                try await app.updateDefaultModel(id)
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    private func saveDefaultThinking(_ option: String) {
        guard let defaultModel else { return }
        Task {
            isSavingDefault = true
            defer { isSavingDefault = false }
            do {
                let value = option == "on" ? defaultModel.defaultThinking : option
                try await app.updateDefaultThinking(value)
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    private func saveDefaultPermission(_ mode: PermissionMode) {
        Task {
            isSavingDefault = true
            defer { isSavingDefault = false }
            do {
                try await app.updateDefaultPermission(mode)
            } catch {
                actionError = error.localizedDescription
            }
        }
    }
}

// MARK: - 二级页 5：外观与个性化（App 图标 / 桌面用量小组件）

private struct AppearanceSettingsView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SettingsCard {
                    VStack(spacing: 0) {
                        NavigationLink {
                            AppIconPickerView()
                        } label: {
                            SettingsNavRowLabel(
                                icon: "mc-app-icon",
                                title: "App 图标",
                                showsProBadge: !app.pro.isPro,
                                trailing: MoonAppIcon.current.title
                            )
                        }
                        .buttonStyle(.plain)

                        Divider().padding(.vertical, 6)

                        NavigationLink {
                            UsageWidgetGuideView()
                        } label: {
                            SettingsNavRowLabel(
                                icon: "mc-widget-grid",
                                title: "桌面用量小组件",
                                showsProBadge: !app.pro.isPro
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("外观与个性化")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 二级页 6：多设备管理

private struct DevicesSettingsView: View {
    @Binding var showsDevicesInSidebar: Bool

    @Environment(AppModel.self) private var app
    @State private var showsOfflineDevices = false

    private var onlineDevices: [RemoteDevice] {
        app.devices.filter { app.isDeviceOnline($0) }
    }

    private var offlineDevices: [RemoteDevice] {
        app.devices.filter { !app.isDeviceOnline($0) }
    }

    private var collapsesOfflineDevices: Bool {
        !onlineDevices.isEmpty
            && offlineDevices.count > 1
            && !offlineDevices.contains { $0.deviceID == app.endpoint?.deviceID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SettingsCard {
                    Toggle("在会话栏中显示设备列表", isOn: Binding(
                        get: { showsDevicesInSidebar },
                        set: { value in
                            withAnimation(.snappy(duration: 0.25)) {
                                showsDevicesInSidebar = value
                            }
                        }
                    ))
                    .frame(minHeight: 36)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("我的设备")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)

                    SettingsCard {
                        VStack(spacing: 0) {
                            devicesContent
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .refreshable {
            await app.refreshDevices()
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("多设备管理")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await app.refreshDevices()
        }
    }

    @ViewBuilder
    private var devicesContent: some View {
        if app.devices.isEmpty {
            if app.isLoadingDevices {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在读取设备…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 36)
            } else {
                Text("暂无设备")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                Divider().padding(.vertical, 6)
                refreshDevicesRow
            }
        } else if collapsesOfflineDevices {
            deviceList(onlineDevices)
            Divider().padding(.vertical, 6)
            offlineDevicesToggleRow
            if showsOfflineDevices {
                VStack(spacing: 0) {
                    Divider().padding(.vertical, 6)
                    deviceList(offlineDevices)
                }
                .transition(.opacity)
            }
            Divider().padding(.vertical, 6)
            refreshDevicesRow
        } else {
            deviceList(app.devices)
            Divider().padding(.vertical, 6)
            refreshDevicesRow
        }
    }

    private func deviceList(_ list: [RemoteDevice]) -> some View {
        ForEach(Array(list.enumerated()), id: \.element.id) { index, device in
            deviceRow(device)
            if index + 1 < list.count {
                Divider()
                    .padding(.leading, 20)
                    .padding(.vertical, 6)
            }
        }
    }

    private var offlineDevicesToggleRow: some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) {
                showsOfflineDevices.toggle()
            }
        } label: {
            HStack(spacing: 12) {
                Text("离线设备")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    Text("\(offlineDevices.count)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    MoonIcon("mc-chevron-down", size: 12)
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(showsOfflineDevices ? 180 : 0))
                }
            }
            .frame(minHeight: 36)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func deviceRow(_ device: RemoteDevice) -> some View {
        let isOnline = app.isDeviceOnline(device)
        let isCurrent = device.deviceID == app.endpoint?.deviceID
        return Button {
            Task { await app.select(device) }
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .fill(isOnline ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                Text(device.shortName)
                    .font(.body)
                    .lineLimit(1)
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    if !isOnline {
                        Text("离线")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if isCurrent {
                        MoonIcon("mc-check", size: 16)
                            .foregroundStyle(isOnline ? Palette.kimi : .secondary)
                    }
                }
            }
            .foregroundStyle(isOnline ? .primary : .secondary)
            .frame(minHeight: 36)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isOnline)
    }

    private var refreshDevicesRow: some View {
        Button {
            Task { await app.refreshDevices() }
        } label: {
            HStack(spacing: 8) {
                if app.isLoadingDevices {
                    ProgressView().controlSize(.small)
                    Text("正在刷新设备…")
                        .foregroundStyle(.secondary)
                } else {
                    MoonIcon("mc-refresh", size: 16)
                    Text("刷新设备")
                }
                Spacer(minLength: 0)
            }
            .font(.body)
            .foregroundStyle(Palette.kimi)
            .frame(minHeight: 36)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(app.isLoadingDevices)
    }
}

// MARK: - 二级页 7：开发者选项（仅 DEBUG）

#if DEBUG
private struct DeveloperOptionsView: View {
    @Environment(AppModel.self) private var app
    @AppStorage("kimi.sidebar.dismissedUpgradeTag") private var isUpgradeTagDismissed = false
    @AppStorage("kimi.pro.hasPlayedProReveal") private var hasPlayedProReveal = false
    @AppStorage(ProStore.dismissedRunningSendUpsellKey) private var isRunningSendUpsellDismissed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SettingsCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("订阅状态模拟")
                            .font(.subheadline.weight(.semibold))
                        Picker(
                            "订阅状态模拟",
                            selection: Binding(
                                get: { app.pro.debugSubscriptionMode },
                                set: { mode in
                                    app.pro.debugSubscriptionMode = mode
                                    app.syncWidgetSnapshot()
                                }
                            )
                        ) {
                            ForEach(ProStore.DebugSubscriptionMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        Text("仅 Debug 生效。选「强制免费」可模拟未订阅新用户（含首月特惠），无需删除 Xcode 测试交易。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                SettingsCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("StoreKit 权益")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(app.pro.hasStoreKitEntitlement ? "有效" : "无")
                                .fontWeight(.medium)
                        }
                        Divider()
                        HStack {
                            Text("已加载商品数")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(app.pro.products.count) / 2")
                                .monospacedDigit()
                        }
                        Divider()
                        Button {
                            isUpgradeTagDismissed = false
                        } label: {
                            HStack(spacing: 8) {
                                Text("侧栏「升级 PRO」标签")
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 0)
                                Text(isUpgradeTagDismissed ? "恢复显示" : "已显示")
                                    .fontWeight(.medium)
                                    .foregroundStyle(isUpgradeTagDismissed ? Palette.kimi : .secondary)
                            }
                            .frame(minHeight: 28)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .disabled(!isUpgradeTagDismissed)
                        Divider()
                        Button {
                            isRunningSendUpsellDismissed = false
                        } label: {
                            HStack(spacing: 8) {
                                Text("运行中发送 3 秒 Pro 提示")
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 0)
                                Text(isRunningSendUpsellDismissed ? "恢复展示" : "未关闭")
                                    .fontWeight(.medium)
                                    .foregroundStyle(isRunningSendUpsellDismissed ? Palette.kimi : .secondary)
                            }
                            .frame(minHeight: 28)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .disabled(!isRunningSendUpsellDismissed)
                        Divider()
                        Button {
                            hasPlayedProReveal = false
                            if !app.pro.isPro {
                                app.pro.debugSubscriptionMode = .forcePro
                                app.syncWidgetSnapshot()
                            }
                            app.pro.presentPaywall()
                        } label: {
                            HStack(spacing: 8) {
                                Text("首次订阅庆祝动画")
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 0)
                                Text("预览重播")
                                    .fontWeight(.medium)
                                    .foregroundStyle(Palette.kimi)
                            }
                            .frame(minHeight: 28)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        Divider()
                        Button {
                            Task {
                                await app.pro.loadProducts()
                                await app.pro.refreshEntitlements()
                                app.syncWidgetSnapshot()
                            }
                        } label: {
                            HStack(spacing: 8) {
                                MoonIcon("mc-refresh", size: 16)
                                Text("刷新 StoreKit 与小组件状态")
                                Spacer(minLength: 0)
                            }
                            .foregroundStyle(Palette.kimi)
                            .frame(minHeight: 32)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    .font(.subheadline)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("开发者选项")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif

private struct DefaultThinkingList: View {
    let model: ModelInfo
    let selected: String
    let select: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    private var options: [String] {
        model.thinkingOptions.filter { $0 == "off" } + model.thinkingOptions.filter { $0 != "off" }
    }

    var body: some View {
        List {
            ForEach(options, id: \.self) { option in
                Button {
                    if option != selected { select(option) }
                    dismiss()
                } label: {
                    HStack {
                        Text(option.thinkingOptionLabel)
                            .foregroundStyle(.primary)
                        Spacer()
                        if option == selected {
                            MoonIcon("mc-check", size: 16)
                                .foregroundStyle(Palette.kimi)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("默认强度")
        .navigationBarTitleDisplayMode(.inline)
    }
}
