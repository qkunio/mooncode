import SwiftUI
import UIKit

/// 三区长按语音浮层：
/// - 定位在中下方约 1/4 处，初始无字时为纯圆点（无文本划到取消仅变浅灰、不产生粒子）
/// - 出字后通过逐字缓出 + 内部固定完整宽度排版 + 外层平滑扩张揭露，彻底消除新字挤压与速度不统一
/// - 禁用系统中文 `pushOut` 防孤行推挤，铺满最长宽度后锁定宽度并严格逐行向下增高
/// - 划到「取消」时文字原地化作细腻微粒子，在文本区域内沿各自 360° 随机方向缓慢流动
struct VoiceCaptureOverlay: View {
    let levels: [Float]
    let partialText: String
    let action: VoiceInputController.ReleaseAction

    /// 逐字缓出后的展示文本，抹平系统 ASR 一次吐出多字时的跳变感。
    @State private var revealedText = ""

    private var isCancelling: Bool { action == .cancel }
    private var isEditing: Bool { action == .edit }
    private var isSending: Bool { action == .send }
    private var hasText: Bool { !revealedText.isEmpty || !partialText.isEmpty }
    private var activeText: String { revealedText.isEmpty ? partialText : revealedText }

    private var averageEnergy: CGFloat {
        guard !levels.isEmpty else { return 0 }
        let avg = levels.reduce(0, +) / Float(levels.count)
        return CGFloat(max(0, min(1, avg)))
    }

    private var actionHint: String? {
        switch action {
        case .send: hasText ? "松手 发送" : nil
        case .cancel: "松手 取消"
        case .edit: "松手 编辑"
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let maxBubbleWidth = min(width - 64, 300)

            ZStack {
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.62),
                        Color.black.opacity(0.68),
                        Color.black.opacity(0.76),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    Spacer(minLength: 0)

                    VStack(spacing: 12) {
                        centerIndicator(maxBubbleWidth: maxBubbleWidth)

                        Text(actionHint ?? " ")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.white.opacity(actionHint == nil ? 0 : 0.58))
                    }
                    .padding(.horizontal, 32)
                    .padding(.bottom, 52)

                    HStack(spacing: 24) {
                        sideActionPill(
                            title: "取消",
                            isActive: isCancelling,
                            angle: -11,
                            horizontalShift: -20
                        )
                        sideActionPill(
                            title: "编辑",
                            isActive: isEditing,
                            angle: 11,
                            horizontalShift: 20
                        )
                    }
                    .frame(width: width)
                    .padding(.bottom, 16)

                    bottomArcDome(width: width)
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(.snappy(duration: 0.20), value: action)
        .animation(.smooth(duration: 0.22), value: hasText)
        .task(id: partialText) {
            await syncRevealedText(toward: partialText)
        }
    }

    /// 当系统 ASR 一次追加多个字时，按约 24ms/字平滑追赶，让气泡扩张与新字出现节奏完全一致；
    /// 若系统修正了前面的同音字，立刻同步更新已显示前缀。
    @MainActor
    private func syncRevealedText(toward target: String) async {
        if target.isEmpty {
            revealedText = ""
            return
        }
        if revealedText.isEmpty {
            // 首字立即显现，不等待。
            let firstCount = min(target.count, 1)
            revealedText = String(target.prefix(firstCount))
        } else if !target.hasPrefix(revealedText) {
            // 系统修正前文或缩短时直接对齐到已展示长度。
            let keep = min(revealedText.count, target.count)
            revealedText = String(target.prefix(keep))
        }

        while revealedText.count < target.count, !Task.isCancelled {
            let remaining = target.count - revealedText.count
            // 积压很多时适度缩短间隔，保持单字逐一出现，避免一次塞入多字产生挤压。
            let delayMs: Int = remaining > 10 ? 22 : (remaining > 4 ? 32 : 44)
            let nextCount = min(target.count, revealedText.count + 1)
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled else { return }
            revealedText = String(target.prefix(nextCount))
        }
    }

    // MARK: 中央圆点 → 随文本平滑同步扩张的气泡

    @ViewBuilder
    private func centerIndicator(maxBubbleWidth: CGFloat) -> some View {
        let fillColor: Color = isCancelling ? Color(white: 0.87) : Palette.kimi

        if hasText {
            let horizontalPad: CGFloat = 20
            let verticalPad: CGFloat = 16
            let maxTextWidth = max(120, maxBubbleWidth - horizontalPad * 2)
            let metrics = VoiceTextMetrics.measure(activeText, maxWidth: maxTextWidth)
            let bubbleWidth = max(64, metrics.containerSize.width + horizontalPad * 2)
            let bubbleHeight = max(56, metrics.containerSize.height + verticalPad * 2)

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(fillColor)

                DissolvingTextBubbleContent(
                    text: activeText,
                    textSize: metrics.containerSize,
                    isDissolved: isCancelling
                )
                .padding(.horizontal, horizontalPad)
                .padding(.vertical, verticalPad)
            }
            .frame(width: bubbleWidth, height: bubbleHeight, alignment: .topLeading)
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .overlay {
                if isEditing {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(.white.opacity(0.55), lineWidth: 1.5)
                }
            }
            .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
            .animation(.easeOut(duration: 0.075), value: bubbleWidth)
            .animation(.easeOut(duration: 0.14), value: bubbleHeight)
        } else {
            let dotScale = isCancelling ? 1.0 : (1.0 + max(0, averageEnergy - 0.08) * 0.22)
            Circle()
                .fill(fillColor)
                .shadow(color: .black.opacity(0.20), radius: 14, y: 6)
                .overlay {
                    if isEditing {
                        Circle()
                            .strokeBorder(.white.opacity(0.55), lineWidth: 1.5)
                    }
                }
                .frame(width: 56, height: 56)
                .scaleEffect(dotScale)
                .animation(.easeOut(duration: 0.12), value: averageEnergy)
        }
    }

    // MARK: 左右倾斜胶囊按钮

    private func sideActionPill(
        title: String,
        isActive: Bool,
        angle: Double,
        horizontalShift: CGFloat
    ) -> some View {
        Text(title)
            .font(.system(size: 16, weight: isActive ? .semibold : .medium))
            .foregroundStyle(isActive ? Color.black.opacity(0.88) : Color.white.opacity(0.88))
            .frame(maxWidth: .infinity)
            .frame(height: 68)
            .background(
                isActive ? Color(white: 0.90) : Color(white: 0.30, opacity: 0.92),
                in: .capsule
            )
            .shadow(color: .black.opacity(isActive ? 0.22 : 0.14), radius: 10, y: 4)
            .scaleEffect(isActive ? 1.05 : 1.0)
            .rotationEffect(.degrees(angle))
            .offset(x: horizontalShift)
    }

    // MARK: 底部纯净大圆弧按住区

    private func bottomArcDome(width: CGFloat) -> some View {
        let topColor = isSending ? Color(white: 0.72) : Color(white: 0.34)
        let bottomColor = isSending ? Color(white: 0.62) : Color(white: 0.27)
        let rimColor = isSending ? Color.white.opacity(0.45) : Color.white.opacity(0.10)

        return ZStack(alignment: .top) {
            BottomArcDomeShape()
                .fill(
                    LinearGradient(
                        colors: [topColor, bottomColor],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            BottomArcDomeCurve()
                .stroke(rimColor, lineWidth: 1.5)
        }
        .frame(width: width, height: 126)
    }
}

// MARK: - 精确字符级排版与测量（禁用 CJK pushOut 右侧留空）

private enum VoiceTextMetrics {
    static let font = UIFont.systemFont(ofSize: 19, weight: .medium)
    static let maxLines = 5
    static let lineSpacing: CGFloat = 3

    struct Result {
        /// 内部文本区域尺寸：单行时紧贴实际字宽，超出最长宽度后严格锁定为 `maxWidth` 并增加高度。
        let containerSize: CGSize
    }

    static func attributedString(_ text: String, color: UIColor) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byCharWrapping
        style.lineBreakStrategy = []
        style.lineSpacing = lineSpacing
        return NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: style,
            ]
        )
    }

    static func measure(_ text: String, maxWidth: CGFloat) -> Result {
        guard !text.isEmpty else {
            return Result(containerSize: CGSize(width: 24, height: ceil(font.lineHeight)))
        }
        let attr = attributedString(text, color: .white)
        let options: NSStringDrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]

        let singleLine = attr.boundingRect(
            with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: ceil(font.lineHeight) * 2),
            options: options,
            context: nil
        )
        let singleWidth = ceil(singleLine.width) + 1
        let singleHeight = ceil(font.lineHeight)
        if singleWidth <= maxWidth {
            return Result(containerSize: CGSize(width: singleWidth, height: singleHeight))
        }

        let maxHeight = ceil(font.lineHeight * CGFloat(maxLines) + lineSpacing * CGFloat(maxLines - 1))
        let wrapped = attr.boundingRect(
            with: CGSize(width: maxWidth, height: maxHeight),
            options: options,
            context: nil
        )
        let height = min(maxHeight, max(singleHeight, ceil(wrapped.height)))
        return Result(containerSize: CGSize(width: maxWidth, height: height))
    }
}

/// 禁用中文 `pushOut` 防孤行推挤的精准 `UILabel`，确保每一行铺满到右侧边界再自然折行。
private struct CharWrappingLabel: UIViewRepresentable {
    let text: String
    let size: CGSize

    func makeUIView(context _: Context) -> UILabel {
        let label = UILabel()
        label.backgroundColor = .clear
        label.numberOfLines = VoiceTextMetrics.maxLines
        label.lineBreakMode = .byCharWrapping
        label.lineBreakStrategy = []
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        return label
    }

    func updateUIView(_ label: UILabel, context _: Context) {
        label.attributedText = VoiceTextMetrics.attributedString(text, color: .white)
        label.preferredMaxLayoutWidth = size.width
    }

    func sizeThatFits(_: ProposedViewSize, uiView _: UILabel, context _: Context) -> CGSize? {
        size
    }
}

// MARK: - 精确对齐文本区域的细腻微粒子流动效果

private struct DissolvingTextBubbleContent: View {
    let text: String
    let textSize: CGSize
    let isDissolved: Bool

    @State private var particles: [TextParticle] = []
    @State private var sampledSize: CGSize = .zero
    @State private var transitionStart: Date = .distantPast
    @State private var transitionFrom: Double = 0
    @State private var transitionTo: Double = 0

    private static let dissolveDuration: TimeInterval = 0.28
    private static let coalesceDuration: TimeInterval = 0.18

    var body: some View {
        CharWrappingLabel(text: text, size: textSize)
            .frame(width: textSize.width, height: textSize.height, alignment: .topLeading)
            .opacity(isDissolved ? 0 : 1)
            .animation(.easeOut(duration: 0.14), value: isDissolved)
            .overlay {
                TimelineView(.animation(paused: shouldPauseTimeline(at: .now))) { timeline in
                    let now = timeline.date
                    let progress = currentProgress(at: now)
                    if isDissolved || progress > 0.01 {
                        Canvas { context, size in
                            let p = CGFloat(max(0, min(1, progress)))
                            let t = max(0, now.timeIntervalSince(transitionStart))
                            let sx = sampledSize.width > 0 ? size.width / sampledSize.width : 1
                            let sy = sampledSize.height > 0 ? size.height / sampledSize.height : 1

                            for particle in particles {
                                let travel = CGFloat(t) * particle.speed
                                let isFirstCycle = travel < particle.maxTravel
                                let cyclePos = travel.truncatingRemainder(dividingBy: particle.maxTravel)
                                let norm = cyclePos / particle.maxTravel
                                let curve = CGFloat(sin(Double(norm) * .pi)) * particle.curveAmp

                                let moveX = (particle.dirX * cyclePos - particle.dirY * curve) * p
                                let moveY = (particle.dirY * cyclePos + particle.dirX * curve) * p
                                let rawX = particle.originX * sx + moveX
                                let rawY = particle.originY * sy + moveY

                                let margin: CGFloat = 1.0
                                guard rawX >= margin, rawX <= size.width - margin,
                                      rawY >= margin, rawY <= size.height - margin else { continue }
                                let edgeDist = min(
                                    min(rawX - margin, size.width - margin - rawX),
                                    min(rawY - margin, size.height - margin - rawY)
                                )
                                let edgeFade = Double(min(1, edgeDist / 3.5))

                                let fadeIn: Double = isFirstCycle ? 1.0 : Double(min(1, norm / 0.24))
                                let fadeOut: Double = Double(min(1, (1 - norm) / 0.30))
                                let lifeAlpha = fadeIn * fadeOut * edgeFade
                                let alpha = particle.opacity * lifeAlpha * Double(min(1, p * 1.4))
                                guard alpha > 0.02 else { continue }

                                let r = particle.radius
                                let rect = CGRect(x: rawX - r, y: rawY - r, width: r * 2, height: r * 2)
                                context.fill(
                                    Path(ellipseIn: rect),
                                    with: .color(Color(white: 0.24).opacity(alpha))
                                )
                            }
                        }
                        .allowsHitTesting(false)
                    }
                }
            }
            .onChange(of: isDissolved, initial: true) { _, dissolved in
                let now = Date.now
                let current = currentProgress(at: now)
                if dissolved {
                    rebuildParticles()
                    transitionFrom = current
                    transitionTo = 1
                    transitionStart = now
                } else {
                    transitionFrom = current
                    transitionTo = 0
                    transitionStart = now
                }
            }
            .onChange(of: text) { _, _ in
                if isDissolved {
                    rebuildParticles()
                }
            }
    }

    private func durationForCurrentTransition() -> TimeInterval {
        transitionTo > transitionFrom ? Self.dissolveDuration : Self.coalesceDuration
    }

    private func shouldPauseTimeline(at now: Date) -> Bool {
        if isDissolved { return false }
        return now.timeIntervalSince(transitionStart) >= durationForCurrentTransition() + 0.05
    }

    private func currentProgress(at now: Date) -> Double {
        let elapsed = now.timeIntervalSince(transitionStart)
        let duration = durationForCurrentTransition()
        guard elapsed >= 0, duration > 0 else { return transitionFrom }
        if elapsed >= duration { return transitionTo }
        let t = elapsed / duration
        let eased = 1 - pow(1 - t, 3)
        return transitionFrom + (transitionTo - transitionFrom) * eased
    }

    @MainActor
    private func rebuildParticles() {
        let w = Int(ceil(textSize.width))
        let h = Int(ceil(textSize.height))
        guard w > 1, h > 1 else {
            particles = []
            return
        }

        // 用与 `CharWrappingLabel` 100% 相同的 NSAttributedString 直接绘制采样（2x 精细度）。
        let scale: CGFloat = 2.0
        let pw = Int(CGFloat(w) * scale)
        let ph = Int(CGFloat(h) * scale)
        sampledSize = CGSize(width: CGFloat(w), height: CGFloat(h))

        let bytesPerRow = pw * 4
        var buffer = [UInt8](repeating: 0, count: ph * bytesPerRow)
        guard let ctx = CGContext(
            data: &buffer,
            width: pw,
            height: ph,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return
        }

        // CoreGraphics Y 轴翻转到 UIKit 坐标系，以保证逐字坐标与 UILabel 完全重合。
        ctx.translateBy(x: 0, y: CGFloat(ph))
        ctx.scaleBy(x: scale, y: -scale)
        UIGraphicsPushContext(ctx)
        let attr = VoiceTextMetrics.attributedString(text, color: .black)
        attr.draw(
            with: CGRect(x: 0, y: 0, width: textSize.width, height: textSize.height),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        UIGraphicsPopContext()

        var points: [(CGFloat, CGFloat)] = []
        let step = 3 // 2x 下每 1.5pt 采样一次，颗粒细腻且清晰勾勒字形。
        for y in stride(from: 0, to: ph, by: step) {
            for x in stride(from: 0, to: pw, by: step) {
                if buffer[y * bytesPerRow + x * 4 + 3] > 65 {
                    points.append((CGFloat(x) / scale, CGFloat(y) / scale))
                }
            }
        }

        let maxCount = 1100
        let stridePick = max(1, points.count / maxCount)
        var result: [TextParticle] = []
        result.reserveCapacity(min(points.count, maxCount))

        for idx in stride(from: 0, to: points.count, by: stridePick) {
            let (px, py) = points[idx]
            var rng = SplitMix64(
                seed: UInt64(bitPattern: Int64(px * 10)) &* 0x9E37_79B9_7F4A_7C15
                    ^ UInt64(bitPattern: Int64(py * 10)) &* 0xBF58_476D_1CE4_E5B9
                    ^ UInt64(idx) &* 0x94D0_49BB_1331_11EB
            )
            let angle = rng.nextUnit() * 2 * .pi
            // 更细腻的小颗粒（半径 0.42~0.88pt），缓慢随机漂浮。
            let radius = 0.42 + rng.nextUnit() * 0.46
            let opacity = 0.36 + rng.nextUnit() * 0.42
            let speed = 1.6 + rng.nextUnit() * 2.6
            let maxTravel = 5.5 + rng.nextUnit() * 6.5
            let curveAmp = (rng.nextUnit() - 0.5) * 2.2
            result.append(TextParticle(
                originX: px,
                originY: py,
                dirX: CGFloat(cos(angle)),
                dirY: CGFloat(sin(angle)),
                speed: CGFloat(speed),
                maxTravel: CGFloat(maxTravel),
                curveAmp: CGFloat(curveAmp),
                radius: CGFloat(radius),
                opacity: opacity
            ))
        }
        particles = result
    }
}

private struct SplitMix64 {
    var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x1234_5678_9ABC_DEF0 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func nextUnit() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }
}

private struct TextParticle: Sendable {
    let originX: CGFloat
    let originY: CGFloat
    let dirX: CGFloat
    let dirY: CGFloat
    let speed: CGFloat
    let maxTravel: CGFloat
    let curveAmp: CGFloat
    let radius: CGFloat
    let opacity: Double
}

// MARK: - 底部凸弧形状

private struct BottomArcDomeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let edgeDrop: CGFloat = 34
        path.move(to: CGPoint(x: 0, y: edgeDrop))
        path.addQuadCurve(
            to: CGPoint(x: rect.width, y: edgeDrop),
            control: CGPoint(x: rect.midX, y: -edgeDrop * 0.72)
        )
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height))
        path.closeSubpath()
        return path
    }
}

private struct BottomArcDomeCurve: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let edgeDrop: CGFloat = 34
        path.move(to: CGPoint(x: 0, y: edgeDrop))
        path.addQuadCurve(
            to: CGPoint(x: rect.width, y: edgeDrop),
            control: CGPoint(x: rect.midX, y: -edgeDrop * 0.72)
        )
        return path
    }
}

// MARK: - 三区长按说话手势

/// 长按 0.12s 触发录音，实时回报窗口内二维触点位置用于「发送 / 取消 / 编辑」三区切换。
struct VoiceHoldGesture: UIGestureRecognizerRepresentable {
    let onStart: () -> Void
    let onMove: (CGPoint, CGPoint, CGSize) -> Void
    let onRelease: () -> Void
    let onCancel: () -> Void

    final class Coordinator {
        var initialLocation: CGPoint?
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let gesture = UILongPressGestureRecognizer()
        gesture.minimumPressDuration = 0.12
        gesture.allowableMovement = 18
        return gesture
    }

    func handleUIGestureRecognizerAction(_ gesture: UILongPressGestureRecognizer, context: Context) {
        let window = gesture.view?.window
        let location = gesture.location(in: window)
        let windowSize = window?.bounds.size ?? CGSize(width: 393, height: 852)
        let coordinator = context.coordinator
        switch gesture.state {
        case .began:
            coordinator.initialLocation = location
            onStart()
        case .changed, .ended:
            guard let initial = coordinator.initialLocation else { return }
            onMove(location, initial, windowSize)
            if gesture.state == .ended {
                coordinator.initialLocation = nil
                onRelease()
            }
        case .cancelled, .failed:
            guard coordinator.initialLocation != nil else { return }
            coordinator.initialLocation = nil
            onCancel()
        default:
            break
        }
    }
}

/// 轻量的顶部状态提示胶囊（语音权限不足、未识别到内容等）。
struct VoiceStatusToast: ViewModifier {
    @Binding var notice: VoiceNotice?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let notice {
                    Text(notice.message)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.top, 12)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.24), value: notice)
            .task(id: notice?.id) {
                guard let currentID = notice?.id else { return }
                try? await Task.sleep(for: .seconds(2.4))
                if notice?.id == currentID {
                    notice = nil
                }
            }
    }
}

extension View {
    func voiceStatusToast(_ notice: Binding<VoiceNotice?>) -> some View {
        modifier(VoiceStatusToast(notice: notice))
    }
}
