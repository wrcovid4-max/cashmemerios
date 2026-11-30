import AVFoundation

/// Spooky sound effects and the background track. Turned on and off by the App sounds setting.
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
        // Theme audio should remain audible when the hardware silent switch is on,
        // while still mixing politely with other apps.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    /// Sounds follow only the developer switch (Holiday.halloween); there is no user setting.
    func setEnabled(_ on: Bool) {
        enabled = on && Holiday.halloween
        if enabled { startMusic() } else { stopMusic() }
    }

    func play(_ kind: Kind) {
        guard enabled else { return }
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
        guard enabled else { return }
        if music == nil {
            music = load("the_cellar_stairs", ext: "mp3")
            music?.numberOfLoops = -1
            music?.volume = 0.35
        }
        if music?.isPlaying == false { music?.play() }
    }

    func pauseMusic() {
        music?.pause()
    }

    func resumeMusic() {
        guard enabled else { return }
        if music == nil { startMusic() }
        else if music?.isPlaying == false { music?.play() }
    }

    func stopMusic() {
        music?.stop()
        music = nil
    }

    private func load(_ name: String, ext: String) -> AVAudioPlayer? {
        // XcodeGen preserves Resources/Sounds as a bundle subdirectory on some
        // build layouts; try that location before the flattened bundle root.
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
