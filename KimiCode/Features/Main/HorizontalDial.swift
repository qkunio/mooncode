import SwiftUI

/// 横向选择滑动圈（无内嵌 ScrollView，不产生任何纵向滑动）。
///
/// 通过实测每个选项的真实宽度计算中心坐标，保证任意字长（如 `K3` 与 `K2.7 Code Highspeed`）
/// 都与中央指针精确居中对齐；不做文字外框，仅以中央高亮字重、两侧连续透视缩淡和底部精细刻度尺表达层级。
struct HorizontalDial<ID: Hashable & Sendable>: View {
    struct Option: Identifiable, Equatable, Sendable {
        let id: ID
        let title: String
    }

    let label: String
    let options: [Option]
    let selection: ID?
    /// 只读占位文字（例如模型不支持思考或恒定开启时）。
    var emptyLabel: String? = nil
    let onCommit: (ID) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedIndex = 0
    @State private var lastCommittedID: ID?
    @State private var itemWidths: [ID: CGFloat] = [:]
    @GestureState(resetTransaction: Transaction(animation: HorizontalDial.snapAnimation))
    private var dragTranslation: CGFloat = 0

    private static var cardHeight: CGFloat { 74 }
    private static var itemSpacing: CGFloat { 26 }
    private static var snapAnimation: Animation { .spring(duration: 0.34, bounce: 0.12) }
    nonisolated private static var dialCoordinateSpace: String { "HorizontalDialSpace" }

    init(
        label: String,
        options: [Option],
        selection: ID?,
        emptyLabel: String? = nil,
        onCommit: @escaping (ID) -> Void
    ) {
        self.label = label
        self.options = options
        self.selection = selection
        self.emptyLabel = emptyLabel
        self.onCommit = onCommit
        let initialIndex = selection.flatMap { id in options.firstIndex { $0.id == id } } ?? 0
        _selectedIndex = State(initialValue: initialIndex)
        _lastCommittedID = State(initialValue: options.indices.contains(initialIndex) ? options[initialIndex].id : nil)
    }

    private var isInteractive: Bool { options.count > 1 }

    private var clampedIndex: Int {
        guard !options.isEmpty else { return 0 }
        return min(max(selectedIndex, 0), options.count - 1)
    }

    private var activeOption: Option? {
        guard options.indices.contains(clampedIndex) else { return nil }
        return options[clampedIndex]
    }

    var body: some View {
        Group {
            if let emptyLabel, options.count <= 1 {
                staticLabel(emptyLabel, accented: false)
            } else if options.count == 1, let only = options.first {
                staticLabel(only.title, accented: true)
            } else if options.isEmpty {
                staticLabel("暂无选项", accented: false)
            } else {
                interactiveDial
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.cardHeight)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045), lineWidth: 1)
        }
        .clipShape(.rect(cornerRadius: 24))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(emptyLabel ?? activeOption?.title ?? "")
        .accessibilityAdjustableAction { direction in
            guard isInteractive else { return }
            let nextIndex: Int
            switch direction {
            case .increment:
                nextIndex = min(clampedIndex + 1, options.count - 1)
            case .decrement:
                nextIndex = max(clampedIndex - 1, 0)
            @unknown default:
                return
            }
            guard nextIndex != clampedIndex else { return }
            select(index: nextIndex, animated: true)
        }
    }

    // MARK: 静态居中态（仅一项或只读）

    private func staticLabel(_ text: String, accented: Bool) -> some View {
        Text(text)
            .font(accented ? .headline : .subheadline.weight(.medium))
            .foregroundStyle(accented ? AnyShapeStyle(Palette.kimi) : AnyShapeStyle(.secondary))
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 20)
    }

    // MARK: 交互滑动圈

    private var interactiveDial: some View {
        GeometryReader { proxy in
            let dialWidth = proxy.size.width
            let maxItemWidth = max(120, min(dialWidth * 0.68, 250))
            let centers = computeCenters()
            let baseOffset = centers.indices.contains(clampedIndex) ? centers[clampedIndex] : 0
            let minOffset = centers.first ?? 0
            let maxOffset = centers.last ?? 0
            let liveOffset = rubberBand(baseOffset - dragTranslation, min: minOffset, max: maxOffset)
            let highlightedIndex = closestIndex(to: liveOffset, centers: centers)

            VStack(spacing: 2) {
                HStack(spacing: Self.itemSpacing) {
                    ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                        optionButton(
                            option,
                            index: index,
                            isHighlighted: index == highlightedIndex,
                            maxWidth: maxItemWidth,
                            dialWidth: dialWidth
                        )
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
                .offset(x: dialWidth / 2 - liveOffset)
                .frame(width: dialWidth, height: 42, alignment: .leading)
                .coordinateSpace(name: Self.dialCoordinateSpace)
                .clipped()
                .contentShape(.rect)
                .mask(edgeFadeMask)

                DialTickRuler(offset: liveOffset)
                    .frame(height: 14)
            }
            .padding(.top, 10)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
            // 高优先级纯横向拖拽：彻底杜绝上下滚动，也不会把横向滑动误判为关闭上拉栏。
            .highPriorityGesture(
                DragGesture(minimumDistance: 6)
                    .updating($dragTranslation) { value, state, _ in
                        state = value.translation.width
                    }
                    .onEnded { value in
                        let dragDelta = value.translation.width
                        let velocityBoost = (value.predictedEndTranslation.width - dragDelta) * 0.45
                        let projected = baseOffset - (dragDelta + velocityBoost)
                        let target = closestIndex(to: projected, centers: centers)
                        select(index: target, animated: true)
                    }
            )
            .sensoryFeedback(.selection, trigger: highlightedIndex)
            .onAppear {
                syncFromSelection(animated: false)
            }
            .onChange(of: selection) {
                syncFromSelection(animated: true)
            }
        }
    }

    private func optionButton(
        _ option: Option,
        index: Int,
        isHighlighted: Bool,
        maxWidth: CGFloat,
        dialWidth: CGFloat
    ) -> some View {
        Button {
            select(index: index, animated: true)
        } label: {
            Text(option.title)
                .font(.body.weight(.semibold))
                .foregroundStyle(isHighlighted ? AnyShapeStyle(Palette.kimi) : AnyShapeStyle(.primary))
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 6)
                .frame(maxWidth: maxWidth, minHeight: 38)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.18), value: isHighlighted)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            if abs((itemWidths[option.id] ?? 0) - width) > 0.5 {
                itemWidths[option.id] = width
            }
        }
        .visualEffect { content, proxy in
            let frame = proxy.frame(in: .named(Self.dialCoordinateSpace))
            let distance = abs(frame.midX - dialWidth / 2)
            let normalized = min(distance / max(dialWidth * 0.44, 1), 1)
            return content
                .scaleEffect(1.0 - 0.14 * normalized)
                .opacity(1.0 - 0.62 * normalized)
        }
    }

    private var edgeFadeMask: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .black, location: 0.14),
                .init(color: .black, location: 0.86),
                .init(color: .clear, location: 1.0),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    // MARK: 几何与状态

    private func computeCenters() -> [CGFloat] {
        var result: [CGFloat] = []
        result.reserveCapacity(options.count)
        var x: CGFloat = 0
        for option in options {
            let width = itemWidths[option.id] ?? estimatedWidth(for: option.title)
            result.append(x + width / 2)
            x += width + Self.itemSpacing
        }
        return result
    }

    /// 首帧尚未量出真实宽度前的粗估，避免开页瞬间大幅跳动。
    private func estimatedWidth(for title: String) -> CGFloat {
        min(max(CGFloat(title.count) * 11 + 12, 36), 200)
    }

    private func rubberBand(_ value: CGFloat, min minVal: CGFloat, max maxVal: CGFloat) -> CGFloat {
        if value < minVal {
            return minVal - (minVal - value) * 0.28
        }
        if value > maxVal {
            return maxVal + (value - maxVal) * 0.28
        }
        return value
    }

    private func closestIndex(to offset: CGFloat, centers: [CGFloat]) -> Int {
        guard !centers.isEmpty else { return 0 }
        return centers.indices.min { abs(centers[$0] - offset) < abs(centers[$1] - offset) } ?? 0
    }

    private func syncFromSelection(animated: Bool) {
        let index = selection.flatMap { id in options.firstIndex { $0.id == id } } ?? 0
        if options.indices.contains(index) {
            lastCommittedID = options[index].id
        }
        if animated {
            withAnimation(Self.snapAnimation) {
                selectedIndex = index
            }
        } else {
            selectedIndex = index
        }
    }

    private func select(index: Int, animated: Bool) {
        guard options.indices.contains(index) else { return }
        let id = options[index].id
        if animated {
            withAnimation(Self.snapAnimation) {
                selectedIndex = index
            }
        } else {
            selectedIndex = index
        }
        guard id != lastCommittedID else { return }
        lastCommittedID = id
        onCommit(id)
    }
}

/// 底部精细刻度尺：细刻度随横滑与弹性回位 120Hz 同步移动，中央蓝色指针静止对齐选中文字。
private struct DialTickRuler: View, @MainActor Animatable {
    var offset: CGFloat

    var animatableData: CGFloat {
        get { offset }
        set { offset = newValue }
    }

    private let spacing: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            let centerX = size.width / 2
            let baselineY = size.height - 2
            let rawPhase = (-offset).truncatingRemainder(dividingBy: spacing)
            let startX = rawPhase < 0 ? rawPhase + spacing : rawPhase

            var x = startX
            while x < size.width {
                let distFromCenter = abs(x - centerX)
                if distFromCenter > 5 {
                    let edgeRatio = min(x, size.width - x) / max(size.width * 0.22, 1)
                    let edgeAlpha = min(max(edgeRatio, 0), 1)
                    let tickHeight: CGFloat = 4
                    let rect = CGRect(x: x - 0.75, y: baselineY - tickHeight, width: 1.5, height: tickHeight)
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: 0.75),
                        with: .color(.secondary.opacity(0.24 * edgeAlpha))
                    )
                }
                x += spacing
            }

            // 中央静止指针。
            let needleHeight: CGFloat = 8.5
            let needleRect = CGRect(x: centerX - 1.25, y: baselineY - needleHeight, width: 2.5, height: needleHeight)
            context.fill(
                Path(roundedRect: needleRect, cornerRadius: 1.25),
                with: .color(Palette.kimi)
            )
        }
        .allowsHitTesting(false)
    }
}
