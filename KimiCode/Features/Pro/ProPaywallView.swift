import StoreKit
import SwiftUI

/// MoonCode Pro 付费墙：展示 4 项 Pro 权益与「首月 ¥6｜次月 ¥18｜包年 ¥68」订阅方案。
struct ProPaywallView: View {
    let highlightedFeature: ProFeature?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var selectedPlan: ProPlan = .yearly
    @State private var showsManageSubscriptions = false
    @State private var purchaseSuccessCount = 0

    private var pro: ProStore { app.pro }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    heroHeader
                    featuresCard
                    if pro.isPro {
                        activeSubscriptionCard
                    } else {
                        planSelector
                        subscribeCTA
                    }
                    footerLinks
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SheetCloseButton()
                }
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

    private var heroHeader: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Palette.kimi.opacity(0.14))
                    .frame(width: 78, height: 78)
                KimiFace(animating: true)
                    .scaleEffect(1.9)
                    .frame(width: 48, height: 32)
            }

            HStack(spacing: 8) {
                Text("Moon Code")
                    .font(.title2.weight(.black))
                Text("PRO")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Palette.kimi, in: .capsule)
            }

            Text(pro.isPro ? "你已解锁全部 Pro 效率增强功能" : "解锁语音输入、Skills、用量小组件与专属图标")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    // MARK: 权益列表

    private var featuresCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(ProFeature.allCases.enumerated()), id: \.element.id) { index, feature in
                let isHighlighted = feature == highlightedFeature
                HStack(alignment: .top, spacing: 14) {
                    MoonIcon(feature.iconName, size: 20)
                        .foregroundStyle(isHighlighted ? .white : Palette.kimi)
                        .frame(width: 38, height: 38)
                        .background(
                            isHighlighted ? Palette.kimi : Palette.kimi.opacity(0.12),
                            in: .rect(cornerRadius: 12, style: .continuous)
                        )

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(feature.title)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                            if isHighlighted && !pro.isPro {
                                Text("当前触发")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Palette.kimi)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Palette.kimi.opacity(0.12), in: .capsule)
                            }
                        }
                        Text(feature.subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
                if index + 1 < ProFeature.allCases.count {
                    Divider()
                        .padding(.leading, 52)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24, style: .continuous))
    }

    // MARK: 已订阅卡片

    private var activeSubscriptionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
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

            if let statusMessage = pro.statusMessage {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(Palette.kimi)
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

            Button {
                dismiss()
            } label: {
                Text("开始使用")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Palette.kimi, in: .capsule)
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24, style: .continuous))
    }

    // MARK: 方案选择

    private var planSelector: some View {
        VStack(spacing: 12) {
            planCard(
                plan: .yearly,
                badge: "超值推荐 · 省 68%",
                headlinePrice: yearlyPriceText,
                unit: "/ 年",
                detail: "折合 ¥5.67 / 月，比单月订阅省 ¥148"
            )
            planCard(
                plan: .monthly,
                badge: pro.isEligibleForIntroOffer ? "首月特惠" : nil,
                headlinePrice: monthlyHeadlinePrice,
                unit: "/ 月",
                detail: monthlyDetailText
            )
        }
    }

    private var yearlyPriceText: String {
        pro.yearlyProduct?.displayPrice ?? "¥68"
    }

    private var monthlyRegularPriceText: String {
        pro.monthlyProduct?.displayPrice ?? "¥18"
    }

    private var monthlyIntroPriceText: String {
        pro.monthlyProduct?.subscription?.introductoryOffer?.displayPrice ?? "¥6"
    }

    private var monthlyHeadlinePrice: String {
        pro.isEligibleForIntroOffer ? monthlyIntroPriceText : monthlyRegularPriceText
    }

    private var monthlyDetailText: String {
        if pro.isEligibleForIntroOffer {
            return "首月特惠 \(monthlyIntroPriceText)，次月起 \(monthlyRegularPriceText) / 月"
        }
        return "按月自动续费，可随时取消"
    }

    private func planCard(
        plan: ProPlan,
        badge: String?,
        headlinePrice: String,
        unit: String,
        detail: String
    ) -> some View {
        let isSelected = selectedPlan == plan
        return Button {
            withAnimation(.snappy(duration: 0.22)) {
                selectedPlan = plan
            }
        } label: {
            HStack(spacing: 14) {
                MoonIcon(isSelected ? "mc-radio-checked" : "mc-circle", size: 22)
                    .foregroundStyle(isSelected ? Palette.kimi : Color(.tertiaryLabel))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(plan.title)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                        if let badge {
                            Text(badge)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(isSelected ? .white : Palette.kimi)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(
                                    isSelected ? Palette.kimi : Palette.kimi.opacity(0.12),
                                    in: .capsule
                                )
                        }
                    }
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(headlinePrice)
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text(unit)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color(.secondarySystemGroupedBackground),
                in: .rect(cornerRadius: 22, style: .continuous)
            )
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
        .sensoryFeedback(.selection, trigger: selectedPlan)
    }

    // MARK: 订阅按钮

    private var subscribeCTA: some View {
        VStack(spacing: 10) {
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

            if let statusMessage = pro.statusMessage {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(Palette.kimi)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var ctaTitle: String {
        switch selectedPlan {
        case .yearly:
            "立即开通 · \(yearlyPriceText) / 年"
        case .monthly:
            pro.isEligibleForIntroOffer
                ? "首月 \(monthlyIntroPriceText) 立即体验"
                : "立即开通 · \(monthlyRegularPriceText) / 月"
        }
    }

    // MARK: 底部合规说明

    private var footerLinks: some View {
        VStack(spacing: 12) {
            Text("订阅费用将通过你的 Apple ID 账户收取，并在当前订阅周期结束前 24 小时内自动续费，可随时在系统「设置 → Apple 账户 → 订阅」中取消。MoonCode Pro 权益绑定 Apple ID（体验模式与登录 Kimi 账号后均可使用），仅解锁 MoonCode 客户端高级功能，不包含 Kimi 官方会员或模型额度。")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            HStack(spacing: 18) {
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
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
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
