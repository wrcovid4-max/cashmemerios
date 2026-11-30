import SwiftUI

/// iPad-only seasonal easter egg: Santa slides down a rope, pauses to wave, then swings away.
struct SpiderDropView: View {
    private let cycle: Double = 120

    var body: some View {
        TimelineView(.animation) { timeline in
            let seconds = timeline.date.timeIntervalSinceReferenceDate
            let phase = seconds.truncatingRemainder(dividingBy: cycle)
            Canvas { context, size in
                guard phase >= 2, phase <= 15 else { return }
                let progress = (phase - 2) / 13
                let centreX = size.width * 0.5
                let y: CGFloat
                if progress < 0.62 {
                    y = -30 + (size.height * 0.62 + 30) * CGFloat(progress / 0.62)
                } else {
                    y = size.height * 0.62 + CGFloat(sin((progress - 0.62) * 12)) * 7
                }
                let x = progress < 0.78
                    ? centreX
                    : centreX + size.width * 0.25 * CGFloat((progress - 0.78) / 0.22)
                let alpha = progress > 0.94 ? max(0, (1 - progress) / 0.06) : 1
                var rope = Path()
                rope.move(to: CGPoint(x: centreX, y: 0))
                rope.addLine(to: CGPoint(x: centreX, y: y - 24))
                context.stroke(rope, with: .color(Color(red: 0.72, green: 0.80, blue: 0.88).opacity(0.9)), lineWidth: 2)
                var santa = context
                santa.opacity = alpha
                santa.draw(
                    Text("🎅").font(.system(size: min(92, max(54, min(size.width, size.height) * 0.12)))),
                    at: CGPoint(x: x, y: y)
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .ignoresSafeArea()
    }
}