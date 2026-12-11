import SwiftUI

/// `+` 菜单打开的 Skills 浏览与搜索面板：按「项目 / 用户 / 扩展 / 内置」分组展示电脑端可用 Skills。
struct SkillsPickerSheet: View {
    let skills: [SkillInfo]
    let isLoading: Bool
    let errorMessage: String?
    let onRefresh: () async -> Void
    let onSelect: (SkillInfo) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [SkillInfo] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return skills }
        let keyword = trimmed.lowercased()
        return skills.filter {
            $0.name.lowercased().contains(keyword)
                || $0.description.lowercased().contains(keyword)
        }
    }

    private var grouped: [(sourceTitle: String, items: [SkillInfo])] {
        let sorted = filtered.sorted { lhs, rhs in
            if lhs.sourceOrder != rhs.sourceOrder { return lhs.sourceOrder < rhs.sourceOrder }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        var groups: [(String, [SkillInfo])] = []
        for skill in sorted {
            if let last = groups.last, last.0 == skill.sourceTitle {
                groups[groups.count - 1].1.append(skill)
            } else {
                groups.append((skill.sourceTitle, [skill]))
            }
        }
        return groups
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading && skills.isEmpty {
                    ProgressView("正在读取电脑端技能…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage, skills.isEmpty {
                    ContentUnavailableView {
                        Label("读取失败", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("重试") { Task { await onRefresh() } }
                            .buttonStyle(.glass)
                    }
                } else if filtered.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text(skills.isEmpty ? "当前工作区暂无可用技能" : "没有匹配的技能")
                        } icon: {
                            MoonIcon("mc-skill-bolt", size: 36)
                        }
                    } description: {
                        Text(skills.isEmpty
                             ? "在电脑端工作区或 ~/.kimi-code/skills 中配置技能后会自动同步到这里。"
                             : "试试换个关键词搜索。")
                    }
                } else {
                    List {
                        ForEach(grouped, id: \.sourceTitle) { group in
                            Section(group.sourceTitle) {
                                ForEach(group.items) { skill in
                                    Button {
                                        onSelect(skill)
                                        dismiss()
                                    } label: {
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 8) {
                                                MoonIcon("mc-skill-bolt", size: 15)
                                                    .foregroundStyle(Palette.kimi)
                                                Text("/\(skill.name)")
                                                    .font(.body.weight(.semibold))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                Spacer(minLength: 0)
                                            }
                                            if !skill.description.isEmpty {
                                                Text(skill.description)
                                                    .font(.footnote)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(2)
                                            }
                                        }
                                        .padding(.vertical, 2)
                                        .contentShape(.rect)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .refreshable { await onRefresh() }
                }
            }
            .navigationTitle("导入技能")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索技能名称或用途")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SheetCloseButton()
                }
            }
            .task {
                if skills.isEmpty {
                    await onRefresh()
                }
            }
        }
    }
}

/// 在输入框键入 `/` 时浮在 composer 上方的快捷 Skills 候选条。
struct SlashSkillSuggestionsBar: View {
    let query: String
    let skills: [SkillInfo]
    let isLoading: Bool
    let isPro: Bool
    let onUnlockPro: () -> Void
    let onSelect: (SkillInfo) -> Void

    private var matches: [SkillInfo] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let sorted = skills.sorted { lhs, rhs in
            if lhs.sourceOrder != rhs.sourceOrder { return lhs.sourceOrder < rhs.sourceOrder }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        guard !keyword.isEmpty else { return sorted }
        return sorted.filter {
            $0.name.lowercased().contains(keyword)
                || $0.description.lowercased().contains(keyword)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !isPro {
                Button(action: onUnlockPro) {
                    HStack(spacing: 10) {
                        MoonIcon("mc-skill-bolt", size: 16)
                            .foregroundStyle(Palette.kimi)
                        Text("快捷导入电脑端技能")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                        ProBadge()
                        Spacer(minLength: 4)
                        Text("去解锁")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.kimi)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            } else if isLoading && skills.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在加载可用技能…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            } else if matches.isEmpty {
                HStack(spacing: 8) {
                    MoonIcon("mc-skill-bolt", size: 14)
                        .foregroundStyle(.secondary)
                    Text(skills.isEmpty ? "当前工作区暂无技能" : "没有匹配「/\(query)」的技能")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            } else {
                ViewThatFits(in: .vertical) {
                    skillRows
                    ScrollView {
                        skillRows
                    }
                    .scrollIndicators(.visible)
                }
                .frame(maxHeight: 224)
            }
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(.rect(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .contentShape(.rect(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 16, y: 4)
    }

    private var skillRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(matches.enumerated()), id: \.element.id) { index, skill in
                Button {
                    onSelect(skill)
                } label: {
                    HStack(spacing: 10) {
                        MoonIcon("mc-skill-bolt", size: 15)
                            .foregroundStyle(Palette.kimi)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("/\(skill.name)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(skill.sourceTitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Color.primary.opacity(0.06), in: .capsule)
                            }
                            if !skill.description.isEmpty {
                                Text(skill.description)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 4)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if index + 1 < matches.count {
                    Divider().padding(.leading, 38)
                }
            }
        }
    }
}
