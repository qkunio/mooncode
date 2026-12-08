import Foundation

/// 主 App 与桌面小组件共享的 Kimi 剩余用量快照。
///
/// 只存脱敏后的用量占比、重置时间、设备名称与 Pro 状态，**绝不存放任何登录凭证或 Token**。
struct WidgetUsageSnapshot: Codable, Equatable, Sendable {
    struct QuotaItem: Codable, Equatable, Identifiable, Sendable {
        let id: String
        let title: String
        /// 剩余比例（0...1）。
        let remainingRatio: Double
        let resetAt: Date?

        var usedRatio: Double { min(max(1 - remainingRatio, 0), 1) }
        var clampedRemainingRatio: Double { min(max(remainingRatio, 0), 1) }

        var remainingPercentText: String {
            clampedRemainingRatio.formatted(.percent.precision(.fractionLength(0)))
        }

        var usedPercentText: String {
            usedRatio.formatted(.percent.precision(.fractionLength(0)))
        }

        func resetCaption(now: Date = .now) -> String? {
            guard let resetAt else { return nil }
            let remaining = resetAt.timeIntervalSince(now)
            guard remaining > 0 else { return "即将重置" }
            let minutes = Int(remaining / 60)
            let days = minutes / 1440
            let hours = (minutes % 1440) / 60
            let mins = minutes % 60
            if days > 0 {
                return hours > 0 ? "\(days)天\(hours)小时后重置" : "\(days)天后重置"
            }
            if hours > 0 {
                return "\(hours)小时\(mins)分后重置"
            }
            return "\(max(mins, 1))分钟后重置"
        }
    }

    var isPro: Bool
    var isSignedIn: Bool
    var isDemoMode: Bool
    var accountName: String?
    var onlineDeviceCount: Int
    var totalDeviceCount: Int
    var activeDeviceName: String?
    var items: [QuotaItem]
    var updatedAt: Date

    static let empty = WidgetUsageSnapshot(
        isPro: false,
        isSignedIn: false,
        isDemoMode: false,
        accountName: nil,
        onlineDeviceCount: 0,
        totalDeviceCount: 0,
        activeDeviceName: nil,
        items: [],
        updatedAt: .now
    )

    static let preview = WidgetUsageSnapshot(
        isPro: true,
        isSignedIn: true,
        isDemoMode: true,
        accountName: "体验账号",
        onlineDeviceCount: 2,
        totalDeviceCount: 3,
        activeDeviceName: "Demo-MacBook",
        items: [
            QuotaItem(id: "limit5h", title: "5 小时", remainingRatio: 0.78, resetAt: Date().addingTimeInterval(3 * 3600 + 25 * 60)),
            QuotaItem(id: "limit7d", title: "每周", remainingRatio: 0.64, resetAt: Date().addingTimeInterval(4 * 86400 + 11 * 3600)),
            QuotaItem(id: "monthTotal", title: "每月", remainingRatio: 0.85, resetAt: Date().addingTimeInterval(18 * 86400)),
        ],
        updatedAt: .now
    )
}

enum SharedUsageStore {
    static let appGroupID = "group.com.qinkun.kimicode"
    static let widgetKind = "KimiUsageWidget"
    static let snapshotKey = "mooncode.widget.usageSnapshot.v1"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    static func save(_ snapshot: WidgetUsageSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: snapshotKey)
    }

    static func load() -> WidgetUsageSnapshot {
        guard let data = defaults.data(forKey: snapshotKey),
              let snapshot = try? JSONDecoder().decode(WidgetUsageSnapshot.self, from: data) else {
            return .empty
        }
        return snapshot
    }

    static func updateProStatus(_ isPro: Bool) {
        var current = load()
        guard current.isPro != isPro else { return }
        current.isPro = isPro
        current.updatedAt = .now
        save(current)
    }
}
