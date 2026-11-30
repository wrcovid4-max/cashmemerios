import AVFoundation

/// Seasonal background music controlled by the existing App Sounds setting.
final class AppSounds {
    static let shared = AppSounds()

    enum Kind: String {
        case whoosh = "ghost_whoosh"
        case sting = "scare_sting"
        case chime = "bat_chime"
    }

    private(set) var enabled = true
    private var effects: [Kind: AVAudioPlayer] = [:]
    private var music: AVAudioPlayer?

    private init() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    func setEnabled(_ on: Bool) {
        enabled = on
        if enabled { startMusic() } else { stopMusic() }
    }

    /// Old Halloween one-shots are deliberately suppressed in the Christmas theme.
    func play(_ kind: Kind) {
        guard enabled, Holiday.halloweenDecorations, Holiday.halloweenSoundEffects else { return }
        let player: AVAudioPlayer?
        if let existing = effects[kind] {
            player = existing
        } else {
            player = load(kind.rawValue, ext: "wav")
            effects[kind] = player
        }
        player?.currentTime = 0
        player?.play()
    }

    func startMusic() {
        guard enabled, Holiday.christmasDecorations, Holiday.christmasMusic else { return }
        if music == nil {
            music = load("kingdom_of_falling_snow", ext: "mp3")
            music?.numberOfLoops = -1
            music?.volume = 0.42
        }
        if music?.isPlaying == false { music?.play() }
    }

    func pauseMusic() {
        music?.pause()
    }

    func resumeMusic() {
        guard enabled, Holiday.christmasDecorations, Holiday.christmasMusic else { return }
        if music == nil { startMusic() }
        else if music?.isPlaying == false { music?.play() }
    }

    func stopMusic() {
        music?.stop()
        music = nil
    }

    private func load(_ name: String, ext: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Sounds")
            ?? Bundle.main.url(forResource: name, withExtension: ext) else {
            NSLog("CashMemer audio asset missing: %@.%@", name, ext)
            return nil
        }
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        return player
    }
}