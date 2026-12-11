import SwiftUI

/// 会话右上角工具栏中的消息队列按钮（独立圆形玻璃按钮，位于上下文环与文件按钮左侧）：
/// 仅在当前会话存在排队消息时显示，右上角带 Moon 蓝色数字角标，点开管理排队消息。
struct QueueToolbarButton: View {
    let count: Int
    let action: () -> Void

    private var badgeText: String {
        count > 99 ? "99+" : "\(count)"
    }

    var body: some View {
        Button(action: action) {
            // 不用 Label：工具栏遇到非纯图片的复合视图会改显示标题文字。
            // 保持 28×28 正方形对称边界，让独立 Liquid Glass 按钮呈现正圆、图标居中，
            // 且右上角蓝色数字角标完全落在圆形玻璃安全区内，不被裁切。
            ZStack(alignment: .topTrailing) {
                MoonIcon("mc-list-bullet", size: 19)
                    .foregroundStyle(.primary)
                    .frame(width: 24, height: 24)
                    .padding(2)

                Text(badgeText)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, count >= 10 ? 3.5 : 0)
                    .frame(minWidth: 14, minHeight: 14)
                    .background(Palette.kimi, in: .capsule)
            }
            .contentShape(.rect)
        }
        .accessibilityLabel("排队中的消息，共 \(count) 条")
    }
}

/// 排队消息列表面板：展示电脑端 Kimi Code 队列中的消息，支持「立即发送」。
struct MessageQueueSheet: View {
    let chat: ChatModel

    @Environment(\.dismiss) private var dismiss
    @State private var sendingIDs: Set<String> = []

    var body: some View {
        NavigationStack {
            Group {
                if chat.queuedPrompts.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text("暂无排队消息")
                        } icon: {
                            MoonIcon("mc-list-bullet", size: 32)
                        }
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(chat.queuedPrompts) { item in
                                QueuedPromptCard(
                                    item: item,
                                    isSendingNow: sendingIDs.contains(item.id),
                                    onSendNow: { sendImmediately(item.id) }
                                )
                            }

                            Text("由于 Kimi Code 服务端暂未开放相关接口，已发送的队列消息不支持调整顺序、删除与编辑，仅支持立即发送。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                                .padding(.top, 4)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    .refreshable {
                        await chat.refreshQueue()
                    }
                    .background(Color(.systemGroupedBackground))
                }
            }
            .navigationTitle("排队中的消息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SheetCloseButton()
                }
            }
            .task {
                await chat.refreshQueue()
            }
            .onChange(of: chat.queuedPrompts.isEmpty) { _, isEmpty in
                if isEmpty {
                    dismiss()
                }
            }
        }
    }

    private func sendImmediately(_ id: String) {
        guard !sendingIDs.contains(id) else { return }
        sendingIDs.insert(id)
        Task { @MainActor in
            await chat.sendQueuedPromptImmediately(id)
            sendingIDs.remove(id)
            if chat.queuedPrompts.isEmpty {
                dismiss()
            }
        }
    }
}

private struct QueuedPromptCard: View {
    let item: QueuedPrompt
    let isSendingNow: Bool
    let onSendNow: () -> Void

    private var trimmedText: String {
        item.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasMetadata: Bool {
        item.skillName != nil || item.attachmentCount > 0
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                if !trimmedText.isEmpty {
                    Text(trimmedText)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)

                    if hasMetadata {
                        metadataRow
                    }
                } else if item.skillName != nil {
                    metadataRow
                } else {
                    Text(item.displaySummary)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    if item.attachmentCount > 0 {
                        metadataRow
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onSendNow) {
                Group {
                    if isSendingNow || item.isPending {
                        ProgressView()
                            .controlSize(.small)
                            .tint(Palette.kimi)
                    } else {
                        Text("立即发送")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.kimi)
                    }
                }
                .padding(.vertical, 6)
                .padding(.leading, 8)
                .contentShape(.rect)
                .fixedSize()
            }
            .buttonStyle(.plain)
            .disabled(isSendingNow || item.isPending)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18, style: .continuous))
    }

    private var metadataRow: some View {
        HStack(spacing: 6) {
            if let skillName = item.skillName {
                HStack(spacing: 4) {
                    MoonIcon("mc-skill-bolt", size: 11)
                    Text("/\(skillName)")
                        .lineLimit(1)
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Palette.kimi)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Palette.kimi.opacity(0.12), in: .capsule)
            }
            if item.attachmentCount > 0 {
                HStack(spacing: 4) {
                    MoonIcon("mc-file-preview", size: 11)
                    Text("\(item.attachmentCount) 个附件")
                        .lineLimit(1)
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color(.tertiarySystemFill), in: .capsule)
            }
        }
    }
}
