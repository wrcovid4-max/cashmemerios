import SwiftUI

/// Android parity: fireworks from 30 December to 5 January.
struct NewYearDecor: View {
    static var isSeason: Bool {
        let today = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: .now)
        let month = today.month ?? 0, day = today.day ?? 0
        return (month == 12 && day >= 30) || (month == 1 && day <= 5)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: phase != .active)) { timeline in
                Canvas { context, size in
                    draw(context, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func draw(_ context: GraphicsContext, size: CGSize, time: Double) {
        let colours: [Color] = [.yellow, .pink, .cyan, .orange]
        for burst in 0..<4 {
            let progress: Double = (time / 2.4 + Double(burst) * 0.25).truncatingRemainder(dividingBy: 1)
            let centreX: CGFloat = size.width * CGFloat(0.15 + 0.23 * Double(burst))
            let centreY: CGFloat = size.height * (burst % 2 == 0 ? 0.14 : 0.24)
            let radius: CGFloat = CGFloat(70 * progress)
            for spark in 0..<16 {
                let angle: Double = Double(spark) / 16 * 2 * Double.pi
                let x: CGFloat = centreX + radius * CGFloat(cos(angle))
                let y: CGFloat = centreY + radius * CGFloat(sin(angle))
                let dot = Path(ellipseIn: CGRect(x: x, y: y, width: 4, height: 4))
                context.fill(dot, with: .color(colours[burst].opacity(1 - progress)))
            }
        }
    }
}
