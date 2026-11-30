import SwiftUI

/// Continuous snowfall with larger, more visible flakes and occasional football ornaments.
struct AutumnLeavesView: View {
    var perches: [CGRect] = []

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                guard size.width > 0, size.height > 0 else { return }
                for index in 0..<104 {
                    let seed = Double(index)
                    let baseX = CGFloat((index * 83 + 23) % 997) / 997 * size.width
                    let speed = 22.0 + Double(index % 8) * 7.0
                    let travel = (time * speed + seed * 67)
                        .truncatingRemainder(dividingBy: Double(size.height + 64))
                    let y = CGFloat(travel) - 32
                    let x = baseX + CGFloat(sin(time * (0.48 + Double(index % 5) * 0.11) + seed)) * CGFloat(12 + (index % 6) * 3)
                    if index % 4 == 0 {
                        let fontSize = CGFloat(23 + (index % 3) * 3)
                        context.draw(
                            Text("⚽").font(.system(size: fontSize)),
                            at: CGPoint(x: x, y: y)
                        )
                    } else {
                        let radius = CGFloat(10 + (index % 4) * 2)
                        drawSnowflake(&context, at: CGPoint(x: x, y: y),
                                      radius: radius,
                                      angle: time * (0.18 + Double(index % 3) * 0.08),
                                      opacity: 0.58 + Double(index % 5) * 0.08)
                    }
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
        context.stroke(flake,
                       with: .color(Color(red: 0.91, green: 0.97, blue: 1).opacity(opacity)),
                       lineWidth: 2.5)
        context.fill(Path(ellipseIn: CGRect(x: centre.x - 2.2, y: centre.y - 2.2, width: 4.4, height: 4.4)),
                     with: .color(Color.white.opacity(opacity)))
    }
}