import SwiftUI

/// 付费墙里的单个权益「剧照」：上半部是等比缩小的真实界面样张，下半部是一句话说明。
///
/// 各个页面高度完全一致（副标题固定预留两行），因此可以横向分页而不出现错位。
struct ProFeatureVignette: View {
    let feature: ProFeature
    var isHighlighted = false

    var body: some View {
        VStack(alignment: .center, spacing: 0) {
            stage
                .frame(maxWidth: .infinity)
                .frame(height: 150)

            VStack(alignment: .center, spacing: 5) {
                HStack(spacing: 7) {
                    Text(feature.title)
                        .font(.headline)
                    if isHighlighted {
                        Text("你刚用到的功能")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Palette.kimi)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Palette.kimi.opacity(0.12), in: .capsule)
                    }
                }
                Text(feature.subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 20)
            .padding(.vertical, 17)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .background {
            Color(.secondarySystemGroupedBackground)
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: Palette.kimi.opacity(0.15), location: 0.0),
                            .init(color: Palette.kimi.opacity(0.07), location: 0.48),
                            .init(color: Palette.kimi.opacity(0.02), location: 0.68),
                            .init(color: Palette.kimi.opacity(0.0), location: 0.85),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
        }
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var stage: some View {
        switch feature {
        case .steerAndQueue: SteerQueueVignette()
        case .voiceInput: VoiceVignette()
        case .skills: SkillsVignette()
        case .usageWidget: WidgetVignette()
        case .appIcons: IconsVignette()
        }
    }
}

// MARK: - 消息排队与插话：运行中排队依次执行或直接插话

private struct SteerQueueVignette: View {
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                Circle()
                    .fill(Palette.kimi)
                    .frame(width: 7, height: 7)
                Text("Agent 运行中…")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Text("排队")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text("2")
                        .font(.system(size: 10, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(width: 16, height: 16)
                        .background(Palette.kimi, in: .circle)
                }
            }
            .padding(.horizontal, 13)
            .frame(height: 32)
            .background(Color(.secondarySystemGroupedBackground), in: .capsule)
            .overlay {
                Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("排队")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: .capsule)
                    Text("补齐单测并提交")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    MoonIcon("mc-clock", size: 12)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .frame(height: 34)

                Divider().padding(.leading, 12)

                HStack(spacing: 8) {
                    Text("插话")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.kimi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Palette.kimi.opacity(0.12), in: .capsule)
                    Text("先改登录态校验")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    MoonIcon("mc-arrow-up", size: 12)
                        .foregroundStyle(Palette.kimi)
                }
                .padding(.horizontal, 12)
                .frame(height: 34)
            }
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        }
        .frame(width: 246)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 语音输入：按住说话，逐字转成文字

private struct VoiceVignette: View {
    private let phrase = "把登录接口加上限流"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let elapsed = timeline.date.timeIntervalSinceReferenceDate + 1.4
            let phase = elapsed.truncatingRemainder(dividingBy: 4.8) / 4.8
            let shown = reduceMotion ? phrase.count : max(1, Int(Double(phrase.count) * min(1, phase / 0.5)))

            VStack(spacing: 9) {
                // 垫一层不可见的完整句子，气泡宽度恒定，逐字出现时不会抖动。
                ZStack(alignment: .leading) {
                    Text(phrase)
                        .opacity(0)
                    Text(String(phrase.prefix(shown)))
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(Palette.kimi, in: .rect(cornerRadius: 20, style: .continuous))

                Text("松手 发送")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.58))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                LinearGradient(
                    colors: [Color.black.opacity(0.62), Color.black.opacity(0.76)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: .rect(cornerRadius: 24, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
        }
    }
}

// MARK: - Skills：输入 / 即可调出电脑端 Skills

private struct SkillsVignette: View {
    private let rows: [(name: String, source: String)] = [
        ("code-review", "项目"),
        ("refactor", "用户"),
    ]

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Text("/")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.kimi)
                Text("调用技能")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(Color(.secondarySystemGroupedBackground), in: .capsule)
            .overlay {
                Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    HStack(spacing: 9) {
                        MoonIcon("mc-skill-bolt", size: 13)
                            .foregroundStyle(Palette.kimi)
                        Text("/\(row.name)")
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.primary)
                        Spacer(minLength: 6)
                        Text(row.source)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color.primary.opacity(0.06), in: .capsule)
                    }
                    .padding(.horizontal, 13)
                    .frame(height: 34)
                    if index + 1 < rows.count {
                        Divider().padding(.leading, 34)
                    }
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        }
        .frame(width: 246)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 用量小组件：主屏直看剩余额度

private struct WidgetVignette: View {
    private let snapshot = WidgetUsageSnapshot.preview

    var body: some View {
        let primary = snapshot.items.first
        let remaining = primary?.clampedRemainingRatio ?? 0.78

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                KimiFace(animating: false)
                    .scaleEffect(0.72)
                    .frame(width: 18, height: 12)
                Spacer(minLength: 0)
                Text(primary?.title ?? "5 小时")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("剩余")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(remaining.formatted(.percent.precision(.fractionLength(0))))
                        .font(.title.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.kimi)
                }
                Spacer(minLength: 0)
                ContextRingGauge(ratio: remaining, lineWidth: 5)
                    .frame(width: 34, height: 34)
            }

            if let reset = primary?.resetCaption() {
                Text(reset)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(15)
        .frame(width: 150, height: 150)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        .scaleEffect(0.80)
        .frame(width: 120, height: 120)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - App 图标：专属个性图标随心切换

private struct IconsVignette: View {
    private let icons: [MoonAppIcon] = [.default, .kimiGirl, .kimiGirlBlue, .kimiGirlClassic]
    private let picked: MoonAppIcon = .kimiGirlClassic

    var body: some View {
        HStack(spacing: 11) {
            ForEach(icons) { icon in
                Image(icon.previewAssetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 62, height: 62)
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(
                                icon == picked ? Palette.kimi : Color.primary.opacity(0.08),
                                lineWidth: icon == picked ? 2 : 1
                            )
                    }
                    .shadow(color: .black.opacity(0.10), radius: 8, y: 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
