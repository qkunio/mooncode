import SwiftUI
import UIKit

/// MoonCode 可选桌面图标定义（默认 + Pro 专属图标）。
enum MoonAppIcon: String, CaseIterable, Identifiable, Sendable {
    case `default` = "Default"
    case kimiGirl = "AppIconKimiGirl"
    case kimiGirlBlue = "AppIconKimiGirlBlue"
    case kimiGirlClassic = "AppIconKimiGirlClassic"

    var id: String { rawValue }

    /// 传给 `UIApplication.shared.setAlternateIconName(_:)` 的名字；`nil` 表示恢复默认图标。
    var alternateIconName: String? {
        self == .default ? nil : rawValue
    }

    var previewAssetName: String {
        "AppIconPreview-\(rawValue)"
    }

    var title: String {
        switch self {
        case .default: "经典月蓝"
        case .kimiGirl: "Kimi娘"
        case .kimiGirlBlue: "Kimi娘"
        case .kimiGirlClassic: "Kimi娘"
        }
    }

    var subtitle: String {
        switch self {
        case .default: "默认配色"
        case .kimiGirl: "黑色背景"
        case .kimiGirlBlue: "蓝色背景"
        case .kimiGirlClassic: "经典形象"
        }
    }

    var requiresPro: Bool { self != .default }

    @MainActor
    static var current: MoonAppIcon {
        guard let name = UIApplication.shared.alternateIconName,
              let icon = MoonAppIcon(rawValue: name) else {
            return .default
        }
        return icon
    }
}

/// 个人面板 → App 图标选择页：支持实时预览浅/深色外观并一键更换主屏图标。
struct AppIconPickerView: View {
    @Environment(AppModel.self) private var app
    @State private var currentIcon: MoonAppIcon = .current
    @State private var isUpdating = false
    @State private var errorMessage: String?
    @State private var selectionCount = 0

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !app.pro.isPro {
                    proBanner
                }

                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(MoonAppIcon.allCases) { icon in
                        iconCard(icon)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("App 图标")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            currentIcon = .current
        }
        .sensoryFeedback(.selection, trigger: selectionCount)
        .alert(
            "更换图标失败",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var proBanner: some View {
        Button {
            app.pro.presentPaywall(for: .appIcons)
        } label: {
            HStack(spacing: 12) {
                MoonIcon("mc-lock", size: 18)
                    .foregroundStyle(Palette.kimi)
                VStack(alignment: .leading, spacing: 2) {
                    Text("升级 MoonCode Pro 解锁专属图标")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("首月 ¥6 起 · 随时切换")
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

    private func iconCard(_ icon: MoonAppIcon) -> some View {
        let isSelected = currentIcon == icon
        let isLocked = icon.requiresPro && !app.pro.isPro

        return Button {
            select(icon)
        } label: {
            VStack(spacing: 12) {
                ZStack(alignment: .topTrailing) {
                    Image(icon.previewAssetName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 78, height: 78)
                        .clipShape(.rect(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                        }
                        .shadow(color: .black.opacity(0.08), radius: 8, y: 4)

                    if isLocked {
                        ProBadge()
                            .offset(x: 8, y: -6)
                    } else if isSelected {
                        MoonIcon("mc-check-circle", size: 22)
                            .foregroundStyle(Palette.kimi)
                            .background(Color(.secondarySystemGroupedBackground), in: .circle)
                            .offset(x: 6, y: -6)
                    }
                }
                .padding(.top, 6)

                VStack(spacing: 2) {
                    Text(icon.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(icon.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(isSelected ? Palette.kimi : Color.clear, lineWidth: 2)
            }
            .contentShape(.rect(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isUpdating)
        .accessibilityLabel("\(icon.title)，\(icon.subtitle)\(isSelected ? "，当前使用" : "")\(isLocked ? "，需要 Pro" : "")")
    }

    private func select(_ icon: MoonAppIcon) {
        if icon.requiresPro, !app.pro.requirePro(for: .appIcons) {
            return
        }
        guard icon != currentIcon else { return }
        guard UIApplication.shared.supportsAlternateIcons else {
            errorMessage = "当前设备不支持更换桌面图标。"
            return
        }
        isUpdating = true
        Task {
            defer { isUpdating = false }
            do {
                try await UIApplication.shared.setAlternateIconName(icon.alternateIconName)
                currentIcon = icon
                selectionCount += 1
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
