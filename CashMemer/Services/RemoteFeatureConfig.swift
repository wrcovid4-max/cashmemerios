import Combine
import FirebaseRemoteConfig
import Foundation

/// Server-controlled feature settings. Only values interpreted by code already
/// shipped in the app are downloaded; executable code is never downloaded.
@MainActor
final class RemoteFeatureConfig: ObservableObject {
    static let shared = RemoteFeatureConfig()

    @Published private(set) var revision = 0

    private let config = RemoteConfig.remoteConfig()
    private var listener: ConfigUpdateListenerRegistration?
    private var started = false

    private init() {}

    func start() {
        guard !started else { return }
        started = true

        let settings = RemoteConfigSettings()
        settings.minimumFetchInterval = 3600
        config.configSettings = settings
        config.setDefaults([
            Self.christmasDecorationsKey: NSNumber(value: true),
            Self.christmasMusicKey: NSNumber(value: true),
            Self.halloweenDecorationsKey: NSNumber(value: false),
            Self.halloweenSoundEffectsKey: NSNumber(value: false)
        ])

        config.fetchAndActivate { [weak self] _, error in
            guard error == nil else { return }
            Task { @MainActor in self?.applyActivatedValues() }
        }

        listener = config.addOnConfigUpdateListener { [weak self] _, error in
            guard error == nil else { return }
            Task { @MainActor in
                guard let self = self else { return }
                self.config.activate { _, activateError in
                    guard activateError == nil else { return }
                    Task { @MainActor in self.applyActivatedValues() }
                }
            }
        }
    }

    private func applyActivatedValues() {
        Holiday.christmasDecorations = config[Self.christmasDecorationsKey].boolValue
        Holiday.christmasMusic = config[Self.christmasMusicKey].boolValue
        Holiday.halloweenDecorations = config[Self.halloweenDecorationsKey].boolValue
        Holiday.halloweenSoundEffects = config[Self.halloweenSoundEffectsKey].boolValue
        revision += 1
    }

    private static let christmasDecorationsKey = "cashmemer_christmas_decorations"
    private static let christmasMusicKey = "cashmemer_christmas_music"
    private static let halloweenDecorationsKey = "cashmemer_halloween_decorations"
    private static let halloweenSoundEffectsKey = "cashmemer_halloween_sound_effects"
}
