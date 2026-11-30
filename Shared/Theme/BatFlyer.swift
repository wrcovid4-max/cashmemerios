import SwiftUI

/// Santa and his reindeer glide across the top of the app at a relaxed interval.
struct BatFlyerView: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let phase = time.truncatingRemainder(dividingBy: 24)
                guard phase <= 10 else { return }
                let progress = phase / 10
                let x = -size.width * 0.24 + size.width * 1.48 * progress
                let y = size.height * 0.18 + sin(progress * .pi * 2) * size.height * 0.035
                let scale = min(size.width, size.height)
                let sleigh = Text("🦌  🦌  🛷🎅")
                    .font(.system(size: max(34, min(76, scale * 0.105))))
                context.draw(sleigh, at: CGPoint(x: x, y: y))
                for index in 0..<7 {
                    let trailX = x - CGFloat(index + 1) * 18
                    let trailY = y + CGFloat(sin(time * 2 + Double(index))) * 12
                    let r = CGFloat(3.2 - Double(index) * 0.25)
                    let star = CGRect(x: trailX - r, y: trailY - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: star), with: .color(Color(red: 1, green: 0.88, blue: 0.62).opacity(0.75)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .ignoresSafeArea()
    }
}