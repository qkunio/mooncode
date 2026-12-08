import Foundation
import Observation
import StoreKit
import WidgetKit

/// MoonCode Pro 权益项，用于触发付费墙时高亮对应卖点。
enum ProFeature: String, Identifiable, CaseIterable, Sendable {
    case voiceInput
    case skills
    case usageWidget
    case appIcons

    var id: String { rawValue }

    var title: String {
        switch self {
        case .voiceInput: "长按语音输入"
        case .skills: "Skills 快捷导入"
        case .usageWidget: "Kimi 剩余用量小组件"
        case .appIcons: "多款精选 App 图标"
        }
    }

    var subtitle: String {
        switch self {
        case .voiceInput: "长按输入框即可说话，调用苹果原生语音识别实时转文字，上滑取消"
        case .skills: "在 + 菜单或输入 / 时一键浏览并激活电脑端全部 Skills"
        case .usageWidget: "主屏与锁屏小组件直看 5 小时 / 每周剩余额度与重置倒计时"
        case .appIcons: "6 款专属配色图标随心切换，完整适配浅色、深色与色调模式"
        }
    }

    var iconName: String {
        switch self {
        case .voiceInput: "mc-audio"
        case .skills: "mc-skill-bolt"
        case .usageWidget: "mc-battery"
        case .appIcons: "mc-compose"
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

    private(set) var products: [String: Product] = [:]
    private(set) var isLoadingProducts = false
    private(set) var isPurchasing = false
    private(set) var isRestoring = false
    private(set) var isEligibleForIntroOffer = true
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
    private static let debugOverrideKey = "mooncode.debug.proOverride"
    /// 仅 Debug 构建使用的本地预览开关，方便快速对比免费版与 Pro 版体验。
    var debugProOverride: Bool {
        didSet {
            UserDefaults.standard.set(debugProOverride, forKey: Self.debugOverrideKey)
            syncSharedProStatus()
        }
    }
    #endif

    var isPro: Bool {
        #if DEBUG
        if debugProOverride { return true }
        #endif
        return hasStoreKitEntitlement
    }

    var monthlyProduct: Product? { products[Self.monthlyProductID] }
    var yearlyProduct: Product? { products[Self.yearlyProductID] }

    var activePlanTitle: String {
        if activeProductID == Self.yearlyProductID { return "年度订阅（¥68/年）" }
        if activeProductID == Self.monthlyProductID { return "月度订阅（¥18/月）" }
        #if DEBUG
        if debugProOverride { return "本地调试预览" }
        #endif
        return "MoonCode Pro"
    }

    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init() {
        #if DEBUG
        self.debugProOverride = UserDefaults.standard.bool(forKey: Self.debugOverrideKey)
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
                isEligibleForIntroOffer = await subscription.isEligibleForIntroOffer
            } else {
                isEligibleForIntroOffer = !hasStoreKitEntitlement
            }
        } catch {
            // 未配置 StoreKit / 离线时不阻断界面展示，允许点击购买时重试拉取。
            isEligibleForIntroOffer = !hasStoreKitEntitlement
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
            isEligibleForIntroOffer = await subscription.isEligibleForIntroOffer
        } else if hasStoreKitEntitlement {
            isEligibleForIntroOffer = false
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
            errorMessage = "当前无法获取 App Store 订阅商品。若正在本地自编译或模拟器中测试，请确认 Scheme 已关联 MoonCodePro.storekit。"
            return
        }

        do {
            let result = try await product.purchase()
            switch result {
            case let .success(verification):
                switch verification {
                case let .verified(transaction):
                    await transaction.finish()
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
