import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Colour, spacing and type ramp for Cash Memer.
///
/// Every colour is defined for both appearances so the Settings → Theme picker
/// (System / Light / Dark) works without a second design pass.
enum Theme {
    // MARK: Brand

    /// Seasonal colours apply only while the colour is still the default green; picking blue, red or yellow always wins.
    private static var seasonal: Bool { Holiday.halloween && AccentPalette.current == .green }

    static var brand: Color { seasonal ? Color(light: 0xE8680C, dark: 0xFF9A3D) : AccentPalette.current.colors.brand }
    static var brandDeep: Color { seasonal ? Color(light: 0xA94A06, dark: 0xFF7A18) : AccentPalette.current.colors.deep }
    static var brandSoft: Color { seasonal ? Color(light: 0xFFE2C7, dark: 0x4A2A0A) : AccentPalette.current.colors.soft }
    /// Heading colour used for section titles on the receipt form.
    static var heading: Color { seasonal ? Color(light: 0xE8680C, dark: 0xFF9A3D) : AccentPalette.current.colors.heading }
    /// The "CASH MEMO" title on the printed memo.
    static let memoTitle = Holiday.halloween ? Color(light: 0x245DA6, dark: 0x6BA6E8) : Color(light: 0x245DA6, dark: 0x6BA6E8)

    // MARK: Surfaces

    static let background = Holiday.halloween ? Color(light: 0xFFF8F0, dark: 0x120A1A) : Color(light: 0xF2F2F7, dark: 0x0C0C0F)
    static let card = Holiday.halloween ? Color(light: 0xFFFFFF, dark: 0x1E1430) : Color(light: 0xFFFFFF, dark: 0x1A1A1E)
    static let cardAlt = Holiday.halloween ? Color(light: 0xFBEBDA, dark: 0x2C1F45) : Color(light: 0xF7F8F4, dark: 0x202024)
    static let separator = Holiday.halloween ? Color(light: 0xE0B98E, dark: 0x4B3A66) : Color(light: 0xE3E3E8, dark: 0x2E2E34)
    /// The memo sheet itself stays near-white in both appearances so exports match print.
    static let memoPaper = Holiday.halloween ? Color(light: 0xFFFFFF, dark: 0xF7F8F4) : Color(light: 0xFFFFFF, dark: 0xF7F8F4)
    static let memoInk = Holiday.halloween ? Color(light: 0x11131A, dark: 0x11131A) : Color(light: 0x11131A, dark: 0x11131A)

    // MARK: Text

    static let textPrimary = Holiday.halloween ? Color(light: 0x11131A, dark: 0xF2F2F5) : Color(light: 0x11131A, dark: 0xF2F2F5)
    static let textSecondary = Holiday.halloween ? Color(light: 0x6C6C75, dark: 0x9C9CA6) : Color(light: 0x6C6C75, dark: 0x9C9CA6)
    static let textTertiary = Holiday.halloween ? Color(light: 0x9A9AA2, dark: 0x6E6E78) : Color(light: 0x9A9AA2, dark: 0x6E6E78)

    // MARK: Semantic

    static let destructive = Holiday.halloween ? Color(light: 0xB3261E, dark: 0xF2867E) : Color(light: 0xB3261E, dark: 0xF2867E)
    static let destructiveSoft = Holiday.halloween ? Color(light: 0xFADAD6, dark: 0x3A1B18) : Color(light: 0xFADAD6, dark: 0x3A1B18)
    static let warning = Holiday.halloween ? Color(light: 0xB8760B, dark: 0xE9A83A) : Color(light: 0xB8760B, dark: 0xE9A83A)
    static let googleBlue = Holiday.halloween ? Color(light: 0x1A73E8, dark: 0x4A90E2) : Color(light: 0x1A73E8, dark: 0x4A90E2)

    /// Accents for the Dashboard stat tiles, in the order the row renders them.
    static var statAccents: [Color] { [
        brand,   // Invoices
        Color(light: 0x6C6C75, dark: 0x9C9CA6),   // Top Store
        Color(light: 0x2F6FD0, dark: 0x6BA6E8),   // This Month
        Color(light: 0x8E44C7, dark: 0xB98AE6),   // Avg. Receipt
        Color(light: 0x0E9AA7, dark: 0x3FC7D4),   // Total Items
        Color(light: 0xD62E5C, dark: 0xF07A99)    // Top Category
    ] }

    // MARK: Metrics

    enum Radius {
        static let card: CGFloat = 14
        static let control: CGFloat = 10
        static let pill: CGFloat = 999
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }
}

/// The user's chosen app colour. AppSettings writes it; Theme reads it.
enum AccentPalette {
    static var current: AccentTheme = .green
}

extension AccentTheme {
    /// Brand, deep, soft background and heading colours, each for light and dark appearance.
    var colors: (brand: Color, deep: Color, soft: Color, heading: Color) {
        switch self {
        case .green:
            return (Color(light: 0x1B7A24, dark: 0x34A93F), Color(light: 0x146018, dark: 0x2A8C33), Color(light: 0xE3F1E1, dark: 0x1B3320), Color(light: 0x2F7A28, dark: 0x5FC167))
        case .blue:
            return (Color(light: 0x1F63E0, dark: 0x5B9BFF), Color(light: 0x174BB0, dark: 0x3F7FE0), Color(light: 0xDCE8FF, dark: 0x12284A), Color(light: 0x2457C2, dark: 0x7DB0FF))
        case .red:
            return (Color(light: 0xC62828, dark: 0xFF6B63), Color(light: 0x9B1C15, dark: 0xE04B43), Color(light: 0xFADAD6, dark: 0x3A1B18), Color(light: 0xB02323, dark: 0xFF8A80))
        case .yellow:
            return (Color(light: 0xB07F00, dark: 0xF2C230), Color(light: 0x8A6400, dark: 0xD9A800), Color(light: 0xFFF3C4, dark: 0x3A3000), Color(light: 0x8A6A00, dark: 0xF2C230))
        }
    }

    /// Colour of the picker swatch.
    var swatch: Color { colors.brand }

    /// Colour of the tick drawn on the swatch (dark on yellow, white elsewhere).
    var onSwatch: Color { self == .yellow ? Color.black.opacity(0.85) : Color.white }
}

extension Color {
    /// Hex initialiser that resolves per appearance.
    init(light: UInt32, dark: UInt32) {
        #if canImport(UIKit) && !os(watchOS)
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
        #else
        // watchOS is always dark, and AppKit-free targets resolve statically.
        self.init(hex: dark)
        #endif
    }

    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

#if canImport(UIKit) && !os(watchOS)
extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
#endif

// MARK: - Reusable surfaces

/// The rounded white panel every section on the form and dashboard sits in.
struct CardSurface: ViewModifier {
    var padding: CGFloat = Theme.Spacing.l

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .modifier(CardGlass())
            .anchorPreference(key: LeafPerchKey.self, value: .bounds) { [$0] }
    }
}

/// Liquid Glass cards in the app; widgets and the watch keep a solid fill.
private struct CardGlass: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
#if os(iOS)
        if Bundle.main.bundlePath.hasSuffix(".app") {
            content.glassEffect(.regular.tint(Theme.card.opacity(0.6)), in: shape)
        } else {
            content.background(Theme.card, in: shape)
        }
#else
        content.background(Theme.card, in: shape)
#endif
    }
}

extension View {
    func cardSurface(padding: CGFloat = Theme.Spacing.l) -> some View {
        modifier(CardSurface(padding: padding))
    }

    /// Uppercase grey caption that heads each form section ("RECEIPT DETAILS").
    func sectionCaption() -> some View {
        font(.caption)
            .textCase(.uppercase)
            .foregroundStyle(Theme.textSecondary)
            .kerning(0.4)
    }
}


/// Where cards report their bounds, so leaves can land on them.
struct LeafPerchKey: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] = []

    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value.append(contentsOf: nextValue())
    }
}
