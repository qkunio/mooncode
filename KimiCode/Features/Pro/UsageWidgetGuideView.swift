import SwiftUI
import WidgetKit

/// 个人面板 → 桌面用量小组件预览与引导页：实时渲染当前账号（或体验模式）在小号/中号小组件上的真实效果。
struct UsageWidgetGuideView: View {
    @Environment(AppModel.self) private var app
    @State private var isRefreshing = false

    private var snapshot: WidgetUsageSnapshot {
        let loaded = SharedUsageStore.load()
        if !loaded.items.isEmpty {
            return loaded
        }
        var fallback = WidgetUsageSnapshot.preview
        fallback.isPro = app.pro.isPro
        return fallback
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if !app.pro.isPro {
                    unlockBanner
                }

                VStack(alignment: .leading, spacing: 12) {
                    sectionHeader("中号小组件预览")
                    mediumWidgetPreview
                }

                VStack(alignment: .leading, spacing: 12) {
                    sectionHeader("小号小组件预览")
                    HStack {
                        Spacer()
                        smallWidgetPreview
                        Spacer()
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    sectionHeader("添加到主屏 / 锁屏")
                    VStack(alignment: .leading, spacing: 12) {
                        stepRow(number: "1", text: "长按 iPhone 主屏幕空白处，点击左上角「编辑 → 添加小组件」。")
                        stepRow(number: "2", text: "搜索「Moon Code」，选择小号、中号或锁屏环形小组件。")
                        stepRow(number: "3", text: "每次在 App 内刷新用量或切换设备，桌面小组件都会自动同步最新数据。")
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22, style: .continuous))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("桌面用量小组件")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task {
                        isRefreshing = true
                        await app.refreshUsage()
                        WidgetCenter.shared.reloadTimelines(ofKind: SharedUsageStore.widgetKind)
                        isRefreshing = false
                    }
                } label: {
                    if isRefreshing {
                        ProgressView().controlSize(.small)
                    } else {
                        MoonIcon("mc-refresh", size: 17)
                    }
                }
                .accessibilityLabel("同步小组件数据")
            }
        }
        .task {
            await app.refreshUsage()
        }
    }

    private var unlockBanner: some View {
        Button {
            app.pro.presentPaywall(for: .usageWidget)
        } label: {
            HStack(spacing: 12) {
                MoonIcon("mc-lock", size: 18)
                    .foregroundStyle(Palette.kimi)
                VStack(alignment: .leading, spacing: 2) {
                    Text("升级 MoonCode Pro 激活桌面小组件")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("实时同步 5 小时 / 每周剩余额度与在线设备")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                ProBadge()
            }
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
    }

    private var smallWidgetPreview: some View {
        let primary = snapshot.items.first
        let remaining = primary?.clampedRemainingRatio ?? 0.78
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                KimiFace(animating: false)
                    .scaleEffect(0.85)
                    .frame(width: 22, height: 15)
                Spacer()
                Text(primary?.title ?? "5 小时")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("剩余")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(remaining.formatted(.percent.precision(.fractionLength(0))))
                        .font(.title.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(remainingColor(for: remaining))
                }
                Spacer(minLength: 0)
                ContextRingGauge(ratio: remaining, lineWidth: 5)
                    .frame(width: 36, height: 36)
            }

            if let reset = primary?.resetCaption() {
                Text(reset)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(16)
        .frame(width: 164, height: 164)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26, style: .continuous))
        .overlay {
            if !app.pro.isPro {
                lockedOverlay
            }
        }
        .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
    }

    private var mediumWidgetPreview: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                KimiFace(animating: false)
                    .scaleEffect(0.9)
                    .frame(width: 24, height: 16)
                Text("Kimi 剩余用量")
                    .font(.subheadline.weight(.bold))
                Spacer()
                HStack(spacing: 5) {
                    Circle()
                        .fill(snapshot.onlineDeviceCount > 0 ? Color.green : Color.secondary)
                        .frame(width: 6, height: 6)
                    Text(snapshot.onlineDeviceCount > 0 ? "\(snapshot.onlineDeviceCount) 台在线" : "暂无在线设备")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(spacing: 10) {
                ForEach(snapshot.items.prefix(3)) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(item.title)
                                .font(.caption.weight(.medium))
                            Spacer()
                            if let reset = item.resetCaption() {
                                Text(reset)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Text("剩余 \(item.remainingPercentText)")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(remainingColor(for: item.clampedRemainingRatio))
                        }
                        UsageBar(
                            ratio: item.clampedRemainingRatio,
                            tint: remainingColor(for: item.clampedRemainingRatio),
                            height: 7
                        )
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26, style: .continuous))
        .overlay {
            if !app.pro.isPro {
                lockedOverlay
            }
        }
        .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
    }

    private var lockedOverlay: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(.ultraThinMaterial)
            VStack(spacing: 6) {
                ProBadge()
                Text("订阅 Pro 后自动同步")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func remainingColor(for remaining: Double) -> Color {
        switch remaining {
        case ..<0.15: .red
        case ..<0.35: .orange
        default: Palette.kimi
        }
    }

    private func stepRow(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Palette.kimi, in: .circle)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
