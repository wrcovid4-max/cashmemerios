import SwiftUI

/// Gentle, non-interactive snowfall across every screen. The old type name is retained
/// because the root view and card layout already reference it.
struct AutumnLeavesView: View {
    /// Retained for compatibility with the existing card anchor preference.
    var perches: [CGRect] = []

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                guard size.width > 0, size.height > 0 else { return }
                for index in 0..<46 {
                    let seed = Double(index)
                    let baseX = CGFloat((index * 83 + 23) % 997) / 997 * size.width
                    let speed = 24.0 + Double(index % 7) * 8.0
                    let travel = (time * speed + seed * 67)
                        .truncatingRemainder(dividingBy: Double(size.height + 48))
                    let y = CGFloat(travel) - 24
                    let x = baseX + CGFloat(sin(time * (0.55 + Double(index % 4) * 0.13) + seed)) * CGFloat(10 + (index % 5) * 3)
                    let radius = CGFloat(2.0 + Double(index % 4) * 0.8)
                    let opacity = 0.42 + Double(index % 5) * 0.09
                    drawSnowflake(
                        &context,
                        at: CGPoint(x: x, y: y),
                        radius: radius,
                        angle: time * (0.18 + Double(index % 3) * 0.08),
                        opacity: opacity
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .ignoresSafeArea()
    }

    private func drawSnowflake(_ context: inout GraphicsContext, at centre: CGPoint,
                               radius: CGFloat, angle: Double, opacity: Double) {
        var flake = Path()
        for arm in 0..<6 {
            let a = angle + Double(arm) * .pi / 3
            let dx = cos(a) * radius
            let dy = sin(a) * radius
            let end = CGPoint(x: centre.x + dx, y: centre.y + dy)
            flake.move(to: centre)
            flake.addLine(to: end)
            let branch = CGPoint(x: centre.x + dx * 0.62, y: centre.y + dy * 0.62)
            for side in [-1.0, 1.0] {
                let ba = a + side * 0.78
                flake.move(to: branch)
                flake.addLine(to: CGPoint(
                    x: branch.x - cos(ba) * radius * 0.38,
                    y: branch.y - sin(ba) * radius * 0.38
                ))
            }
        }
        context.stroke(
            flake,
            with: .color(Color(red: 0.91, green: 0.97, blue: 1).opacity(opacity)),
            lineWidth: 1.25
        )
    }
}