import SwiftUI

/// Festive trees and lights. The large left tree is intentionally a foreground corner decoration.
struct ChristmasDecor: View {
    var body: some View {
        Canvas { context, size in
            let unit = min(size.width, size.height)
            let smallTreeSize = min(max(unit * 0.16, 48), 96)
            // Large tree rises from the bottom-left to roughly the screen midpoint.
            let largeTreeSize = min(max(size.height * 0.54, 260), size.height * 0.68)
            drawTree(&context,
                     centre: CGPoint(x: largeTreeSize * 0.34, y: size.height - largeTreeSize * 0.48),
                     size: largeTreeSize)
            drawTree(&context,
                     centre: CGPoint(x: size.width - smallTreeSize * 0.72,
                                     y: size.height - smallTreeSize * 0.62),
                     size: smallTreeSize)

            let colours: [Color] = [
                Color(red: 0.89, green: 0.25, blue: 0.27),
                Color(red: 1, green: 0.82, blue: 0.40),
                Color(red: 0.42, green: 0.79, blue: 0.57),
                Color(red: 0.43, green: 0.70, blue: 0.94)
            ]
            var wire = Path()
            for index in 0..<12 {
                let x = size.width * CGFloat(index) / 11
                let y = 18 + CGFloat(sin(Double(index) * 0.55)) * 5
                if index == 0 { wire.move(to: CGPoint(x: x, y: y)) }
                else { wire.addLine(to: CGPoint(x: x, y: y)) }
                let bulb = CGRect(x: x - 3, y: y + 2, width: 6, height: 6)
                context.fill(Path(ellipseIn: bulb), with: .color(colours[index % colours.count]))
            }
            context.stroke(wire, with: .color(Color(red: 0.22, green: 0.42, blue: 0.29).opacity(0.65)), lineWidth: 1.4)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .ignoresSafeArea()
    }

    private func drawTree(_ context: inout GraphicsContext, centre: CGPoint, size: CGFloat) {
        let green = Color(red: 0.12, green: 0.43, blue: 0.27)
        for tier in 0..<3 {
            let top = CGFloat(tier) * 0.19
            let bottom = 0.47 + CGFloat(tier) * 0.19
            let halfWidth = 0.24 + CGFloat(tier) * 0.12
            var tierPath = Path()
            tierPath.move(to: CGPoint(x: centre.x, y: centre.y - size * 0.5 + size * top))
            tierPath.addLine(to: CGPoint(x: centre.x - size * halfWidth, y: centre.y - size * 0.5 + size * bottom))
            tierPath.addLine(to: CGPoint(x: centre.x + size * halfWidth, y: centre.y - size * 0.5 + size * bottom))
            tierPath.closeSubpath()
            context.fill(tierPath, with: .color(green))
        }
        let trunk = CGRect(x: centre.x - size * 0.07, y: centre.y + size * 0.42, width: size * 0.14, height: size * 0.16)
        context.fill(Path(trunk), with: .color(Color(red: 0.53, green: 0.34, blue: 0.20)))
        let bulbs: [Color] = [
            Color(red: 1, green: 0.82, blue: 0.40),
            Color(red: 0.89, green: 0.25, blue: 0.27),
            Color(red: 0.43, green: 0.70, blue: 0.94),
            Color(red: 0.42, green: 0.79, blue: 0.57)
        ]
        for index in 0..<max(5, Int(size / 16)) {
            let y = centre.y - size * 0.25 + CGFloat(index) * size * 0.13
            let x = centre.x + (index.isMultiple(of: 2) ? size * 0.13 : -size * 0.15)
            let r = size * 0.035
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(bulbs[index % bulbs.count]))
        }
        let star = Text("★").font(.system(size: size * 0.19, weight: .bold)).foregroundColor(Color(red: 1, green: 0.82, blue: 0.40))
        context.draw(star, at: CGPoint(x: centre.x, y: centre.y - size * 0.52))
    }
}