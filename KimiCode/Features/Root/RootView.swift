import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    private var isInMain: Bool {
        model.auth.isSignedIn || model.isDemoMode
    }

    var body: some View {
        Group {
            if isInMain {
                MainView()
                    .task { await model.bootstrap() }
            } else {
                NavigationStack {
                    WelcomeView()
                }
            }
        }
        // 在根容器显式切换，确保离开欢迎页进入主界面时立刻恢复 iPhone Duo 的右侧竖向控制区；
        // 非 Duo 设备无竖向控制区，不受影响。
        .duoVerticalToolbarEnabled(isInMain)
        .animation(.default, value: isInMain)
        .onOpenURL { url in
            model.handleDeepLink(url)
        }
        .sheet(
            item: Binding(
                get: { model.isAccountSheetPresented ? nil : model.pro.paywallPresentation },
                set: { if !model.isAccountSheetPresented { model.pro.paywallPresentation = $0 } }
            )
        ) { presentation in
            ProPaywallView(highlightedFeature: presentation.feature)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(
            isPresented: Binding(
                get: { model.isPresentingUsageFromWidget },
                set: { model.isPresentingUsageFromWidget = $0 }
            )
        ) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        PlanUsageSections(showsFallbackHeader: false)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
                .refreshable { await model.refreshUsage() }
                .background(Color(.systemGroupedBackground).ignoresSafeArea())
                .navigationTitle("套餐用量")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        SheetCloseButton()
                    }
                }
            }
            .task { await model.refreshUsage() }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
}

private extension View {
    @ViewBuilder
    func duoVerticalToolbarEnabled(_ enabled: Bool) -> some View {
        #if canImport(SwiftUI, _version: 8.1)
        if #available(iOS 27.1, *) {
            toolbarVerticalBehavior(enabled ? .automatic : .disabled)
        } else {
            self
        }
        #else
        self
        #endif
    }
}
