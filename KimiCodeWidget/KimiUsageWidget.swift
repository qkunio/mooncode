import AppIntents
import SwiftUI
import WidgetKit

@main
struct KimiCodeWidgetBundle: WidgetBundle {
    var body: some Widget {
        KimiUsageWidget()
    }
}

struct RefreshKimiUsageIntent: AppIntent {
    static let title: LocalizedStringResource = "刷新 Kimi 用量"
    static let description = IntentDescription("重新读取 MoonCode 同步的最新 Kimi 剩余用量快照。")

    func perform() async throws -> some IntentResult {
        WidgetCenter.shared.reloadTimelines(ofKind: SharedUsageStore.widgetKind)
        return .result()
    }
}

struct KimiUsageEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetUsageSnapshot
}

struct KimiUsageProvider: TimelineProvider {
    func placeholder(in _: Context) -> KimiUsageEntry {
        KimiUsageEntry(date: .now, snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (KimiUsageEntry) -> Void) {
        let loaded = SharedUsageStore.load()
        let snapshot = (context.isPreview && loaded.items.isEmpty) ? .preview : loaded
        completion(KimiUsageEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in _: Context, completion: @escaping (Timeline<KimiUsageEntry>) -> Void) {
        let snapshot = SharedUsageStore.load()
        let entry = KimiUsageEntry(date: .now, snapshot: snapshot)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: .now)
            ?? Date().addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

struct KimiUsageWidget: Widget {
    let kind: String = SharedUsageStore.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: KimiUsageProvider()) { entry in
            KimiUsageWidgetView(entry: entry)
        }
        .configurationDisplayName("Kimi 剩余用量")
        .description("在主屏或锁屏随时查看 5 小时 / 每周 / 每月剩余额度与在线设备。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

private struct KimiUsageWidgetView: View {
    let entry: KimiUsageEntry

    @Environment(\.widgetFamily) private var family

    private var snapshot: WidgetUsageSnapshot { entry.snapshot }
    private var primaryItem: WidgetUsageSnapshot.QuotaItem? { snapshot.items.first }
    private var deepLinkURL: URL {
        URL(string: snapshot.isPro ? "mooncode://usage" : "mooncode://pro")!
    }

    private let kimiBlue = Color(red: 0.01, green: 0.48, blue: 1.0)

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            case .systemMedium:
                mediumView
            case .accessoryCircular:
                circularAccessory
            case .accessoryRectangular:
                rectangularAccessory
            default:
                smallView
            }
        }
        .widgetURL(deepLinkURL)
        .containerBackground(for: .widget) {
            Color(.systemBackground)
        }
    }

    // MARK: 小号主屏小组件

    @ViewBuilder
    private var smallView: some View {
        if !snapshot.isPro {
            lockedCard(compact: true)
        } else if !snapshot.isSignedIn || snapshot.items.isEmpty {
            emptyCard(compact: true)
        } else if let primary = primaryItem {
            let remaining = primary.clampedRemainingRatio
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    WidgetFaceMark(color: kimiBlue)
                        .frame(width: 22, height: 14)
                    Spacer(minLength: 4)
                    Text(primary.title)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                HStack(alignment: .bottom, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("剩余")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(primary.remainingPercentText)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(remainingColor(for: remaining))
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    WidgetRingGauge(ratio: remaining, color: remainingColor(for: remaining), lineWidth: 5)
                        .frame(width: 34, height: 34)
                }

                HStack(spacing: 5) {
                    Circle()
                        .fill(snapshot.onlineDeviceCount > 0 ? Color.green : Color.secondary.opacity(0.6))
                        .frame(width: 6, height: 6)
                    Text(primary.resetCaption(now: entry.date) ?? deviceSummaryText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    // MARK: 中号主屏小组件

    @ViewBuilder
    private var mediumView: some View {
        if !snapshot.isPro {
            lockedCard(compact: false)
        } else if !snapshot.isSignedIn || snapshot.items.isEmpty {
            emptyCard(compact: false)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    WidgetFaceMark(color: kimiBlue)
                        .frame(width: 24, height: 15)
                    Text("Kimi 剩余用量")
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(snapshot.onlineDeviceCount > 0 ? Color.green : Color.secondary.opacity(0.6))
                            .frame(width: 6, height: 6)
                        Text(deviceSummaryText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Button(intent: RefreshKimiUsageIntent()) {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                            .background(Color.primary.opacity(0.06), in: .circle)
                    }
                    .buttonStyle(.plain)
                }

                VStack(spacing: 8) {
                    ForEach(snapshot.items.prefix(3)) { item in
                        let remaining = item.clampedRemainingRatio
                        let color = remainingColor(for: remaining)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(item.title)
                                    .font(.caption.weight(.medium))
                                Spacer(minLength: 4)
                                if let reset = item.resetCaption(now: entry.date) {
                                    Text(reset)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Text("剩余 \(item.remainingPercentText)")
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(color)
                            }
                            WidgetProgressBar(ratio: remaining, tint: color)
                        }
                    }
                }
            }
        }
    }

    // MARK: 锁屏小组件

    @ViewBuilder
    private var circularAccessory: some View {
        if snapshot.isPro, let primary = primaryItem {
            Gauge(value: primary.clampedRemainingRatio) {
                Text("Kimi")
            } currentValueLabel: {
                Text(primary.remainingPercentText)
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
            }
            .gaugeStyle(.accessoryCircular)
        } else {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: snapshot.isPro ? "gauge.with.dots.needle.bottom.50percent" : "lock.fill")
                    .font(.body.weight(.semibold))
            }
        }
    }

    @ViewBuilder
    private var rectangularAccessory: some View {
        if snapshot.isPro, let primary = primaryItem {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("Kimi \(primary.title)")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text("剩 \(primary.remainingPercentText)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                }
                ProgressView(value: primary.clampedRemainingRatio)
                    .progressViewStyle(.linear)
                Text(primary.resetCaption(now: entry.date) ?? deviceSummaryText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("MoonCode Pro")
                    .font(.caption.weight(.semibold))
                Text(snapshot.isPro ? "打开 App 同步用量" : "订阅后解锁用量小组件")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: 状态卡片

    private func lockedCard(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                WidgetFaceMark(color: kimiBlue)
                    .frame(width: 24, height: 15)
                Spacer()
                Text("PRO")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(kimiBlue, in: .capsule)
            }
            Spacer(minLength: 0)
            Text("Kimi 剩余用量")
                .font(compact ? .subheadline.weight(.bold) : .headline)
            Text(compact ? "轻点升级解锁桌面看板" : "升级 MoonCode Pro，随时在主屏与锁屏查看 5 小时 / 每周额度与重置倒计时。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(compact ? 2 : 3)
        }
    }

    private func emptyCard(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetFaceMark(color: kimiBlue)
                .frame(width: 24, height: 15)
            Spacer(minLength: 0)
            Text("Kimi 剩余用量")
                .font(compact ? .subheadline.weight(.bold) : .headline)
            Text("打开 Moon Code 连接设备后自动同步剩余额度。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private var deviceSummaryText: String {
        if snapshot.onlineDeviceCount > 0 {
            if let name = snapshot.activeDeviceName, !name.isEmpty {
                return "\(name) 在线"
            }
            return "\(snapshot.onlineDeviceCount) 台在线"
        }
        return "暂无在线设备"
    }

    private func remainingColor(for remaining: Double) -> Color {
        switch remaining {
        case ..<0.15: .red
        case ..<0.35: .orange
        default: kimiBlue
        }
    }
}

private struct WidgetFaceMark: View {
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack {
                RoundedRectangle(cornerRadius: h * 0.28, style: .continuous)
                    .fill(color)
                HStack(spacing: w * 0.16) {
                    Rectangle()
                        .fill(.white)
                        .frame(width: w * 0.12, height: h * 0.28)
                    Rectangle()
                        .fill(.white)
                        .frame(width: w * 0.12, height: h * 0.28)
                }
                .offset(x: w * 0.12, y: -h * 0.08)
            }
        }
    }
}

private struct WidgetRingGauge: View {
    let ratio: Double
    let color: Color
    var lineWidth: CGFloat = 5

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.18), lineWidth: lineWidth)
            if ratio > 0 {
                Circle()
                    .trim(from: 0, to: min(max(ratio, 0), 1))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(lineWidth / 2)
    }
}

private struct WidgetProgressBar: View {
    let ratio: Double
    let tint: Color

    var body: some View {
        Capsule()
            .fill(tint.opacity(0.18))
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    if ratio > 0 {
                        Capsule()
                            .fill(tint)
                            .frame(width: max(proxy.size.height, proxy.size.width * min(max(ratio, 0), 1)))
                    }
                }
            }
            .frame(height: 6)
    }
}
