import StoreKit
import SwiftUI

/// MoonCode Pro 付费墙。
///
/// 页面只回答三个问题，每个都不需要读第二遍：
/// 1. 能拿到什么 → 顶部一行标题 + 功能剧照（横向分页，看得见界面本身）
/// 2. 要花多少钱 → 两张并排方案卡，主视觉突出实际周期计费金额，折算月价与首月优惠居次要副说明
/// 3. 点下去会发生什么 → 吸底按钮写明对应周期的计费金额，下面说明续费、首月优惠与取消方式
struct ProPaywallView: View {
    let highlightedFeature: ProFeature?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private enum RevealPhase {
        case idle
        case blankCenter
        case coalescing
        case celebrating
        case lifting
        case revealed
    }

    @AppStorage("kimi.pro.hasPlayedProReveal") private var hasPlayedProReveal = false
    @State private var selectedPlan: ProPlan = .yearly
    @State private var currentFeature: ProFeature?
    @State private var isUserScrolling = false
    @State private var showsTerms = false
    @State private var showsManageSubscriptions = false
    @State private var purchaseSuccessCount = 0
    @State private var revealPhase: RevealPhase = .idle
    @State private var coalesceTrigger = 0
    @State private var confettiBursts = 0
    @State private var showsConfetti = false
    @State private var revealTask: Task<Void, Never>?
    @State private var confettiCleanupTask: Task<Void, Never>?

    private var pendingInitialReveal: Bool {
        pro.isPro && !hasPlayedProReveal && revealPhase == .idle
    }

    private var isHeroCentered: Bool {
        pendingInitialReveal || revealPhase == .blankCenter || revealPhase == .coalescing || revealPhase == .celebrating
    }

    private var showsProSlot: Bool {
        !(pendingInitialReveal || revealPhase == .blankCenter)
    }

    private var isCapsuleRevealed: Bool {
        !(pendingInitialReveal || revealPhase == .blankCenter || revealPhase == .coalescing)
    }

    private var showsProDetails: Bool {
        guard pro.isPro else { return true }
        if pendingInitialReveal { return false }
        switch revealPhase {
        case .idle, .revealed: return true
        case .blankCenter, .coalescing, .celebrating, .lifting: return false
        }
    }

    private var pro: ProStore { app.pro }

    /// 被触发的那项功能排在第一位，打开付费墙时第一眼就是它，无需滚动定位。
    private var orderedFeatures: [ProFeature] {
        guard let highlightedFeature else { return ProFeature.allCases }
        return [highlightedFeature] + ProFeature.allCases.filter { $0 != highlightedFeature }
    }

    private var activeFeature: ProFeature {
        currentFeature ?? orderedFeatures[0]
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear
                                .frame(height: 0)
                                .id("proTopAnchor")

                            if pro.isPro {
                                ProBrandHero(
                                    showsProSlot: showsProSlot,
                                    isCapsuleRevealed: isCapsuleRevealed,
                                    coalesceTrigger: coalesceTrigger,
                                    onCoalesced: handleCapsuleCoalesced
                                )
                                .offset(y: isHeroCentered ? centerOffset(in: geo.size) : 0)
                                .zIndex(2)

                                Text("全部增强能力已解锁")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 5)
                                    .opacity(showsProDetails ? 1 : 0)

                                featureShowcase
                                    .padding(.top, 22)
                                    .opacity(showsProDetails ? 1 : 0)

                                activeSubscriptionCard
                                    .padding(.horizontal, 20)
                                    .padding(.top, 22)
                                    .opacity(showsProDetails ? 1 : 0)

                                termsDisclosure
                                    .opacity(showsProDetails ? 1 : 0)
                            } else {
                                hero
                                featureShowcase
                                    .padding(.top, 22)
                                planPicker
                                    .padding(.top, 26)
                                termsDisclosure
                            }
                        }
                        .padding(.bottom, 20)
                    }
                    .scrollDisabled(pro.isPro && !showsProDetails)
                    .onChange(of: revealPhase) { _, phase in
                        if phase == .blankCenter {
                            scrollProxy.scrollTo("proTopAnchor", anchor: .top)
                        }
                    }
                }
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(.visible, for: .navigationBar)
            .toolbar {
                if showsProDetails {
                    ToolbarItem(placement: .cancellationAction) {
                        SheetCloseButton()
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomBar
                    .opacity(showsProDetails ? 1 : 0)
                    .allowsHitTesting(showsProDetails)
            }
            .overlay {
                if showsConfetti {
                    ConfettiBurst()
                        .id(confettiBursts)
                }
            }
            .onAppear {
                startRevealIfNeeded()
            }
            .onDisappear {
                revealTask?.cancel()
                confettiCleanupTask?.cancel()
            }
            .task {
                await pro.loadProducts()
                await pro.refreshEntitlements()
            }
            .onChange(of: pro.isPro) { oldValue, newValue in
                if !oldValue && newValue {
                    startRevealIfNeeded()
                }
            }
            .onChange(of: pro.hasStoreKitEntitlement) { oldValue, newValue in
                if !oldValue && newValue {
                    purchaseSuccessCount += 1
                }
            }
            .sensoryFeedback(.success, trigger: purchaseSuccessCount)
            .sensoryFeedback(.success, trigger: confettiBursts)
            .manageSubscriptionsSheet(isPresented: $showsManageSubscriptions, subscriptionGroupID: ProStore.subscriptionGroupID)
            .alert(
                "订阅提示",
                isPresented: Binding(
                    get: { pro.errorMessage != nil },
                    set: { if !$0 { pro.errorMessage = nil } }
                )
            ) {
                Button("好", role: .cancel) {}
            } message: {
                Text(pro.errorMessage ?? "")
            }
        }
    }

    private func centerOffset(in viewport: CGSize) -> CGFloat {
        max(120, viewport.height * 0.46)
    }

    private func startRevealIfNeeded() {
        guard pro.isPro, !hasPlayedProReveal else { return }
        hasPlayedProReveal = true
        revealPhase = .blankCenter

        revealTask?.cancel()
        revealTask = Task {
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.45)) {
                revealPhase = .coalescing
            }
            coalesceTrigger += 1
        }
    }

    private func handleCapsuleCoalesced() {
        guard revealPhase == .coalescing else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            revealPhase = .celebrating
        }

        if !reduceMotion {
            confettiBursts += 1
            showsConfetti = true
            confettiCleanupTask?.cancel()
            confettiCleanupTask = Task {
                try? await Task.sleep(for: .seconds(ConfettiBurst.duration))
                guard !Task.isCancelled else { return }
                showsConfetti = false
            }
        }

        revealTask?.cancel()
        revealTask = Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 320 : 620))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.62)) {
                revealPhase = .lifting
            }
            try? await Task.sleep(for: .milliseconds(340))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.45)) {
                revealPhase = .revealed
            }
        }
    }

    // MARK: 头部

    private var hero: some View {
        VStack(spacing: 5) {
            HStack(spacing: 11) {
                KimiFace(animating: true)
                    .scaleEffect(1.5)
                    .frame(width: 36, height: 24)

                Text("MoonCode \(Text("Pro").foregroundStyle(Palette.kimi))")
                    .font(.system(size: 27, weight: .bold))
                    .tracking(-0.4)
            }

            Text(pro.isPro ? "全部增强能力已解锁" : "全部增强能力，一次订阅即可解锁")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
    }

    // MARK: 权益剧照

    private var featureShowcase: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(orderedFeatures, id: \.self) { feature in
                        ProFeatureVignette(
                            feature: feature,
                            isHighlighted: feature == highlightedFeature && !pro.isPro
                        )
                        .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $currentFeature, anchor: .center)
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 28, for: .scrollContent)
            .onScrollPhaseChange { _, phase in
                isUserScrolling = phase == .interacting || phase == .decelerating
            }
            .task(id: activeFeature) {
                guard !reduceMotion else { return }
                while !Task.isCancelled {
                    do {
                        try await Task.sleep(for: .seconds(5))
                    } catch {
                        return
                    }
                    guard !isUserScrolling else { continue }
                    let index = orderedFeatures.firstIndex(of: activeFeature) ?? 0
                    withAnimation(.snappy) {
                        currentFeature = orderedFeatures[(index + 1) % orderedFeatures.count]
                    }
                    return
                }
            }

            HStack(spacing: 6) {
                ForEach(orderedFeatures, id: \.self) { feature in
                    Capsule()
                        .fill(feature == activeFeature ? Palette.kimi : Color.primary.opacity(0.16))
                        .frame(width: feature == activeFeature ? 18 : 6, height: 6)
                        .animation(.snappy(duration: 0.25), value: activeFeature)
                }
            }
            .accessibilityHidden(true)
        }
    }

    // MARK: 方案对比

    private var planPicker: some View {
        HStack(spacing: 12) {
            planTile(.yearly)
            planTile(.monthly)
        }
        .padding(.horizontal, 20)
        .sensoryFeedback(.selection, trigger: selectedPlan)
    }

    private func planTile(_ plan: ProPlan) -> some View {
        let isSelected = selectedPlan == plan
        let info = planDisplay(plan)

        return Button {
            withAnimation(.snappy(duration: 0.22)) {
                selectedPlan = plan
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                Text(info.badge ?? " ")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isSelected ? .white : Palette.kimi)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        isSelected ? Palette.kimi : Palette.kimi.opacity(0.12),
                        in: .capsule
                    )
                    .opacity(info.badge == nil ? 0 : 1)
                    .frame(height: 20, alignment: .leading)

                Text(plan.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(info.price)
                        .font(.system(size: 27, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text(info.unit)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)

                Text(info.caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
                    .lineLimit(2, reservesSpace: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(15)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Palette.kimi.opacity(isSelected ? 0.10 : 0))
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(
                        isSelected ? Palette.kimi : Color.primary.opacity(0.06),
                        lineWidth: isSelected ? 2 : 1
                    )
            }
            .contentShape(.rect(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(plan.title)，\(info.price)\(info.unit)，\(info.caption)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private struct PlanDisplay {
        let badge: String?
        let price: String
        let unit: String
        let caption: String
    }

    /// 两张方案卡均将实际周期计费金额作为主视觉（Guideline 3.1.2(c)），
    /// 折算月价与首月优惠统一置于次要副说明中。
    private func planDisplay(_ plan: ProPlan) -> PlanDisplay {
        switch plan {
        case .yearly:
            let yearlyPrice = pro.yearlyProduct?.displayPrice ?? ProPlan.yearly.fallbackPriceText
            return PlanDisplay(
                badge: yearlySavingsText,
                price: yearlyPrice,
                unit: "/年",
                caption: "按年自动续费\n折合 \(yearlyPerMonthText)/月"
            )
        case .monthly:
            let regularPrice = pro.monthlyProduct?.displayPrice ?? ProPlan.monthly.fallbackPriceText
            if hasMonthlyIntroOffer {
                return PlanDisplay(
                    badge: "首月特惠",
                    price: regularPrice,
                    unit: "/月",
                    caption: "首月优惠 \(monthlyIntroPriceText)\n次月起 \(regularPrice)/月"
                )
            }
            return PlanDisplay(
                badge: nil,
                price: regularPrice,
                unit: "/月",
                caption: "按月自动续费\n随时可取消"
            )
        }
    }

    private var hasMonthlyIntroOffer: Bool {
        guard pro.isEligibleForIntroOffer else { return false }
        if let monthly = pro.monthlyProduct {
            return monthly.subscription?.introductoryOffer != nil
        }
        return true
    }

    /// 商品没加载出来时退回 StoreKit 配置里的价格，两处数字始终由同一套算法得出。
    private var yearlyPerMonthText: String {
        let price = pro.yearlyProduct?.price ?? Decimal(68)
        let style = pro.yearlyProduct?.priceFormatStyle ?? Decimal.FormatStyle.Currency(code: "CNY")
        return (price / Decimal(12)).formatted(style.precision(.fractionLength(0...2)))
    }

    private var yearlySavingsText: String? {
        let yearly = pro.yearlyProduct?.price ?? Decimal(68)
        let monthly = pro.monthlyProduct?.price ?? Decimal(18)
        guard monthly > 0 else { return nil }
        let ratio = NSDecimalNumber(decimal: Decimal(1) - (yearly / Decimal(12)) / monthly).doubleValue
        guard ratio > 0.005 else { return nil }
        return "省 \(ratio.formatted(.percent.precision(.fractionLength(0))))"
    }

    private var monthlyIntroPriceText: String {
        pro.monthlyProduct?.subscription?.introductoryOffer?.displayPrice ?? "¥6"
    }

    // MARK: 管理订阅卡片

    private var activeSubscriptionCard: some View {
        let activeHeadline = pro.activePlanTitle.hasSuffix("）")
            ? "\(pro.activePlanTitle)已生效"
            : "\(pro.activePlanTitle) 已生效"

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(activeHeadline)
                    .font(.headline)
                    .foregroundStyle(.primary)

                if let expiration = pro.expirationDate {
                    Text("有效期至 \(expiration.formatted(date: .abbreviated, time: .shortened))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("全部 Pro 权益当前可用")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                if pro.hasStoreKitEntitlement {
                    showsManageSubscriptions = true
                } else {
                    #if DEBUG
                    pro.statusMessage = "当前为本地调试预览，无真实 App Store 订阅可管理"
                    #else
                    pro.statusMessage = "当前未检测到可管理的 App Store 订阅，请稍后重试。"
                    #endif
                }
            } label: {
                Text("管理订阅")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.primary.opacity(0.06), in: .capsule)
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        }
    }

    // MARK: 订阅须知（默认收起）

    private var termsDisclosure: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    showsTerms.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    MoonIcon("mc-info-circle", size: 13)
                    Text("订阅须知")
                    Spacer(minLength: 0)
                    MoonIcon("mc-chevron-down", size: 11)
                        .rotationEffect(.degrees(showsTerms ? 180 : 0))
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(minHeight: 30)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if showsTerms {
                Text("订阅费用通过你的 Apple ID 收取，并在当前周期结束前 24 小时内自动续费。MoonCode Pro 权益绑定 Apple ID（体验模式与登录 Kimi 账号后均可使用），仅解锁 MoonCode 客户端高级功能，不包含 Kimi 官方会员或模型额度。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    // MARK: 吸底操作区

    private var bottomBar: some View {
        VStack(spacing: 10) {
            if let statusMessage = pro.statusMessage, !(pro.isPro && revealPhase != .idle) {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(Palette.kimi)
                    .multilineTextAlignment(.center)
            }

            if pro.isPro {
                Button {
                    dismiss()
                } label: {
                    Text("开始使用")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Palette.kimi, in: .capsule)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    Task { await pro.purchase(selectedPlan) }
                } label: {
                    HStack(spacing: 8) {
                        if pro.isPurchasing {
                            ProgressView()
                                .tint(.white)
                        }
                        Text(ctaTitle)
                            .font(.body.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Palette.kimi, in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(pro.isPurchasing || pro.isRestoring)

                Text(billingDisclosure)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 14) {
                Button {
                    Task { await pro.restore() }
                } label: {
                    if pro.isRestoring {
                        ProgressView().controlSize(.mini)
                    } else {
                        Text("恢复购买")
                    }
                }
                .disabled(pro.isRestoring || pro.isPurchasing)

                Text("·").foregroundStyle(.tertiary)

                Button("使用条款") {
                    openURL(ProStore.termsURL)
                }

                Text("·").foregroundStyle(.tertiary)

                Button("隐私政策") {
                    openURL(ProStore.privacyURL)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .background(.bar)
    }

    /// 按钮上始终清晰写明标准周期计费金额，避免首月特惠价喧宾夺主。
    private var ctaTitle: String {
        switch selectedPlan {
        case .yearly:
            "开通 Pro · \(pro.yearlyProduct?.displayPrice ?? ProPlan.yearly.fallbackPriceText) / 年"
        case .monthly:
            "开通 Pro · \(pro.monthlyProduct?.displayPrice ?? ProPlan.monthly.fallbackPriceText) / 月"
        }
    }

    private var billingDisclosure: String {
        switch selectedPlan {
        case .yearly:
            let price = pro.yearlyProduct?.displayPrice ?? ProPlan.yearly.fallbackPriceText
            return "按 \(price)/年自动续费，可随时在「设置 → Apple 账户 → 订阅」取消"
        case .monthly:
            let price = pro.monthlyProduct?.displayPrice ?? ProPlan.monthly.fallbackPriceText
            if hasMonthlyIntroOffer {
                return "首月优惠 \(monthlyIntroPriceText)，次月起按 \(price)/月自动续费，可随时取消"
            }
            return "按 \(price)/月自动续费，可随时在「设置 → Apple 账户 → 订阅」取消"
        }
    }
}

/// 紧凑的 Pro 角标胶囊，供入口卡片和菜单项复用。
struct ProBadge: View {
    var body: some View {
        Text("PRO")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Palette.kimi, in: .capsule)
    }
}
