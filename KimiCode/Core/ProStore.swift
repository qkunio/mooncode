import Foundation
import Observation
import StoreKit
import WidgetKit

/// MoonCode Pro 权益项，用于触发付费墙时高亮对应卖点。
enum ProFeature: String, Identifiable, CaseIterable, Sendable {
    case steerAndQueue
    case voiceInput
    case skills
    case usageWidget
    case appIcons

    var id: String { rawValue }

    var title: String {
        switch self {
        case .steerAndQueue: "消息排队与插话"
        case .voiceInput: "长按语音输入"
        case .skills: "技能快捷导入"
        case .usageWidget: "Kimi 剩余用量小组件"
        case .appIcons: "多款精选 App 图标"
        }
    }

    var subtitle: String {
        switch self {
        case .steerAndQueue: "Agent 运行中可加入电脑端队列依次执行，或随时插话纠偏"
        case .voiceInput: "长按输入框说话，实时转成文字，上滑取消"
        case .skills: "输入 / 或点 +，一键调用电脑端全部技能"
        case .usageWidget: "主屏与锁屏直看剩余额度与重置倒计时"
        case .appIcons: "专属个性图标，适配浅色、深色与色调模式"
        }
    }

    var iconName: String {
        switch self {
        case .steerAndQueue: "mc-list-bullet"
        case .voiceInput: "mc-audio"
        case .skills: "mc-skill-bolt"
        case .usageWidget: "mc-battery"
        case .appIcons: "mc-compose"
        }
    }
}

/// Agent 运行中发送消息的行为（Pro 权益）。
enum RunningSendBehavior: String, CaseIterable, Identifiable, Sendable {
    case queue
    case steer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .queue: "消息排队"
        case .steer: "插话"
        }
    }

    var subtitle: String {
        switch self {
        case .queue: "将消息加入电脑端待发送队列，待当前回复完成后自动依次发送"
        case .steer: "立即将消息插入当前执行中的轮次，引导 Agent 实时调整"
        }
    }

    var symbolName: String {
        switch self {
        case .queue: "mc-message-queue"
        case .steer: "mc-message-steer"
        }
    }
}

/// 订阅方案选项。
enum ProPlan: String, CaseIterable, Identifiable, Sendable {
    case yearly
    case monthly

    var id: String { rawValue }

    var productID: String {
        switch self {
        case .monthly: ProStore.monthlyProductID
        case .yearly: ProStore.yearlyProductID
        }
    }

    var title: String {
        switch self {
        case .monthly: "月度订阅"
        case .yearly: "年度订阅"
        }
    }

    var fallbackPriceText: String {
        switch self {
        case .monthly: "¥18"
        case .yearly: "¥68"
        }
    }

    var periodUnit: String {
        switch self {
        case .monthly: "/ 月"
        case .yearly: "/ 年"
        }
    }
}

/// StoreKit 2 订阅状态管理。
///
/// 纯端侧 Apple JWS 签名校验，权益绑定 Apple ID（跨体验模式与真实 Kimi 账号无缝生效）。
@MainActor
@Observable
final class ProStore {
    nonisolated static let subscriptionGroupID = "21509842"
    nonisolated static let monthlyProductID = "com.qinkun.kimicode.pro.monthly"
    nonisolated static let yearlyProductID = "com.qinkun.kimicode.pro.yearly"
    nonisolated static let allProductIDs = [monthlyProductID, yearlyProductID]

    nonisolated static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacyURL = URL(string: "https://github.com/qkunio/mooncode#%E9%9A%90%E7%A7%81")!
    nonisolated static let runningSendBehaviorKey = "kimi.pro.runningSendBehavior"
    nonisolated static let dismissedRunningSendUpsellKey = "kimi.pro.dismissedRunningSendUpsell"

    /// Agent 运行中发送消息的行为偏好（默认 `.queue` 消息排队）。
    var runningSendBehavior: RunningSendBehavior {
        didSet {
            UserDefaults.standard.set(runningSendBehavior.rawValue, forKey: Self.runningSendBehaviorKey)
        }
    }

    private(set) var products: [String: Product] = [:]
    private(set) var isLoadingProducts = false
    private(set) var isPurchasing = false
    private(set) var isRestoring = false
    private var storeKitIntroOfferEligible = true
    private(set) var activeProductID: String?
    private(set) var expirationDate: Date?
    private(set) var hasStoreKitEntitlement = false
    var statusMessage: String?
    var errorMessage: String?

    /// 需要弹出付费墙时赋值；传 `nil` 关闭。
    var paywallPresentation: PaywallPresentation?

    struct PaywallPresentation: Identifiable, Equatable {
        let id = UUID()
        let feature: ProFeature?
    }

    #if DEBUG
    enum DebugSubscriptionMode: String, CaseIterable, Identifiable {
        case storeKit
        case forcePro
        case forceFree

        var id: String { rawValue }

        var title: String {
            switch self {
            case .storeKit: "跟随真实"
            case .forcePro: "强制 Pro"
            case .forceFree: "强制免费"
            }
        }
    }

    private static let debugModeKey = "mooncode.debug.subscriptionMode"
    /// 仅 Debug 构建使用的本地状态覆写，方便随时对比免费版与 Pro 版体验。
    var debugSubscriptionMode: DebugSubscriptionMode {
        didSet {
            UserDefaults.standard.set(debugSubscriptionMode.rawValue, forKey: Self.debugModeKey)
            syncSharedProStatus()
        }
    }
    #endif

    var isEligibleForIntroOffer: Bool {
        #if DEBUG
        if debugSubscriptionMode == .forceFree { return true }
        #endif
        return storeKitIntroOfferEligible
    }

    var isPro: Bool {
        #if DEBUG
        switch debugSubscriptionMode {
        case .storeKit: return hasStoreKitEntitlement
        case .forcePro: return true
        case .forceFree: return false
        }
        #else
        return hasStoreKitEntitlement
        #endif
    }

    var monthlyProduct: Product? { products[Self.monthlyProductID] }
    var yearlyProduct: Product? { products[Self.yearlyProductID] }

    var activePlanTitle: String {
        #if DEBUG
        if debugSubscriptionMode == .forcePro && !hasStoreKitEntitlement {
            return "本地调试预览"
        }
        #endif
        if activeProductID == Self.yearlyProductID { return "年度订阅（¥68/年）" }
        if activeProductID == Self.monthlyProductID { return "月度订阅（¥18/月）" }
        return "MoonCode Pro"
    }

    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init() {
        if let raw = UserDefaults.standard.string(forKey: Self.runningSendBehaviorKey),
           let saved = RunningSendBehavior(rawValue: raw) {
            self.runningSendBehavior = saved
        } else {
            self.runningSendBehavior = .queue
        }
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: Self.debugModeKey),
           let saved = DebugSubscriptionMode(rawValue: raw) {
            self.debugSubscriptionMode = saved
        } else if UserDefaults.standard.bool(forKey: "mooncode.debug.proOverride") {
            self.debugSubscriptionMode = .forcePro
        } else {
            self.debugSubscriptionMode = .storeKit
        }
        #endif
        updatesTask = Task { [weak self] in
            guard let self else { return }
            await self.refreshEntitlements()
            await self.loadProducts()
            await self.observeTransactions()
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    /// 请求使用某项 Pro 功能：已开通直接返回 `true`，否则弹出对应卖点的付费墙。
    @discardableResult
    func requirePro(for feature: ProFeature) -> Bool {
        if isPro { return true }
        presentPaywall(for: feature)
        return false
    }

    func presentPaywall(for feature: ProFeature? = nil) {
        errorMessage = nil
        statusMessage = nil
        paywallPresentation = PaywallPresentation(feature: feature)
    }

    func dismissPaywall() {
        paywallPresentation = nil
    }

    func product(for plan: ProPlan) -> Product? {
        products[plan.productID]
    }

    func loadProducts() async {
        guard !isLoadingProducts else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            let fetched = try await Product.products(for: Self.allProductIDs)
            var map: [String: Product] = [:]
            for product in fetched {
                map[product.id] = product
            }
            products = map
            if let monthly = map[Self.monthlyProductID],
               let subscription = monthly.subscription {
                storeKitIntroOfferEligible = await subscription.isEligibleForIntroOffer
            } else {
                storeKitIntroOfferEligible = !hasStoreKitEntitlement
            }
        } catch {
            // 未配置 StoreKit / 离线时不阻断界面展示，允许点击购买时重试拉取。
            storeKitIntroOfferEligible = !hasStoreKitEntitlement
        }
    }

    func refreshEntitlements() async {
        var matchedID: String?
        var latestExpiration: Date?

        for await result in Transaction.currentEntitlements {
            guard case let .verified(transaction) = result else { continue }
            guard Self.allProductIDs.contains(transaction.productID) else { continue }
            guard transaction.revocationDate == nil else { continue }
            if let expiration = transaction.expirationDate, expiration <= .now {
                continue
            }
            if matchedID == nil || transaction.productID == Self.yearlyProductID {
                matchedID = transaction.productID
            }
            if let expiration = transaction.expirationDate {
                latestExpiration = max(latestExpiration ?? expiration, expiration)
            }
        }

        hasStoreKitEntitlement = matchedID != nil
        activeProductID = matchedID
        expirationDate = latestExpiration

        if let monthly = monthlyProduct, let subscription = monthly.subscription {
            storeKitIntroOfferEligible = await subscription.isEligibleForIntroOffer
        } else if hasStoreKitEntitlement {
            storeKitIntroOfferEligible = false
        }

        syncSharedProStatus()
    }

    func purchase(_ plan: ProPlan) async {
        guard !isPurchasing else { return }
        errorMessage = nil
        statusMessage = nil
        isPurchasing = true
        defer { isPurchasing = false }

        if products[plan.productID] == nil {
            await loadProducts()
        }

        guard let product = products[plan.productID] else {
            #if DEBUG
            errorMessage = "当前无法获取 App Store 订阅商品。若正在本地自编译或模拟器中测试，请确认 Scheme 已关联 MoonCodePro.storekit。"
            #else
            errorMessage = "当前无法获取 App Store 订阅商品，请检查网络连接后重试。"
            #endif
            return
        }

        do {
            let result = try await product.purchase()
            switch result {
            case let .success(verification):
                switch verification {
                case let .verified(transaction):
                    await transaction.finish()
                    #if DEBUG
                    if debugSubscriptionMode == .forceFree {
                        debugSubscriptionMode = .storeKit
                    }
                    #endif
                    await refreshEntitlements()
                    statusMessage = "已成功开通 MoonCode Pro"
                case .unverified:
                    errorMessage = "无法验证此次购买凭证，请稍后重试或点击恢复购买。"
                }
            case .userCancelled:
                break
            case .pending:
                statusMessage = "购买正在等待家庭审批或系统确认。"
            @unknown default:
                break
            }
        } catch {
            errorMessage = "订阅失败：\(error.localizedDescription)"
        }
    }

    func restore() async {
        guard !isRestoring else { return }
        errorMessage = nil
        statusMessage = nil
        isRestoring = true
        defer { isRestoring = false }

        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if hasStoreKitEntitlement {
                #if DEBUG
                if debugSubscriptionMode == .forceFree {
                    debugSubscriptionMode = .storeKit
                }
                #endif
                statusMessage = "已恢复 MoonCode Pro 订阅"
            } else {
                statusMessage = "未找到有效的 MoonCode Pro 订阅记录"
            }
        } catch {
            errorMessage = "恢复购买失败：\(error.localizedDescription)"
        }
    }

    private func observeTransactions() async {
        for await result in Transaction.updates {
            guard case let .verified(transaction) = result else { continue }
            await transaction.finish()
            await refreshEntitlements()
        }
    }

    private func syncSharedProStatus() {
        SharedUsageStore.updateProStatus(isPro)
        WidgetCenter.shared.reloadTimelines(ofKind: SharedUsageStore.widgetKind)
    }
}
