import Foundation

/// Central seasonal feature switches for the iOS/iPadOS app.
///
/// Change these values to enable or disable each holiday independently.
/// Keep artwork and audio implementations in their own files.
enum Holiday {
    // MARK: - Visual themes
    static let halloweenDecorations = false
    static let christmasDecorations = true

    // MARK: - Seasonal audio
    static let halloweenSoundEffects = false
    static let christmasMusic = true

    // Backwards-compatible names used by existing views and services.
    static var halloween: Bool { halloweenDecorations }
    static var christmas: Bool { christmasDecorations }
}