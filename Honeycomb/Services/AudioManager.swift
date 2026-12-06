import AVFoundation
import Foundation

/// Plays the game's sound effects and music.
///
/// Sounds are looked up by name in the bundle's `Sounds` folder. Nothing is
/// bundled yet, so every call is a no-op until you drop files in — that way
/// adding audio is "add a file", not "change the code".
///
/// Expected files (any of `.wav`, `.m4a`, `.mp3`, `.caf`):
///   land, clear, combo, rotate, levelComplete, gameOver
@MainActor
public final class AudioManager {

    public enum Effect: String, CaseIterable {
        case land
        case clear
        case combo
        case rotate
        case levelComplete
        case gameOver
    }

    public static let shared = AudioManager()

    public var isSoundEnabled: Bool {
        get { !UserDefaults.standard.bool(forKey: Keys.soundMuted) }
        set { UserDefaults.standard.set(!newValue, forKey: Keys.soundMuted) }
    }

    public var isMusicEnabled: Bool {
        get { !UserDefaults.standard.bool(forKey: Keys.musicMuted) }
        set {
            UserDefaults.standard.set(!newValue, forKey: Keys.musicMuted)
            if newValue { startMusic() } else { stopMusic() }
        }
    }

    private enum Keys {
        static let soundMuted = "honeycomb.audio.soundMuted"
        static let musicMuted = "honeycomb.audio.musicMuted"
    }

    /// A small pool per effect so rapid-fire sounds do not cut each other off.
    private var players: [Effect: [AVAudioPlayer]] = [:]
    private var musicPlayer: AVAudioPlayer?
    private let poolSize = 4
    private var sessionConfigured = false

    private init() {}

    public func prepare() {
        configureSessionIfNeeded()
        for effect in Effect.allCases {
            _ = pool(for: effect)
        }
    }

    public func play(_ effect: Effect, volume: Float = 1) {
        guard isSoundEnabled else { return }
        guard let candidates = pool(for: effect), !candidates.isEmpty else { return }
        configureSessionIfNeeded()
        let player = candidates.first { !$0.isPlaying } ?? candidates[0]
        player.volume = volume
        player.currentTime = 0
        player.play()
    }

    public func startMusic(named name: String = "music") {
        guard isMusicEnabled else { return }
        configureSessionIfNeeded()
        if musicPlayer == nil {
            guard let url = Self.url(forSoundNamed: name) else { return }
            musicPlayer = try? AVAudioPlayer(contentsOf: url)
            musicPlayer?.numberOfLoops = -1
            musicPlayer?.volume = 0.35
        }
        musicPlayer?.play()
    }

    public func stopMusic() {
        musicPlayer?.pause()
    }

    // MARK: Loading

    private func pool(for effect: Effect) -> [AVAudioPlayer]? {
        if let existing = players[effect] { return existing }
        guard let url = Self.url(forSoundNamed: effect.rawValue) else {
            players[effect] = []
            return []
        }
        let created = (0..<poolSize).compactMap { _ -> AVAudioPlayer? in
            let player = try? AVAudioPlayer(contentsOf: url)
            player?.prepareToPlay()
            return player
        }
        players[effect] = created
        return created
    }

    private static let extensions = ["wav", "m4a", "mp3", "caf", "aiff"]

    private static func url(forSoundNamed name: String) -> URL? {
        for ext in extensions {
            if let url = Bundle.main.url(forResource: name,
                                         withExtension: ext,
                                         subdirectory: "Sounds") {
                return url
            }
            if let url = Bundle.main.url(forResource: name, withExtension: ext) {
                return url
            }
        }
        return nil
    }

    private func configureSessionIfNeeded() {
        guard !sessionConfigured else { return }
        sessionConfigured = true
        let session = AVAudioSession.sharedInstance()
        // `ambient` means the game never interrupts the player's own music.
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }
}
