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
    }
}

private extension View {
    @ViewBuilder
    func duoVerticalToolbarEnabled(_ enabled: Bool) -> some View {
        if #available(iOS 27.1, *) {
            toolbarVerticalBehavior(enabled ? .automatic : .disabled)
        } else {
            self
        }
    }
}
