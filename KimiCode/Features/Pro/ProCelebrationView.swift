import SwiftUI
import UIKit

/// 已订阅页顶部品牌组合：`KimiFace` + `Moon Code` + 右侧逐渐凝聚出的 `PRO` 胶囊（背后无任何光晕）。
struct ProBrandHero: View {
    let showsProSlot: Bool
    let isCapsuleRevealed: Bool
    let coalesceTrigger: Int
    let onCoalesced: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 11) {
            KimiFace(animating: true)
                .scaleEffect(1.5)
                .frame(width: 36, height: 24)

            HStack(alignment: .center, spacing: 9) {
                Text("\(Text("Moon").foregroundStyle(Palette.kimi)) Code")
                    .font(.system(size: 27, weight: .black))
                    .tracking(-0.4)
                    .lineLimit(1)

                if showsProSlot {
                    CoalescingProCapsule(
                        isRevealed: isCapsuleRevealed,
                        coalesceTrigger: coalesceTrigger,
                        onCoalesced: onCoalesced
                    )
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
    }
}

/// 右侧 `PRO` 胶囊：静默态直接显示；触发凝聚演出时，蓝色微粒从四周旋聚成实体 `PRO` 胶囊并掠过一道流光。
struct CoalescingProCapsule: View {
    let isRevealed: Bool
    let coalesceTrigger: Int
    let onCoalesced: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate: Date?
    @State private var dots: [CoalesceDot] = []
    @State private var isAnimating = false

    private let capsuleWidth: CGFloat = 50
    private let capsuleHeight: CGFloat = 24
    private let totalDuration: TimeInterval = 1.05
    private let completeTime: TimeInterval = 0.86

    var body: some View {
        ZStack {
            if isAnimating, let startDate {
                TimelineView(.animation) { timeline in
                    let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
                    animatedCapsule(elapsed: elapsed)
                }
            } else {
                staticCapsule
                    .opacity(isRevealed ? 1 : 0)
            }
        }
        .frame(width: capsuleWidth, height: capsuleHeight)
        .task(id: coalesceTrigger) {
            guard coalesceTrigger > 0 else { return }

            if reduceMotion {
                withAnimation(.easeOut(duration: 0.32)) {}
                try? await Task.sleep(for: .milliseconds(320))
                guard !Task.isCancelled else { return }
                onCoalesced()
                return
            }

            dots = CoalesceDot.makeCloud(
                capsuleSize: CGSize(width: capsuleWidth, height: capsuleHeight),
                seed: UInt64(coalesceTrigger) &* 0x9E37_79B9_7F4A_7C15
            )
            startDate = .now
            isAnimating = true

            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.55)

            try? await Task.sleep(for: .milliseconds(Int(completeTime * 1000)))
            guard !Task.isCancelled else { return }
            onCoalesced()

            let remaining = max(0.05, totalDuration - completeTime)
            try? await Task.sleep(for: .milliseconds(Int(remaining * 1000)))
            guard !Task.isCancelled else { return }
            isAnimating = false
        }
    }

    private var staticCapsule: some View {
        Text("PRO")
            .font(.system(size: 13, weight: .heavy))
            .tracking(0.6)
            .foregroundStyle(.white)
            .frame(width: capsuleWidth, height: capsuleHeight)
            .background(Palette.kimi, in: .capsule)
    }

    @ViewBuilder
    private func animatedCapsule(elapsed t: TimeInterval) -> some View {
        let solidRaw = min(max((t - 0.40) / 0.42, 0), 1)
        let solidProgress = 1 - pow(1 - solidRaw, 3)

        let popPhase = min(max((t - 0.80) / 0.18, 0), 1)
        let popBoost = sin(popPhase * .pi) * 0.065
        let scale = (0.88 + 0.12 * solidProgress) + popBoost
        let blurRadius = (1 - solidProgress) * 4.5

        let sheenRaw = min(max((t - 0.78) / 0.26, 0), 1)

        ZStack {
            // 凝聚中的实体 PRO 胶囊
            staticCapsule
                .overlay {
                    if sheenRaw > 0 && sheenRaw < 1 {
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.65), .clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: 24, height: 36)
                        .rotationEffect(.degrees(22))
                        .offset(x: (sheenRaw - 0.5) * (capsuleWidth + 32))
                        .mask(Capsule())
                    }
                }
                .blur(radius: blurRadius)
                .scaleEffect(scale)
                .opacity(solidProgress)

            // 粒子云从四周旋聚汇入胶囊（画布大出胶囊范围，避免粒子被裁剪）
            Canvas { context, size in
                let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                for dot in dots {
                    let localT = t - dot.delay
                    guard localT > 0 else { continue }
                    let p = min(localT / dot.travelDuration, 1)
                    guard p < 1 || localT < dot.travelDuration + 0.06 else { continue }

                    let eased = easeInOutCubic(p)
                    let swirl = dot.swirlAngle * (1 - eased) * sin(p * .pi)

                    let dx = dot.startOffset.x * (1 - eased)
                    let dy = dot.startOffset.y * (1 - eased)
                    let cosS = cos(swirl)
                    let sinS = sin(swirl)
                    let rx = dx * cosS - dy * sinS
                    let ry = dx * sinS + dy * cosS

                    let x = center.x + dot.targetOffset.x + rx
                    let y = center.y + dot.targetOffset.y + ry

                    let fadeIn = min(1, p / 0.22)
                    let fadeOut = p < 0.76 ? 1.0 : max(0, 1 - (p - 0.76) / 0.24)
                    let alpha = dot.alpha * fadeIn * fadeOut
                    guard alpha > 0.01 else { continue }

                    let diameter = dot.radius * 2 * (0.75 + 0.35 * sin(p * .pi))
                    let rect = CGRect(
                        x: x - diameter * 0.5,
                        y: y - diameter * 0.5,
                        width: diameter,
                        height: diameter
                    )
                    context.opacity = alpha
                    context.fill(Path(ellipseIn: rect), with: .color(dot.color))
                }
            }
            .frame(width: 190, height: 150)
            .allowsHitTesting(false)
        }
    }

    private func easeInOutCubic(_ x: Double) -> Double {
        x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }
}

private struct CoalesceDot: Sendable {
    let startOffset: CGPoint
    let targetOffset: CGPoint
    let radius: CGFloat
    let alpha: Double
    let swirlAngle: Double
    let delay: TimeInterval
    let travelDuration: TimeInterval
    let color: Color

    static func makeCloud(capsuleSize: CGSize, seed: UInt64) -> [CoalesceDot] {
        var rng = SeededRNG(seed: seed == 0 ? 137 : seed)
        let halfW = capsuleSize.width * 0.5 - 3
        let halfH = capsuleSize.height * 0.5 - 3
        let capRadius = halfH

        var result: [CoalesceDot] = []
        result.reserveCapacity(64)

        let colors: [Color] = [
            Palette.kimi,
            Palette.kimi,
            Palette.kimi,
            Color(red: 0.38, green: 0.66, blue: 1.00),
        ]

        for _ in 0 ..< 64 {
            // 在胶囊内部均匀采样落点
            var tx: CGFloat = 0
            var ty: CGFloat = 0
            for _ in 0 ..< 12 {
                let cx = CGFloat(rng.nextDouble(in: -Double(halfW) ... Double(halfW)))
                let cy = CGFloat(rng.nextDouble(in: -Double(halfH) ... Double(halfH)))
                let straightHalf = max(0, halfW - capRadius)
                let clampedX = min(max(cx, -straightHalf), straightHalf)
                let dist = hypot(cx - clampedX, cy)
                if dist <= capRadius {
                    tx = cx
                    ty = cy
                    break
                }
            }

            // 从胶囊周围 24~74pt 的云团出发，向目标点旋聚
            let angle = rng.nextDouble(in: 0 ... (.pi * 2))
            let dist = rng.nextDouble(in: 24 ... 74)
            let sx = CGFloat(cos(angle) * dist)
            let sy = CGFloat(sin(angle) * dist * 0.82)

            let color = colors[Int(rng.next() % UInt64(colors.count))]
            result.append(
                CoalesceDot(
                    startOffset: CGPoint(x: sx, y: sy),
                    targetOffset: CGPoint(x: tx, y: ty),
                    radius: CGFloat(rng.nextDouble(in: 1.1 ... 2.2)),
                    alpha: rng.nextDouble(in: 0.65 ... 0.98),
                    swirlAngle: rng.nextDouble(in: -0.65 ... 0.65),
                    delay: rng.nextDouble(in: 0 ... 0.16),
                    travelDuration: rng.nextDouble(in: 0.56 ... 0.72),
                    color: color
                )
            )
        }
        return result
    }
}

private struct SeededRNG {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func nextDouble(in range: ClosedRange<Double>) -> Double {
        let unit = Double(next() >> 11) / Double(1 << 53)
        return range.lowerBound + (range.upperBound - range.lowerBound) * unit
    }
}
