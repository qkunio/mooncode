import StoreKit
import SwiftUI

/// MoonCode Pro 付费墙。
///
/// 页面只回答三个问题，每个都不需要读第二遍：
/// 1. 能拿到什么 → 顶部一行标题 + 四张功能剧照（横向分页，看得见界面本身）
/// 2. 要花多少钱 → 两张并排方案卡，统一折算成「每月多少钱」直接对比
/// 3. 点下去会发生什么 → 吸底按钮写明本次扣费金额，下面一行说明续费与取消方式
struct ProPaywallView: View {
    let highlightedFeature: ProFeature?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedPlan: ProPlan = .yearly
    @State private var currentFeature: ProFeature?
    @State private var isUserScrolling = false
    @State private var showsTerms = false
    @State private var showsManageSubscriptions = false
    @State private var purchaseSuccessCount = 0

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
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    featureShowcase
                        .padding(.top, 22)
                    if pro.isPro {
                        activeSubscriptionCard
                            .padding(.horizontal, 20)
                            .padding(.top, 26)
                    } else {
                        planPicker
                            .padding(.top, 26)
                    }
                    termsDisclosure
                }
                .padding(.bottom, 20)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SheetCloseButton()
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomBar
            }
            .task {
                await pro.loadProducts()
                await pro.refreshEntitlements()
            }
            .onChange(of: pro.hasStoreKitEntitlement) { oldValue, newValue in
                if !oldValue && newValue {
                    purchaseSuccessCount += 1
                }
            }
            .sensoryFeedback(.success, trigger: purchaseSuccessCount)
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

    // MARK: 头部

    private var hero: some View {
        VStack(spacing: 5) {
            HStack(spacing: 11) {
                KimiFace(animating: true)
                    .scaleEffect(1.5)
                    .frame(width: 36, height: 24)
                    .background {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [Palette.kimi.opacity(0.24), Palette.kimi.opacity(0)],
                                    center: .center,
                                    startRadius: 2,
                                    endRadius: 34
                                )
                            )
                            .frame(width: 68, height: 68)
                    }

                Text("MoonCode \(Text("Pro").foregroundStyle(Palette.kimi))")
                    .font(.system(size: 27, weight: .bold))
                    .tracking(-0.4)
            }

            Text(pro.isPro ? "全部权益已解锁" : "四项增强能力，一次订阅全部解锁")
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
                    ForEach(orderedFeatures) { feature in
                        ProFeatureVignette(
                            feature: feature,
                            isHighlighted: feature == highlightedFeature && !pro.isPro
                        )
                        .containerRelativeFrame(.horizontal) { length, _ in length - 52 }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $currentFeature)
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .onScrollPhaseChange { _, phase in
                isUserScrolling = phase == .interacting || phase == .decelerating
            }
            .task {
                currentFeature = orderedFeatures.first
                guard !reduceMotion else { return }
                while !Task.isCancelled {
                    do {
                        try await Task.sleep(for: .seconds(5))
                    } catch {
                        return
                    }
                    guard !isUserScrolling, let current = currentFeature else { continue }
                    let index = orderedFeatures.firstIndex(of: current) ?? 0
                    withAnimation(.snappy) {
                        currentFeature = orderedFeatures[(index + 1) % orderedFeatures.count]
                    }
                }
            }

            HStack(spacing: 6) {
                ForEach(orderedFeatures) { feature in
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
                    Text(info.perMonth)
                        .font(.system(size: 27, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("/月")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                }

                Text(info.caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
        .accessibilityLabel("\(plan.title)，每月 \(info.perMonth)，\(info.caption)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private struct PlanDisplay {
        let badge: String?
        let perMonth: String
        let caption: String
    }

    /// 两张卡都折算成「每月多少钱」做主数字，横向一比就知道该选哪个。
    private func planDisplay(_ plan: ProPlan) -> PlanDisplay {
        switch plan {
        case .yearly:
            return PlanDisplay(
                badge: yearlySavingsText,
                perMonth: yearlyPerMonthText,
                caption: "按年支付 \(pro.yearlyProduct?.displayPrice ?? "¥68")"
            )
        case .monthly:
            return PlanDisplay(
                badge: pro.isEligibleForIntroOffer ? "首月 \(monthlyIntroPriceText)" : nil,
                perMonth: pro.monthlyProduct?.displayPrice ?? "¥18",
                caption: pro.isEligibleForIntroOffer ? "首月特惠，次月起按月续费" : "按月自动续费"
            )
        }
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

    // MARK: 已订阅卡片

    private var activeSubscriptionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                MoonIcon("mc-check-circle", size: 22)
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("MoonCode Pro 已生效")
                        .font(.headline)
                    Text(pro.activePlanTitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            if let expiration = pro.expirationDate {
                Text("当前周期有效期至 \(expiration.formatted(date: .abbreviated, time: .shortened))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if pro.hasStoreKitEntitlement {
                Button {
                    showsManageSubscriptions = true
                } label: {
                    Text("管理订阅")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .buttonStyle(.glass)
            }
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
            if let statusMessage = pro.statusMessage {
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

                Text("自动续费，可随时在「设置 → Apple 账户 → 订阅」取消")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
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

    /// 按钮上直接写清「这次会扣多少」，不必回看方案卡。
    private var ctaTitle: String {
        switch selectedPlan {
        case .yearly:
            "开通 Pro · \(pro.yearlyProduct?.displayPrice ?? "¥68") / 年"
        case .monthly:
            pro.isEligibleForIntroOffer
                ? "开通 Pro · 首月 \(monthlyIntroPriceText)"
                : "开通 Pro · \(pro.monthlyProduct?.displayPrice ?? "¥18") / 月"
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
