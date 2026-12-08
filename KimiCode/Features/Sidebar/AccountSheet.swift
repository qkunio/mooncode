import SwiftUI

/// 全屏个人设置入口（参考精简卡片分层结构，所有细节配置全部收纳到二级页面）：
/// - 顶部主卡：个人账户 / 订阅管理 / 用量与限额
/// - 偏好设置：模型与 Agent / 外观与个性化 / 会话与设备
/// - 其他：网页端 / 开发者选项（仅 DEBUG）
struct AccountSheet: View {
    @Binding var showsDevicesInSidebar: Bool

    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    private var showsOtherSection: Bool {
        #if DEBUG
        return true
        #else
        return !app.isDemoMode
        #endif
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    accountOverviewCard
                    preferencesSection
                    if showsOtherSection {
                        otherSection
                    }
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
                                    Text("PRO")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(Palette.kimi)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Palette.kimi.opacity(0.12), in: .capsule)
                                }
                            }
                            Text(app.isDemoMode ? "体验账户" : "个人账户")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 8)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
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
                        systemImage: "creditcard",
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
                        systemImage: "chart.line.uptrend.xyaxis",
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
                        ModelAgentSettingsView()
                    } label: {
                        SettingsNavRowLabel(
                            systemImage: "cpu",
                            title: "模型与 Agent"
                        )
                    }
                    .buttonStyle(.plain)

                    rowDivider

                    NavigationLink {
                        AppearanceSettingsView()
                    } label: {
                        SettingsNavRowLabel(
                            systemImage: "paintpalette",
                            title: "外观与个性化"
                        )
                    }
                    .buttonStyle(.plain)

                    rowDivider

                    NavigationLink {
                        DevicesSettingsView(showsDevicesInSidebar: $showsDevicesInSidebar)
                    } label: {
                        SettingsNavRowLabel(
                            systemImage: "laptopcomputer.and.iphone",
                            title: "会话与设备"
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 其他

    private var otherSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("其他")

            SettingsCard {
                VStack(spacing: 0) {
                    if !app.isDemoMode {
                        Button {
                            if let url = app.webFallbackURL {
                                openURL(url)
                            }
                        } label: {
                            SettingsNavRowLabel(
                                systemImage: "globe",
                                title: "网页端"
                            )
                            .opacity(app.webFallbackURL == nil ? 0.45 : 1)
                        }
                        .buttonStyle(.plain)
                        .disabled(app.webFallbackURL == nil)

                        #if DEBUG
                        rowDivider
                        #endif
                    }

                    #if DEBUG
                    NavigationLink {
                        DeveloperOptionsView()
                    } label: {
                        SettingsNavRowLabel(
                            systemImage: "apple.terminal",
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
    let systemImage: String
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.primary)
                .frame(width: 24, alignment: .center)

            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 8)

            if let trailing {
                Text(trailing)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tertiary)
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
                                Text("PRO")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Palette.kimi)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Palette.kimi.opacity(0.12), in: .capsule)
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

// MARK: - 二级页 3：模型与 Agent（默认模型 / 默认强度 / 默认权限）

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
                            HStack(spacing: 12) {
                                Text("默认权限")
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .fixedSize()
                                Spacer(minLength: 8)
                                HStack(spacing: 6) {
                                    let mode = app.defaultPermissionMode ?? .manual
                                    MoonIcon(mode.symbolName, size: 17)
                                    Text(mode.title)
                                    if isSavingDefault {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        MoonIcon("mc-chevron-up-down", size: 13)
                                    }
                                }
                                .font(.body)
                                .foregroundStyle(.secondary)
                            }
                            .frame(minHeight: 36)
                            .contentShape(.rect)
                        }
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
        .navigationTitle("模型与 Agent")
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

    private func settingRow(title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
                .fixedSize()
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Text(value)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if isSavingDefault {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.tertiary)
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

// MARK: - 二级页 4：外观与个性化（App 图标 / 桌面用量小组件）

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
                            HStack(spacing: 12) {
                                Image(systemName: "app.badge")
                                    .font(.system(size: 17))
                                    .foregroundStyle(.primary)
                                    .frame(width: 24)
                                Text("App 图标")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                if !app.pro.isPro {
                                    ProBadge()
                                }
                                Spacer(minLength: 8)
                                Text(MoonAppIcon.current.title)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .frame(minHeight: 40)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)

                        Divider().padding(.vertical, 6)

                        NavigationLink {
                            UsageWidgetGuideView()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "rectangle.3.group")
                                    .font(.system(size: 17))
                                    .foregroundStyle(.primary)
                                    .frame(width: 24)
                                Text("桌面用量小组件")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                if !app.pro.isPro {
                                    ProBadge()
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .frame(minHeight: 40)
                            .contentShape(.rect)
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

// MARK: - 二级页 5：会话与设备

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
        .navigationTitle("会话与设备")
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

// MARK: - 二级页 6：开发者选项（仅 DEBUG）

#if DEBUG
private struct DeveloperOptionsView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SettingsCard {
                    Toggle(
                        "本地解锁 MoonCode Pro 预览",
                        isOn: Binding(
                            get: { app.pro.debugProOverride },
                            set: { enabled in
                                app.pro.debugProOverride = enabled
                                app.syncWidgetSnapshot()
                            }
                        )
                    )
                    .frame(minHeight: 36)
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
