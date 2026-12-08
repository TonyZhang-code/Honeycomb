import AVFoundation
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Plays the backing track and the sound effects, and keeps the beat clock
/// the renderer pulses to.
///
/// The player is part of the band. A tap plays its dry tick the instant the
/// finger lands, and its note — chosen from the chord that is sounding — on
/// the next sixteenth of the music; a clear lands its impact at once and its
/// chord stab on the grid. So however a run is played, it sounds played in
/// time. Pausing muffles the band as if it were in the next room; losing
/// slows the tape to a stop; winning drops the band for a fanfare on the
/// beat.
///
/// Every sound is synthesized at launch from `SoundDesign`, so the app ships
/// without a single audio file. To swap one out, drop a file into the bundle's
/// `Sounds/` folder (`.wav`, `.caf`, `.m4a`, `.mp3`, `.aiff`) named after it:
///
///   tap, turn, land, clear, chain, stab, whoosh, lapse, levelCleared,
///   overflow, ui, enter, back, tick, stamp, best, music
///
/// Replacements play as they are, at once, off the grid. A bundled `music`
/// file replaces all three synthesized stems. It should be at
/// `SoundDesign.bpm` and start on a downbeat, or the visuals and the grid
/// will drift off the beat.
@MainActor
public final class AudioManager {

    public typealias Effect = SoundDesign.Effect

    public static let shared = AudioManager()

    // MARK: Settings

    public var isSoundEnabled: Bool {
        get { !UserDefaults.standard.bool(forKey: Keys.soundMuted) }
        set {
            UserDefaults.standard.set(!newValue, forKey: Keys.soundMuted)
            applyBusVolumes()
        }
    }

    public var isMusicEnabled: Bool {
        get { !UserDefaults.standard.bool(forKey: Keys.musicMuted) }
        set {
            UserDefaults.standard.set(!newValue, forKey: Keys.musicMuted)
            applyBusVolumes()
        }
    }

    private enum Keys {
        static let soundMuted = "honeycomb.audio.soundMuted"
        static let musicMuted = "honeycomb.audio.musicMuted"
    }

    // MARK: Beat clock

    public let clock = SoundDesign.clock
    /// The `CACurrentMediaTime()` at which beat 0 of the music reaches the
    /// speaker. Before the music starts, this is when the manager was made,
    /// so the visuals keep a steady pulse either way.
    public private(set) var musicEpoch: CFTimeInterval = CACurrentMediaTime()
    /// The host time, in seconds, at which the loop's first sample is
    /// rendered: `musicEpoch` without the output latency. Grid sounds are
    /// scheduled against this, on the same clock as the music itself.
    private var musicStart: CFTimeInterval?

    public func beatPosition(at time: CFTimeInterval = CACurrentMediaTime()) -> BeatPosition {
        clock.position(at: time - musicEpoch)
    }

    // MARK: Mood

    /// What the music should be doing. The manager eases each stem towards
    /// the level the mood asks for.
    public enum Mood: Equatable {
        case menu
        case playing(intensity: Double, chainActive: Bool, danger: Bool)
        case paused
        case ended
    }

    public private(set) var mood: Mood = .menu

    public func setMood(_ newMood: Mood) {
        guard newMood != mood else { return }
        mood = newMood
        let targets = Self.layerTargets(for: newMood)
        for layer in SoundDesign.Layer.allCases {
            layerTargets[layer] = targets[layer.rawValue]
        }
        cutoffTarget = Self.musicCutoff(for: newMood)
        if newMood == .menu && needsRealign {
            // A tape stop leaves the loop running slow; put it back in step
            // with the clock while nobody can hear it.
            resetTransport()
            startMusic()
        }
        startRampTimerIfNeeded()
    }

    /// Core, drive and sparkle levels for each mood.
    nonisolated static func layerTargets(for mood: Mood) -> [Float] {
        func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
            let t = min(1, max(0, (x - a) / (b - a)))
            return t * t * (3 - 2 * t)
        }
        switch mood {
        case .menu:
            // The menus are silent on purpose: the first music a player hears
            // is the one that starts under their own run.
            return [0, 0, 0]
        case .paused:
            // The groove goes on, quieter and muffled, under the pause menu.
            return [0.6, 0, 0]
        case .ended:
            // The result screen belongs to the fanfare or the silence after
            // the tape stop.
            return [0, 0, 0]
        case let .playing(intensity, chainActive, danger):
            let drive = danger ? 1 : 0.4 + 0.6 * smoothstep(0.08, 0.5, intensity)
            let sparkle = max(0.8 * smoothstep(0.5, 0.9, intensity), chainActive ? 0.9 : 0)
            return [1, Float(drive), Float(sparkle)]
        }
    }

    /// Cutoff of the low-pass on the music: wide open, except under the
    /// pause menu, where the band sounds as if through a wall.
    nonisolated static func musicCutoff(for mood: Mood) -> Float {
        mood == .paused ? 650 : 16_000
    }

    // MARK: Engine

    private let engine = AVAudioEngine()
    private let musicBus = AVAudioMixerNode()
    private let muffle = AVAudioUnitEQ(numberOfBands: 1)
    private let varispeed = AVAudioUnitVarispeed()
    private let effectsBus = AVAudioMixerNode()
    private let master = AVAudioMixerNode()
    private var limiter: AVAudioUnitEffect?

    private var layerPlayers: [SoundDesign.Layer: AVAudioPlayerNode] = [:]
    private var layerBuffers: [SoundDesign.Layer: AVAudioPCMBuffer] = [:]
    private var layerLevels: [SoundDesign.Layer: Float] = [:]
    private var layerTargets: [SoundDesign.Layer: Float] = [.core: 0, .drive: 0, .sparkle: 0]

    /// Voices for sounds that play the instant they are asked for.
    private var hitVoices: [AVAudioPlayerNode] = []
    private var nextHitVoice = 0
    /// Voices for sounds placed on the music's grid.
    private var gridVoices: [AVAudioPlayerNode] = []
    private var nextGridVoice = 0
    /// Stereo voices for the wide sounds — score, ceremony, interface —
    /// whether now or on the grid.
    private var wideVoices: [AVAudioPlayerNode] = []
    private var nextWideVoice = 0
    private var effectBuffers: [Effect: AVAudioPCMBuffer] = [:]

    /// Bundled replacements, each with its own player in the file's format.
    private var overrides: [String: (player: AVAudioPlayerNode, buffer: AVAudioPCMBuffer)] = [:]
    private var musicOverride: (player: AVAudioPlayerNode, buffer: AVAudioPCMBuffer)?

    private var melody = TurnMelody(range: SoundDesign.turnSteps)
    private var mono: AVAudioFormat?
    private var stereo: AVAudioFormat?
    private var isPrepared = false
    private var isMusicLoaded = false
    private var rampTimer: Timer?
    private var otherAudioIsPlaying = false

    private var cutoff: Float = 16_000
    private var cutoffTarget: Float = 16_000
    /// Multiplies the music bus, for the tape stop.
    private var musicGain: Float = 1
    private var tapeStop: (start: CFTimeInterval, duration: Double)?
    /// When the band drops out after a win, in host seconds.
    private var musicCut: CFTimeInterval?
    private var needsRealign = false

    private init() {}

    /// Sets up the audio graph and renders every sound. Cheap to call more
    /// than once; only the first call does any work.
    ///
    /// Rendering is progressive: the sounds a first touch needs come first,
    /// then the three stems in parallel alongside everything else.
    public func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        configureSession()
        buildGraph()
        observeLifecycle()

        let rate = mono?.sampleRate ?? 44_100
        Task.detached(priority: .userInitiated) {
            let essential = Self.renderEffects(SoundDesign.essentialEffects, sampleRate: rate)
            await MainActor.run { AudioManager.shared.installEffects(essential) }

            await withTaskGroup(of: Void.self) { group in
                for layer in SoundDesign.Layer.allCases {
                    group.addTask(priority: .userInitiated) {
                        let stem = SoundDesign(sampleRate: rate).render(layer)
                        let rendered = Stem(left: stem.left, right: stem.right)
                        await MainActor.run { AudioManager.shared.installLayer(layer, rendered) }
                    }
                }
                group.addTask(priority: .userInitiated) {
                    let rest = Self.renderEffects(SoundDesign.secondaryEffects, sampleRate: rate)
                    await MainActor.run { AudioManager.shared.installEffects(rest) }
                }
            }
        }
    }

    private struct Stem: Sendable {
        var left: [Float]
        var right: [Float]
    }

    nonisolated private static func renderEffects(_ effects: [Effect], sampleRate: Double) -> [Effect: [[Float]]] {
        let design = SoundDesign(sampleRate: sampleRate)
        var rendered: [Effect: [[Float]]] = [:]
        for effect in effects { rendered[effect] = design.render(effect) }
        return rendered
    }

    private func configureSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        // `ambient` never interrupts the player's own music and respects the
        // silent switch, which is what people expect from a game.
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        // Small buffers keep the gap between a tap and its sound short.
        try? session.setPreferredIOBufferDuration(0.005)
        try? session.setActive(true)
        otherAudioIsPlaying = session.secondaryAudioShouldBeSilencedHint
        #endif
    }

    private func buildGraph() {
        let output = engine.outputNode.outputFormat(forBus: 0)
        let rate = output.sampleRate > 0 ? output.sampleRate : 44_100
        guard let mono = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let stereo = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else { return }
        self.mono = mono
        self.stereo = stereo

        for node in [musicBus, muffle, varispeed, effectsBus, master] as [AVAudioNode] {
            engine.attach(node)
        }
        let band = muffle.bands[0]
        band.filterType = .lowPass
        band.frequency = min(cutoff, Float(rate * 0.45))
        band.bypass = false
        muffle.globalGain = 0

        // Music: stems → bus → muffle (pause) → varispeed (tape stop).
        engine.connect(musicBus, to: muffle, format: stereo)
        engine.connect(muffle, to: varispeed, format: stereo)
        engine.connect(varispeed, to: master, format: stereo)
        engine.connect(effectsBus, to: master, format: stereo)

        // A peak limiter on the way out, so a big chain over a loud bar can
        // never clip.
        let description = AudioComponentDescription(componentType: kAudioUnitType_Effect,
                                                    componentSubType: kAudioUnitSubType_PeakLimiter,
                                                    componentManufacturer: kAudioUnitManufacturer_Apple,
                                                    componentFlags: 0,
                                                    componentFlagsMask: 0)
        let limiter = AVAudioUnitEffect(audioComponentDescription: description)
        engine.attach(limiter)
        engine.connect(master, to: limiter, format: stereo)
        engine.connect(limiter, to: engine.mainMixerNode, format: stereo)
        self.limiter = limiter

        for layer in SoundDesign.Layer.allCases {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: musicBus, format: stereo)
            player.volume = 0
            layerPlayers[layer] = player
            layerLevels[layer] = 0
        }
        for _ in 0..<8 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: effectsBus, format: mono)
            hitVoices.append(player)
        }
        for _ in 0..<12 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: effectsBus, format: mono)
            gridVoices.append(player)
        }
        for _ in 0..<10 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: effectsBus, format: stereo)
            wideVoices.append(player)
        }
        loadOverrides()
        applyBusVolumes()
        engine.prepare()
        ensureRunning()
    }

    /// Starts the engine if it stopped, and the voices with it: a voice has
    /// to be playing for a sound scheduled at a future time to come in on it.
    private func ensureRunning() {
        if !engine.isRunning, (try? engine.start()) == nil {
            // After an interruption (a call, an alarm, Siri) the session can
            // be left inactive, and the engine will not start on it. Bring the
            // session back and try once more, rather than staying silent for
            // the rest of the launch.
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(true)
            #endif
            try? engine.start()
        }
        guard engine.isRunning else { return }
        for player in hitVoices + gridVoices + wideVoices where !player.isPlaying { player.play() }
    }

    private func installEffects(_ rendered: [Effect: [[Float]]]) {
        guard let mono, let stereo else { return }
        for (effect, channels) in rendered {
            guard let first = channels.first else { continue }
            effectBuffers[effect] = channels.count > 1
                ? Self.buffer(left: first, right: channels[1], format: stereo)
                : Self.buffer(left: first, right: nil, format: mono)
        }
    }

    private func installLayer(_ layer: SoundDesign.Layer, _ stem: Stem) {
        guard let stereo else { return }
        layerBuffers[layer] = Self.buffer(left: stem.left, right: stem.right, format: stereo)
        // The stems only ever start together, so they stay sample-locked.
        if SoundDesign.Layer.allCases.allSatisfy({ layerBuffers[$0] != nil }) {
            isMusicLoaded = true
            startMusic()
        }
    }

    private static func buffer(left: [Float], right: [Float]?, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let count = right.map { min(left.count, $0.count) } ?? left.count
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
              let channels = buffer.floatChannelData else { return nil }
        buffer.frameLength = AVAudioFrameCount(count)
        left.withUnsafeBufferPointer { channels[0].update(from: $0.baseAddress!, count: count) }
        if format.channelCount > 1 {
            (right ?? left).withUnsafeBufferPointer { channels[1].update(from: $0.baseAddress!, count: count) }
        }
        return buffer
    }

    // MARK: Music

    /// Starts every stem from the top on the same future instant, so they
    /// stay sample-locked for as long as they loop, and moves the beat clock
    /// to it.
    private func startMusic() {
        guard isMusicLoaded || musicOverride != nil else { return }
        ensureRunning()
        guard engine.isRunning else { return }

        let lead = 0.08
        let startHost = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: lead)
        let when = AVAudioTime(hostTime: startHost)

        if let musicOverride {
            musicOverride.player.stop()
            musicOverride.player.scheduleBuffer(musicOverride.buffer, at: nil, options: .loops)
            musicOverride.player.play(at: when)
        } else {
            for layer in SoundDesign.Layer.allCases {
                guard let player = layerPlayers[layer], let buffer = layerBuffers[layer] else { continue }
                player.stop()
                player.scheduleBuffer(buffer, at: nil, options: .loops)
                player.play(at: when)
            }
        }

        var latency = 0.0
        #if os(iOS)
        latency = AVAudioSession.sharedInstance().outputLatency
        #endif
        let start = AVAudioTime.seconds(forHostTime: startHost)
        musicStart = start
        musicEpoch = start + latency
        startRampTimerIfNeeded()
    }

    private func resetTransport() {
        tapeStop = nil
        musicCut = nil
        needsRealign = false
        varispeed.rate = 1
        musicGain = 1
        applyBusVolumes()
    }

    /// A run is starting: the song starts again from bar one, already up to
    /// speed, the way a chart starts with its song.
    public func startRun() {
        prepare()
        refreshOtherAudio()
        resetTransport()
        melody = TurnMelody(range: SoundDesign.turnSteps)
        layerLevels[.core] = 1
        layerLevels[.drive] = 0.4
        layerLevels[.sparkle] = 0
        for layer in SoundDesign.Layer.allCases {
            layerPlayers[layer]?.volume = layerLevels[layer] ?? 0
        }
        startMusic()
    }

    /// A run is over. A win drops the band on the next beat, where the
    /// fanfare lands; a loss plays the power-down while the tape slows to a
    /// stop under it.
    public func endRun(cleared: Bool) {
        if cleared {
            let slot = gridSlot(every: 4)
            schedule(.levelCleared, at: slot?.host, volume: 1, pan: 0)
            musicCut = slot.map { AVAudioTime.seconds(forHostTime: $0.host) } ?? CACurrentMediaTime()
        } else {
            play(.fail)
            tapeStop = (CACurrentMediaTime(), 0.95)
            needsRealign = true
        }
        startRampTimerIfNeeded()
    }

    private var musicIsAudible: Bool {
        isMusicEnabled && !otherAudioIsPlaying && (isMusicLoaded || musicOverride != nil)
            && tapeStop == nil && !needsRealign
    }

    /// Re-reads whether another app's audio wants ours quiet. The hint is
    /// only announced while we are in the foreground, so if the other app
    /// stopped while we were away, the old value would keep the music muted
    /// for good.
    private func refreshOtherAudio() {
        #if os(iOS)
        otherAudioIsPlaying = AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
        #endif
        applyBusVolumes()
    }

    private func applyBusVolumes() {
        musicBus.outputVolume = (isMusicEnabled && !otherAudioIsPlaying) ? 0.72 * musicGain : 0
        effectsBus.outputVolume = isSoundEnabled ? 1 : 0
    }

    /// Eases the stems towards their targets — fast in, slow out, so a chain
    /// brings the sparkle in at once and lets it linger — and runs the
    /// muffle, the tape stop and the drop after a win.
    private func startRampTimerIfNeeded() {
        guard rampTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { _ in
            MainActor.assumeIsolated { AudioManager.shared.stepRamp(dt: 1.0 / 60.0) }
        }
        RunLoop.main.add(timer, forMode: .common)
        rampTimer = timer
    }

    private func stepRamp(dt: Double) {
        let now = CACurrentMediaTime()
        var settled = true

        if let cut = musicCut {
            if now >= cut {
                musicCut = nil
                for layer in SoundDesign.Layer.allCases {
                    layerTargets[layer] = 0
                    layerLevels[layer] = 0
                    layerPlayers[layer]?.volume = 0
                }
            } else {
                settled = false
            }
        }

        if let stop = tapeStop {
            let p = min(1, (now - stop.start) / stop.duration)
            varispeed.rate = Float(1 - 0.75 * pow(p, 0.7))
            musicGain = Float(1 - p * p)
            applyBusVolumes()
            if p >= 1 {
                tapeStop = nil
                for layer in SoundDesign.Layer.allCases {
                    layerTargets[layer] = 0
                    layerLevels[layer] = 0
                    layerPlayers[layer]?.volume = 0
                }
            } else {
                settled = false
            }
        }

        // The band holds where it is until the drop after a win or the end of
        // the tape stop: fading it first would leave a hole before the
        // fanfare and nothing for the tape to slow down.
        let holding = musicCut != nil || tapeStop != nil
        let release = mood == .ended ? 12.0 : 1.1
        for layer in SoundDesign.Layer.allCases where !holding {
            let current = layerLevels[layer] ?? 0
            let target = layerTargets[layer] ?? 0
            let rate = target > current ? 7.0 : release
            let step = Float(1 - exp(-rate * dt))
            var next = current + (target - current) * step
            if abs(target - next) < 0.002 { next = target } else { settled = false }
            layerLevels[layer] = next
            layerPlayers[layer]?.volume = next
        }
        if let musicOverride {
            musicOverride.player.volume = layerLevels[.core] ?? 1
        }

        if cutoff != cutoffTarget {
            let k = Float(1 - exp(-9 * dt))
            let next = exp(log(cutoff) + (log(cutoffTarget) - log(cutoff)) * k)
            cutoff = abs(next - cutoffTarget) / cutoffTarget < 0.01 ? cutoffTarget : next
            let rate = Float(stereo?.sampleRate ?? 44_100)
            muffle.bands[0].frequency = min(cutoff, rate * 0.45)
            if cutoff != cutoffTarget { settled = false }
        }

        if settled {
            rampTimer?.invalidate()
            rampTimer = nil
        }
    }

    // MARK: The grid

    /// The next sixteenth (or every `n`th sixteenth) of the music far enough
    /// ahead to schedule on, as a host time and a step of the loop. Nil when
    /// the music cannot be heard, so the sound should simply play now.
    private func gridSlot(every n: Int = 1) -> (host: UInt64, step: Int)? {
        guard musicIsAudible, let musicStart else { return nil }
        let elapsed = CACurrentMediaTime() + 0.012 - musicStart
        guard elapsed > 0 else { return nil }
        let loop = SoundDesign.loopSeconds
        let laps = (elapsed / loop).rounded(.down)
        let within = elapsed - laps * loop
        let steps = SoundDesign.bars * SoundDesign.stepsPerBar
        var step = Int((within / SoundDesign.stepSeconds).rounded(.down))
        step -= step % n
        while step < steps && SoundDesign.time(ofStep: step) < within { step += n }
        var time = musicStart + laps * loop
        if step >= steps {
            time += loop
            step = 0
        }
        time += SoundDesign.time(ofStep: step)
        return (AVAudioTime.hostTime(forSeconds: time), step)
    }

    /// The chord sounding at a grid slot, or by the beat clock if the music
    /// cannot be heard.
    private func chord(at slot: (host: UInt64, step: Int)?) -> Int {
        if let slot { return SoundDesign.chord(atStep: slot.step) }
        return SoundDesign.chord(atStep: beatPosition().bar * SoundDesign.stepsPerBar)
    }

    // MARK: Effects

    /// Plays an effect now.
    public func play(_ effect: Effect, volume: Float = 1, pan: Float = 0) {
        schedule(effect, at: nil, volume: volume, pan: pan)
    }

    /// Plays an effect at a host time, or now if `host` is nil.
    private func schedule(_ effect: Effect, at host: UInt64?, volume: Float, pan: Float) {
        guard isSoundEnabled else { return }
        if let override = overrides[Self.overrideName(for: effect)] ?? fallbackOverride(for: effect) {
            override.player.volume = volume
            override.player.pan = pan
            override.player.scheduleBuffer(override.buffer, at: nil, options: .interrupts)
            if !override.player.isPlaying { override.player.play() }
            return
        }
        guard let buffer = effectBuffers[effect], !hitVoices.isEmpty else { return }
        ensureRunning()
        let player: AVAudioPlayerNode
        let when = host.map { AVAudioTime(hostTime: $0) }
        let isWide = buffer.format.channelCount > 1
        if isWide {
            player = wideVoices[nextWideVoice]
            nextWideVoice = (nextWideVoice + 1) % wideVoices.count
        } else if host != nil {
            player = gridVoices[nextGridVoice]
            nextGridVoice = (nextGridVoice + 1) % gridVoices.count
        } else {
            player = hitVoices[nextHitVoice]
            nextHitVoice = (nextHitVoice + 1) % hitVoices.count
        }
        player.volume = volume
        // Wide sounds carry their own stereo picture.
        player.pan = isWide ? 0 : pan
        player.scheduleBuffer(buffer, at: when, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    /// A turn: the woodblock now, panned to the tapped side, and the next
    /// note of a little melody — climbing one way, falling the other, always
    /// in the chord — on the next sixteenth.
    public func playTurn(steps: Int) {
        let side: Float = steps > 0 ? -0.3 : 0.3
        play(.tap, volume: 0.9, pan: side)
        let rung = melody.next(steps: steps, at: CACurrentMediaTime())
        let slot = gridSlot()
        let note = SoundDesign.turnNote(chord: chord(at: slot), rung: rung)
        schedule(.turn(note: note), at: slot?.host, volume: 0.8, pan: side * 0.6)
    }

    /// A clear: the impact now, panned to where it happened, and the score
    /// sting — brass and glockenspiel in the chord — on the next sixteenth,
    /// with a crash if the cluster was big.
    public func playClear(chain: Int, count: Int, pan: Float) {
        let level = min(max(chain, 1), SoundDesign.maxChainVoicing)
        play(.clear(chain: level), volume: 1, pan: pan)
        let slot = gridSlot()
        schedule(.stab(chain: level, chord: chord(at: slot)), at: slot?.host, volume: 0.85, pan: pan * 0.5)
        if count >= 5 { schedule(.whoosh, at: slot?.host, volume: 0.8, pan: pan) }
    }

    // MARK: Overrides

    nonisolated static func overrideName(for effect: Effect) -> String {
        switch effect {
        case .tap:                  return "tap"
        case .turn:                 return "turn"
        case .land:                 return "land"
        case .clear(let chain):     return chain > 1 ? "chain" : "clear"
        case .stab:                 return "stab"
        case .whoosh:               return "whoosh"
        case .lapse:                return "lapse"
        case .levelCleared:         return "levelCleared"
        case .fail:                 return "overflow"
        case .ui:                   return "ui"
        case .enter:                return "enter"
        case .back:                 return "back"
        case .tick:                 return "tick"
        case .stamp:                return "stamp"
        case .best:                 return "best"
        }
    }

    nonisolated static let overrideNames = ["tap", "turn", "land", "clear", "chain", "stab", "whoosh",
                                            "lapse", "levelCleared", "overflow", "ui", "enter", "back",
                                            "tick", "stamp", "best"]

    /// A bundled `clear` stands in for `chain` if there is no `chain` file.
    private func fallbackOverride(for effect: Effect) -> (player: AVAudioPlayerNode, buffer: AVAudioPCMBuffer)? {
        if case .clear = effect { return overrides["clear"] }
        return nil
    }

    private func loadOverrides() {
        for name in Self.overrideNames {
            guard let buffer = Self.loadFile(named: name) else { continue }
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: effectsBus, format: buffer.format)
            overrides[name] = (player, buffer)
        }
        if let buffer = Self.loadFile(named: "music") {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: musicBus, format: buffer.format)
            musicOverride = (player, buffer)
        }
    }

    private static let extensions = ["wav", "caf", "m4a", "mp3", "aiff"]

    private static func loadFile(named name: String) -> AVAudioPCMBuffer? {
        var found: URL?
        for ext in extensions {
            found = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Sounds")
                ?? Bundle.main.url(forResource: name, withExtension: ext)
            if found != nil { break }
        }
        guard let url = found,
              let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                            frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil else { return nil }
        return buffer
    }

    // MARK: Lifecycle

    private func observeLifecycle() {
        let centre = NotificationCenter.default
        #if canImport(UIKit)
        centre.addObserver(forName: UIApplication.willResignActiveNotification,
                           object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AudioManager.shared.engine.pause() }
        }
        centre.addObserver(forName: UIApplication.didBecomeActiveNotification,
                           object: nil, queue: .main) { _ in
            // Restart rather than resume: a resumed loop would have drifted
            // from the clock while the app was away. Start the engine first:
            // `startMusic` does nothing until the stems are rendered, and the
            // effects need the engine either way.
            MainActor.assumeIsolated {
                let manager = AudioManager.shared
                manager.refreshOtherAudio()
                manager.ensureRunning()
                manager.startMusic()
            }
        }
        #endif
        #if os(iOS)
        // A call, an alarm or Siri stops the engine. Pick the music back up
        // when the interruption ends, instead of waiting for a relaunch.
        centre.addObserver(forName: AVAudioSession.interruptionNotification,
                           object: nil, queue: .main) { note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard let raw, AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            MainActor.assumeIsolated {
                let manager = AudioManager.shared
                manager.refreshOtherAudio()
                manager.ensureRunning()
                manager.startMusic()
            }
        }
        centre.addObserver(forName: AVAudioSession.silenceSecondaryAudioHintNotification,
                           object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                AudioManager.shared.refreshOtherAudio()
            }
        }
        #endif
        centre.addObserver(forName: .AVAudioEngineConfigurationChange,
                           object: engine, queue: .main) { _ in
            MainActor.assumeIsolated {
                AudioManager.shared.ensureRunning()
                AudioManager.shared.startMusic()
            }
        }
    }
}
