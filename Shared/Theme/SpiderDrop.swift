import SwiftUI

/// iPad-only Santa animation: a controlled rope descent, a clear waving pause, then a smooth swing away.
struct SpiderDropView: View {
    private let cycle: Double = 120

    var body: some View {
        TimelineView(.animation) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle)
            Canvas { context, size in
                guard phase >= 2, phase <= 18 else { return }
                let progress = (phase - 2) / 16
                let centreX = size.width * 0.5
                let descentEnd = 0.46
                let pauseEnd = 0.76
                let x: CGFloat
                let y: CGFloat
                let swing: CGFloat
                if progress < descentEnd {
                    let t = progress / descentEnd
                    let eased = t * t * (3 - 2 * t)
                    x = centreX
                    y = -42 + (size.height * 0.60 + 42) * CGFloat(eased)
                    swing = 0
                } else if progress < pauseEnd {
                    let t = (progress - descentEnd) / (pauseEnd - descentEnd)
                    x = centreX + CGFloat(sin(t * .pi * 4)) * 2
                    y = size.height * 0.60 + CGFloat(sin(t * .pi * 6)) * 3
                    swing = CGFloat(sin(t * .pi * 8)) * 0.08
                } else {
                    let t = (progress - pauseEnd) / (1 - pauseEnd)
                    let eased = t * t * (3 - 2 * t)
                    x = centreX + size.width * 0.34 * CGFloat(eased)
                    y = size.height * 0.60 - size.height * 0.18 * CGFloat(sin(t * .pi))
                    swing = CGFloat(sin(t * .pi * 2)) * 0.22
                }
                let alpha = progress > 0.96 ? max(0, (1 - progress) / 0.04) : 1
                var rope = Path()
                rope.move(to: CGPoint(x: centreX, y: 0))
                rope.addLine(to: CGPoint(x: x, y: y - 25))
                context.stroke(rope,
                               with: .color(Color(red: 0.72, green: 0.80, blue: 0.88).opacity(0.92 * alpha)),
                               lineWidth: 2.2)
                var santaContext = context
                santaContext.opacity = alpha
                santaContext.translateBy(x: x, y: y)
                santaContext.rotate(by: .radians(Double(swing)))
                santaContext.draw(
                    Text("🎅").font(.system(size: min(104, max(64, min(size.width, size.height) * 0.14)))),
                    at: .zero
                )
                if progress >= descentEnd && progress < pauseEnd {
                    santaContext.draw(
                        Text("👋").font(.system(size: 30)),
                        at: CGPoint(x: 39, y: -28)
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .ignoresSafeArea()
    }
}