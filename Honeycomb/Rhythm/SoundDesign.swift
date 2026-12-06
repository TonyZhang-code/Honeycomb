import Foundation

/// Every sound in the game, as a recipe.
///
/// The ideas are the ones successful rhythm games are built on:
///
/// - **Everything the player triggers is in the music.** A tap plays a dry
///   tick at once — the hit sound, for feel — and a plucked note from the
///   chord that is sounding, placed on the next sixteenth of the track, the
///   way Lumines and Tetris Effect fold the player into the song. A clear
///   does the same with an impact and a chord stab.
/// - **Hits are percussion first, pitch second.** Woodblock, clap, kick:
///   transients carry timing; tone only decorates.
/// - **Nothing is dry.** Every sound happens in a room, and the music is in
///   stereo, with swing, velocity and a groove that leaves space.
///
/// The backing track is an eight-bar loop in three stems that always play in
/// lock-step; the game raises and lowers each stem as the run heats up.
///
/// To change the sound of the game, change the numbers here. To replace a
/// sound outright, drop a file into `Sounds/` (see `AudioManager`).
public struct SoundDesign {

    // MARK: Tunables

    /// Tempo of the backing track. The renderer pulses on this beat too.
    public static let bpm: Double = 124
    /// Bars in one pass of the loop: the progression twice.
    public static let bars = 8
    public static let stepsPerBar = 16
    /// How late the off sixteenths land, as a fraction of a sixteenth. A
    /// little swing is the difference between a groove and a sequencer.
    public static let swing = 0.14
    /// Clears climb one chord inversion per chain link, up to this many.
    public static let maxChainVoicing = 6
    /// The rungs of the chord ladder a run of turns walks.
    public static let turnSteps: ClosedRange<Int> = 0...8

    public static var clock: BeatClock { BeatClock(bpm: bpm) }
    public static var loopSeconds: Double { clock.secondsPerBar * Double(bars) }
    public static var stepSeconds: Double { clock.secondsPerBeat / 4 }

    /// When sixteenth `step` sounds, counted from the top of the loop, with
    /// the swing applied to the off sixteenths.
    public static func time(ofStep step: Int) -> Double {
        Double(step) * stepSeconds + (step % 2 != 0 ? swing * stepSeconds : 0)
    }

    /// Which chord of `MusicTheory.progression` sounds at sixteenth `step`.
    public static func chord(atStep step: Int) -> Int {
        let bar = Int((Double(step) / Double(stepsPerBar)).rounded(.down))
        let count = MusicTheory.progression.count
        return ((bar % count) + count) % count
    }

    /// The note a turn plays: rung `rung` of the ladder for `chord`.
    public static func turnNote(chord: Int, rung: Int) -> Int {
        let ladder = MusicTheory.ladder(chord: chord, count: turnSteps.count)
        return ladder[min(max(rung, 0), ladder.count - 1)]
    }

    /// Every note a turn can play, over every chord.
    public static var turnNotes: [Int] {
        var notes = Set<Int>()
        for chord in MusicTheory.progression.indices {
            notes.formUnion(MusicTheory.ladder(chord: chord, count: turnSteps.count))
        }
        return notes.sorted()
    }

    public let sampleRate: Double

    public init(sampleRate: Double) {
        self.sampleRate = sampleRate
    }

    // MARK: Helpers

    private func frequency(_ midi: Int) -> Double { MusicTheory.frequency(ofMIDINote: midi) }
    private var step: Double { Self.stepSeconds }
    private var beat: Double { Self.clock.secondsPerBeat }

    /// The time of sixteenth `s` of bar `bar`.
    private func at(_ bar: Int, _ s: Int) -> Double {
        Self.time(ofStep: bar * Self.stepsPerBar + s)
    }

    private func loopTrack() -> Track {
        Track(seconds: Self.loopSeconds, sampleRate: sampleRate, wraps: true)
    }

    private func loopStereo() -> StereoTrack {
        StereoTrack(seconds: Self.loopSeconds, sampleRate: sampleRate, wraps: true)
    }

    /// Renders a voice once, for placing many times.
    private func oneShot(_ seconds: Double, _ voice: (Double) -> Double) -> [Float] {
        var track = Track(seconds: seconds, sampleRate: sampleRate)
        track.add(at: 0, duration: seconds, voice)
        track.fadeOut(seconds: 0.004)
        return track.samples
    }

    // MARK: Music

    /// The backing track's stems.
    public enum Layer: Int, CaseIterable, Sendable {
        /// Kick, bass, keys and pad: the floor everything stands on.
        case core
        /// Hats, shaker, claps and the fill: comes in as the run speeds up.
        case drive
        /// The lead hook and a plucked arpeggio: the reward, for chains and
        /// the late game.
        case sparkle
    }

    /// One stem, left and right.
    public func render(_ layer: Layer) -> (left: [Float], right: [Float]) {
        let track: StereoTrack
        switch layer {
        case .core:    track = renderCore()
        case .drive:   track = renderDrive()
        case .sparkle: track = renderSparkle()
        }
        return (track.left.samples, track.right.samples)
    }

    /// Finishes a stem: a little saturation for glue, then headroom.
    private func master(_ track: inout StereoTrack, drive: Double, peak: Double = 0.78) {
        track.normalize(to: 0.95)
        track.softClip(drive: drive)
        track.normalize(to: peak)
    }

    private func renderCore() -> StereoTrack {
        let kickSound = oneShot(0.5, kickVoice())
        var kick = loopTrack()
        for b in 0..<(Self.bars * 4) { kick.place(kickSound, at: Double(b) * beat) }

        // The bass steps round the kick: off-beat roots, octave jumps and a
        // pickup into each half bar. Funk, not a drone.
        let bassLine: [(step: Int, interval: Int, length: Int, velocity: Double)] = [
            (2, 0, 2, 1), (5, 0, 1, 0.55), (6, 12, 1, 0.8),
            (10, 0, 2, 0.95), (13, 7, 1, 0.6), (14, 12, 2, 0.85),
        ]
        var bass = loopTrack()
        for bar in 0..<Self.bars {
            let root = MusicTheory.roots[bar % MusicTheory.roots.count]
            for note in bassLine {
                let length = Double(note.length) * step * 0.85
                bass.add(at: at(bar, note.step), duration: length + 0.06, gain: note.velocity,
                         bassVoice(midi: root + note.interval, length: length))
            }
        }

        // Electric-piano comping on the off-beats, low notes left and high
        // notes right, the way a keyboard sits in a mix.
        let comp: [(step: Int, length: Int, velocity: Double)] = [
            (0, 3, 0.8), (3, 2, 0.55), (6, 4, 0.75), (11, 2, 0.55), (14, 2, 0.65),
        ]
        var keysLow = loopTrack()
        var keysHigh = loopTrack()
        for bar in 0..<Self.bars {
            let chord = MusicTheory.progression[bar % MusicTheory.progression.count].map { $0 + 12 }
            for hit in comp {
                let length = Double(hit.length) * step
                keysLow.add(at: at(bar, hit.step), duration: length + 0.14, gain: hit.velocity,
                            pianoVoice(midis: Array(chord.prefix(2)), length: length, velocity: hit.velocity))
                keysHigh.add(at: at(bar, hit.step), duration: length + 0.14, gain: hit.velocity,
                             pianoVoice(midis: Array(chord.suffix(2)), length: length, velocity: hit.velocity))
            }
        }

        // A soft pad under it all, detuned differently left and right.
        var padLeft = loopTrack()
        var padRight = loopTrack()
        for bar in 0..<Self.bars {
            let start = Double(bar) * Self.clock.secondsPerBar
            let chord = MusicTheory.progression[bar % MusicTheory.progression.count].map { $0 + 12 }
            let length = Self.clock.secondsPerBar
            padLeft.add(at: start, duration: length + 0.5, gain: 0.25,
                        padVoice(chord: chord, length: length, detuneCents: -9))
            padRight.add(at: start, duration: length + 0.5, gain: 0.25,
                         padVoice(chord: chord, length: length, detuneCents: 9))
        }

        // Side-chain: everything under the kick breathes with it.
        bass.duck(everySeconds: beat, depth: 0.55, recovery: 0.09)
        keysLow.duck(everySeconds: beat, depth: 0.3, recovery: 0.12)
        keysHigh.duck(everySeconds: beat, depth: 0.3, recovery: 0.12)
        padLeft.duck(everySeconds: beat, depth: 0.65, recovery: 0.17)
        padRight.duck(everySeconds: beat, depth: 0.65, recovery: 0.17)

        var mix = loopStereo()
        mix.add(kick, gain: 1)
        mix.add(bass, gain: 0.55)
        mix.add(keysLow, gain: 0.2, pan: -0.35)
        mix.add(keysHigh, gain: 0.2, pan: 0.35)
        mix.add(left: padLeft.samples, right: padRight.samples, gain: 0.5)

        var send = keysLow
        send.mix(keysHigh)
        send.mix(padLeft, gain: 0.6)
        mix.addReverb(of: send, Reverb(room: 0.72, damping: 0.45), send: 1.4)
        master(&mix, drive: 1.5)
        return mix
    }

    private func renderDrive() -> StereoTrack {
        let closed = oneShot(0.1, metalVoice(decay: 0.026, pitch: 1.7, seed: 0xC105))
        let open = oneShot(0.42, metalVoice(decay: 0.15, pitch: 1.7, seed: 0x0FE7))
        let clap = oneShot(0.45, clapVoice(seed: 0xC1A9))
        let snare = oneShot(0.25, snareVoice(seed: 0x5AE7))
        let shaker = oneShot(0.07, shakerVoice(seed: 0x5AA4))
        let crash = oneShot(1.6, metalVoice(decay: 0.75, pitch: 3.1, seed: 0xC7A5))

        var hats = loopTrack()
        var shakers = loopTrack()
        var claps = loopTrack()
        var feel = NoiseSource(seed: 0xFEE1)
        for bar in 0..<Self.bars {
            for s in 0..<Self.stepsPerBar {
                let t = at(bar, s)
                // A little velocity drift, so no two bars are machine-identical.
                let human = 1 + 0.12 * feel.next()
                switch s % 4 {
                case 0:  hats.place(closed, at: t, gain: 0.5 * human)
                case 2:  hats.place(open, at: t, gain: 0.4 * human)
                case 1:  hats.place(closed, at: t, gain: 0.18 * human)
                default: hats.place(closed, at: t, gain: 0.3 * human)
                }
                shakers.place(shaker, at: t, gain: (s % 2 == 1 ? 0.28 : 0.14) * human)
                if s == 4 || s == 12 { claps.place(clap, at: t, gain: 0.9) }
            }
        }
        // A ghost note to lean into bar five, and a roll into the top.
        claps.place(snare, at: at(3, 15), gain: 0.22)
        for s in 8..<Self.stepsPerBar {
            claps.place(snare, at: at(Self.bars - 1, s), gain: 0.22 + 0.07 * Double(s - 8))
        }
        var crashes = loopTrack()
        crashes.place(crash, at: 0, gain: 0.3)

        var mix = loopStereo()
        mix.add(hats, gain: 0.75, pan: 0.25)
        mix.add(shakers, gain: 0.6, pan: -0.4)
        mix.add(claps, gain: 1)
        mix.add(crashes, gain: 0.8, pan: 0.1)
        var send = claps
        send.mix(crashes, gain: 0.5)
        mix.addReverb(of: send, Reverb(room: 0.62, damping: 0.5), send: 1.2)
        // Drums are all transient; a harder clip tames the clap's peak so
        // the stem has body at the same ceiling.
        master(&mix, drive: 2.2)
        return mix
    }

    /// The hook: an eight-bar line in the pentatonic, call in bars 1–4 and a
    /// climbing answer in bars 7–8. (bar, step, note, length in sixteenths)
    static let hook: [(bar: Int, step: Int, note: Int, length: Int)] = [
        (0, 0, 81, 3), (0, 3, 79, 1), (0, 4, 76, 2), (0, 7, 79, 2), (0, 10, 81, 2), (0, 12, 84, 4),
        (1, 0, 81, 2), (1, 2, 79, 2), (1, 4, 76, 3), (1, 7, 74, 1), (1, 8, 76, 4), (1, 14, 72, 2),
        (2, 0, 76, 3), (2, 3, 79, 1), (2, 4, 81, 2), (2, 6, 79, 2), (2, 8, 76, 2), (2, 10, 74, 2), (2, 12, 76, 4),
        (3, 0, 72, 2), (3, 2, 74, 2), (3, 4, 76, 6), (3, 12, 69, 2), (3, 14, 72, 2),
        (4, 0, 81, 3), (4, 3, 79, 1), (4, 4, 76, 2), (4, 7, 79, 2), (4, 10, 81, 2), (4, 12, 84, 4),
        (5, 0, 81, 2), (5, 2, 79, 2), (5, 4, 76, 3), (5, 7, 74, 1), (5, 8, 76, 4), (5, 14, 79, 2),
        (6, 0, 84, 2), (6, 2, 81, 2), (6, 4, 84, 2), (6, 6, 86, 2), (6, 8, 88, 4), (6, 12, 86, 2), (6, 14, 84, 2),
        (7, 0, 81, 4), (7, 4, 79, 2), (7, 6, 76, 2), (7, 8, 81, 6),
    ]

    private func renderSparkle() -> StereoTrack {
        var lead = loopTrack()
        for note in Self.hook {
            let length = Double(note.length) * step
            lead.add(at: at(note.bar, note.step), duration: length + 0.35, gain: 0.8,
                     leadVoice(midi: note.note, length: length))
        }

        // Plucked sixteenths through the chord in the second half, panned
        // from side to side.
        var arpLeft = loopTrack()
        var arpRight = loopTrack()
        let pattern = [0, 2, 1, 3, 2, 1, 3, 2]
        for bar in 4..<Self.bars {
            let ladder = MusicTheory.ladder(chord: bar % MusicTheory.progression.count, from: 72, count: 4)
            for s in 0..<Self.stepsPerBar {
                let midi = ladder[pattern[s % pattern.count]]
                let string = PluckedString(frequency: frequency(midi), sampleRate: sampleRate,
                                           brightness: 0.45, sustain: 0.35,
                                           seed: UInt64(bar * 16 + s + 1) &* 0x9E3779B1)
                let gain = s % 4 == 0 ? 0.5 : 0.32
                if s % 2 == 0 {
                    arpLeft.add(at: at(bar, s), duration: 0.3, gain: gain) { _ in string.next() }
                } else {
                    arpRight.add(at: at(bar, s), duration: 0.3, gain: gain) { _ in string.next() }
                }
            }
        }

        lead.duck(everySeconds: beat, depth: 0.2, recovery: 0.1)
        var mix = loopStereo()
        mix.add(lead, gain: 0.7)
        // A dotted-eighth ping-pong: the classic way to make a lead shimmer.
        mix.addPingPong(of: lead, delay: 3 * step, feedback: 0.38, mix: 0.3)
        mix.add(arpLeft, gain: 0.3, pan: -0.55)
        mix.add(arpRight, gain: 0.3, pan: 0.55)
        var send = lead
        send.mix(arpLeft, gain: 0.5)
        send.mix(arpRight, gain: 0.5)
        mix.addReverb(of: send, Reverb(room: 0.8, damping: 0.35), send: 1.5)
        // The reward sits under the floor, not on top of it.
        master(&mix, drive: 1.2, peak: 0.55)
        return mix
    }

    // MARK: Instruments

    /// A house kick: a sine whose pitch drops fast from 165 Hz to 48 Hz, a
    /// click on the front, and saturation so a phone speaker can play it.
    private func kickVoice() -> (Double) -> Double {
        { t in
            let tau = 0.028
            let phase = 2 * Double.pi * (48 * t + (165 - 48) * tau * (1 - exp(-t / tau)))
            let body = sin(phase) * exp(-t / 0.3)
            let click = sin(2 * .pi * 2600 * t) * exp(-t / 0.0025) * 0.3
            return tanh(body * 2.2) * 0.9 + click
        }
    }

    /// A short low boom, for impacts rather than the groove.
    private func boomVoice(from high: Double, to low: Double, decay: Double) -> (Double) -> Double {
        { t in
            let tau = 0.018
            let phase = 2 * Double.pi * (low * t + (high - low) * tau * (1 - exp(-t / tau)))
            return tanh(sin(phase) * exp(-t / decay) * 2.4)
        }
    }

    /// A synth bass: saw and square through a resonant low-pass whose cutoff
    /// snaps open on each note and closes, plus the sine fundamental so the
    /// note still has a floor on small speakers.
    private func bassVoice(midi: Int, length: Double) -> (Double) -> Double {
        let f = frequency(midi)
        let filter = SVF(sampleRate: sampleRate)
        let saw = Wavetable.saw
        let square = Wavetable.square
        return { t in
            let gate = t < length ? 1 : max(0, 1 - (t - length) / 0.03)
            let amp = min(1, t / 0.003) * (0.55 + 0.45 * exp(-t / 0.12)) * gate
            let raw = saw.value(atPhase: f * t) * 0.6 + square.value(atPhase: f * 1.003 * t) * 0.4
            let cutoff = 180 + 2400 * exp(-t / 0.07)
            let body = filter.lowPass(raw, cutoff: cutoff, q: 2.2)
            return (body * 0.9 + sin(2 * .pi * f * t) * 0.5) * amp
        }
    }

    /// An electric piano in the FM manner: a 1:1 pair for the body, whose
    /// brightness falls away as the note rings, and a fleeting high partial
    /// for the bark of the tine.
    private func pianoVoice(midis: [Int], length: Double, velocity: Double) -> (Double) -> Double {
        let fs = midis.map { frequency($0) }
        return { t in
            let gate = t < length ? 1 : max(0, 1 - (t - length) / 0.12)
            let amp = Envelope.strike(t, attack: 0.002, decay: 0.9) * gate
            let index = (0.8 + 1.2 * velocity) * exp(-t / 0.3) + 0.15
            let bark = exp(-t / 0.012) * 0.22 * velocity
            var sum = 0.0
            for f in fs {
                let w = 2 * Double.pi * f * t
                sum += sin(w + sin(w) * index) + sin(w * 14) * bark
            }
            return sum * amp
        }
    }

    /// A whole chord of pad at once: the filter is linear, so one filter on
    /// the sum sounds the same as one per note, for a quarter of the work.
    private func padVoice(chord: [Int], length: Double, detuneCents: Double) -> (Double) -> Double {
        let detune = pow(2, detuneCents / 1200)
        let fs = chord.map { frequency($0) * detune }
        let table = Wavetable.softSaw
        let filter = SVF(sampleRate: sampleRate)
        return { t in
            let env = Envelope.swell(t, attack: 0.3, hold: max(0, length - 0.3), release: 0.5)
            var raw = 0.0
            for f in fs {
                raw += table.value(atPhase: f * t) * 0.7 + table.value(atPhase: f * 2.002 * t) * 0.3
            }
            return filter.lowPass(raw, cutoff: 1500, q: 0.6) * env
        }
    }

    /// The lead: an FM pluck that starts bright and mellows, a saw an octave
    /// down for body, and a touch of vibrato on the long notes.
    private func leadVoice(midi: Int, length: Double) -> (Double) -> Double {
        let f = frequency(midi)
        let body = Wavetable.softSaw
        return { t in
            let gate = t < length ? 1 : max(0, 1 - (t - length) / 0.08)
            let amp = min(1, t / 0.003) * (0.35 + 0.65 * exp(-t / 0.16)) * gate
            let vibrato = t > 0.18 ? 0.003 * sin(2 * .pi * 5.5 * t) * min(1, (t - 0.18) / 0.2) : 0
            let phase = f * t * (1 + vibrato)
            let index = 2.2 * exp(-t / 0.08) + 0.4
            let carrier = sin(2 * .pi * phase + sin(2 * .pi * 2 * phase) * index)
            return (carrier + body.value(atPhase: phase * 0.5) * 0.18) * amp
        }
    }

    /// A supersaw stab: five detuned saws through a low-pass that snaps
    /// open and closes — the future-bass chord.
    /// Every note shares one filter sweep, so the chord is summed first and
    /// filtered once.
    private func supersawVoice(midis: [Int], length: Double, sustain: Double = 0.55,
                               brightness: Double = 5200, closing: Double = 0.09) -> (Double) -> Double {
        let detunes = [-0.11, -0.05, 0, 0.05, 0.11].map { pow(2, $0 / 12) }
        let offsets = [0.13, 0.71, 0, 0.42, 0.88]
        var rates: [Double] = []
        var phases: [Double] = []
        for midi in midis {
            for v in 0..<5 {
                rates.append(frequency(midi) * detunes[v])
                phases.append(offsets[v])
            }
        }
        let voices = rates.count
        let saw = Wavetable.saw
        let filter = SVF(sampleRate: sampleRate)
        return { t in
            var sum = 0.0
            var v = 0
            while v < voices {
                sum += saw.value(atPhase: rates[v] * t + phases[v])
                v += 1
            }
            let gate = t < length ? 1 : max(0, 1 - (t - length) / 0.14)
            let env = min(1, t / 0.002) * (sustain + (1 - sustain) * exp(-t / 0.06)) * gate
            let cutoff = 700 + brightness * exp(-t / closing)
            return filter.lowPass(sum / 5, cutoff: cutoff, q: 0.9) * env
        }
    }

    /// A short FM bell, for sparkle on top of chords.
    private func bellVoice(midi: Int, decay: Double, brightness: Double = 2) -> (Double) -> Double {
        let f = frequency(midi)
        return { t in
            let index = brightness * exp(-t / 0.05)
            let carrier = sin(2 * .pi * f * t + sin(2 * .pi * f * 3.5 * t) * index)
            return carrier * Envelope.strike(t, attack: 0.0015, decay: decay)
        }
    }

    /// Metal: six square waves at the inharmonic ratios of the 808's cymbal
    /// circuit, through a band-pass and a high-pass. Short, it is a hat;
    /// long and pitched up, a crash.
    private func metalVoice(decay: Double, pitch: Double, seed: UInt64) -> (Double) -> Double {
        let freqs = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0].map { $0 * pitch }
        var noise = NoiseSource(seed: seed)
        let band = SVF(sampleRate: sampleRate)
        let high = SVF(sampleRate: sampleRate)
        return { t in
            var sum = 0.0
            for f in freqs { sum += sin(2 * .pi * f * t) >= 0 ? 1 : -1 }
            let raw = sum / 6 * 0.7 + noise.next() * 0.3
            let shaped = high.highPass(band.bandPass(raw, cutoff: 9500, q: 0.7), cutoff: 6800)
            return shaped * Envelope.strike(t, attack: 0.0005, decay: decay)
        }
    }

    /// Hands that do not quite agree: three quick bursts of band-passed noise
    /// and a tail, over a little snare body.
    private func clapVoice(seed: UInt64) -> (Double) -> Double {
        var noise = NoiseSource(seed: seed)
        let band = SVF(sampleRate: sampleRate)
        let offsets = [0.0, 0.009, 0.018]
        return { t in
            var env = 0.0
            for offset in offsets where t >= offset {
                env = max(env, exp(-(t - offset) / 0.0035))
            }
            if t >= 0.022 { env = max(env, exp(-(t - 0.022) / 0.11) * 0.65) }
            let hands = band.bandPass(noise.next(), cutoff: 1350, q: 1.1) * env * 2.2
            let body = sin(2 * .pi * 190 * t) * exp(-t / 0.04) * 0.3
            return hands + body
        }
    }

    private func snareVoice(seed: UInt64) -> (Double) -> Double {
        var noise = NoiseSource(seed: seed)
        let high = SVF(sampleRate: sampleRate)
        return { t in
            let tone = sin(2 * .pi * (200 - 30 * min(1, t / 0.05)) * t) * exp(-t / 0.05) * 0.6
            let rattle = high.highPass(noise.next(), cutoff: 2500) * exp(-t / 0.07)
            return tone + rattle
        }
    }

    private func shakerVoice(seed: UInt64) -> (Double) -> Double {
        var noise = NoiseSource(seed: seed)
        let band = SVF(sampleRate: sampleRate)
        return { t in
            band.bandPass(noise.next(), cutoff: 8200, q: 1.4) * Envelope.strike(t, attack: 0.004, decay: 0.022) * 2
        }
    }

    /// Resonators struck by a short burst of noise: wood, if the Qs are high
    /// and the partials do not line up.
    private func knockVoice(partials: [(frequency: Double, q: Double, gain: Double)],
                            burst: Double, seed: UInt64) -> (Double) -> Double {
        var noise = NoiseSource(seed: seed)
        let filters = partials.map { _ in SVF(sampleRate: sampleRate) }
        return { t in
            let excite = t < burst ? noise.next() * (1 - t / burst) : 0
            var sum = 0.0
            for (i, p) in partials.enumerated() {
                sum += filters[i].bandPass(excite, cutoff: p.frequency, q: p.q) * p.gain
            }
            return sum
        }
    }

    /// Noise through a comb whose delay sweeps from `from` Hz to `to` Hz:
    /// the ring of a blade on its scabbard.
    private func scrapeVoice(from: Double, to: Double, over sweep: Double, feedback: Double,
                             seed: UInt64) -> (Double) -> Double {
        var noise = NoiseSource(seed: seed)
        let comb = SweepComb(maxDelaySamples: Int(sampleRate / min(from, to)) + 4)
        let high = SVF(sampleRate: sampleRate)
        let rate = sampleRate
        return { t in
            let p = min(1, t / sweep)
            let pitch = from * pow(to / from, p)
            let ringing = comb.run(noise.next() * 0.25, delay: rate / pitch, feedback: feedback)
            return high.highPass(ringing, cutoff: 500)
        }
    }

    // MARK: Broadcast instruments

    /// A pip: a sine struck clean and let go fast, with a trace of the octave
    /// so it carries on a phone speaker. A news bulletin's time signal is the
    /// purest version of this; a hint of upward glide keeps it from sounding
    /// like a test tone.
    private func pipVoice(frequency f: Double, decay: Double, glide: Double = 0.012) -> (Double) -> Double {
        { t in
            // Integral of a pitch that starts `glide` low and settles in 8 ms.
            let phase = f * (t - glide * 0.008 * (1 - exp(-t / 0.008)))
            let env = min(1, t / 0.0012) * exp(-t / decay)
            return (sin(2 * .pi * phase) + 0.1 * sin(4 * .pi * phase)) * env
        }
    }

    /// Brass the way a synth section plays it: saws whose filter opens a
    /// moment after the note starts, and whose pitch scoops up into the
    /// note from a little flat, with a breath of air on the front.
    private func brassVoice(midis: [Int], length: Double, brightness: Double = 3000,
                            sustain: Double = 0.7, seed: UInt64 = 0xB4A55) -> (Double) -> Double {
        var rates: [Double] = []
        for midi in midis {
            rates.append(frequency(midi) * pow(2, -6.0 / 1200))
            rates.append(frequency(midi) * pow(2, 6.0 / 1200))
        }
        let voices = rates.count
        let saw = Wavetable.saw
        let filter = SVF(sampleRate: sampleRate)
        let air = SVF(sampleRate: sampleRate)
        var noise = NoiseSource(seed: seed)
        return { t in
            // Integral of a pitch that starts 1.2 % flat and settles in 30 ms.
            let warped = t - 0.012 * 0.03 * (1 - exp(-t / 0.03))
            var sum = 0.0
            var v = 0
            while v < voices {
                sum += saw.value(atPhase: rates[v] * warped + Double(v) * 0.37)
                v += 1
            }
            let gate = t < length ? 1 : max(0, 1 - (t - length) / 0.09)
            let env = (1 - exp(-t / 0.014)) * (sustain + (1 - sustain) * exp(-t / 0.12)) * gate
            let open = (1 - exp(-t / 0.022)) * (0.5 + 0.5 * exp(-t / 0.25))
            let body = filter.lowPass(sum / Double(voices), cutoff: 320 + brightness * open, q: 1.1)
            let breath = air.highPass(noise.next(), cutoff: 3000) * exp(-t / 0.02) * 0.06
            return (body + breath) * env
        }
    }

    /// A timpani: the drum's inharmonic modes, the pitch settling as the
    /// head relaxes, and the felt of the stick.
    private func timpaniVoice(midi: Int, decay: Double = 0.9, seed: UInt64) -> (Double) -> Double {
        let f = frequency(midi)
        let modes: [(ratio: Double, gain: Double, decay: Double)] = [
            (1, 1, 1), (1.504, 0.5, 0.6), (1.742, 0.35, 0.5), (2.0, 0.25, 0.4), (2.245, 0.15, 0.3),
        ]
        var noise = NoiseSource(seed: seed)
        let felt = SVF(sampleRate: sampleRate)
        return { t in
            let bend = 1 + 0.025 * exp(-t / 0.05)
            var sum = 0.0
            for mode in modes {
                sum += sin(2 * .pi * f * mode.ratio * bend * t) * mode.gain * exp(-t / (decay * mode.decay))
            }
            let stick = felt.bandPass(noise.next(), cutoff: 850, q: 0.8) * exp(-t / 0.01) * 0.7
            return sum * min(1, t / 0.002) * 0.6 + stick
        }
    }

    /// A glockenspiel bar: a bright strike and the bar's own stretched
    /// partials, the high ones dying first. Partials past the top of the
    /// sample rate are left out rather than folded back down.
    private func glockVoice(midi: Int, decay: Double = 0.9) -> (Double) -> Double {
        let f = frequency(midi)
        let limit = sampleRate * 0.45
        let partials = [(1.0, 1.0, 1.0), (2.756, 0.3, 0.32), (5.404, 0.12, 0.14), (8.933, 0.05, 0.07)]
            .filter { f * $0.0 < limit }
        return { t in
            var sum = 0.0
            for p in partials { sum += sin(2 * .pi * f * p.0 * t) * p.1 * exp(-t / (decay * p.2)) }
            return sum * min(1, t / 0.0006)
        }
    }

    /// A one-shot built in stereo: each layer has its place in the field,
    /// and all of them share one room.
    private struct Wide {
        var mix: StereoTrack
        var send: Track
        let seconds: Double
        let sampleRate: Double

        init(seconds: Double, sampleRate: Double) {
            self.seconds = seconds
            self.sampleRate = sampleRate
            mix = StereoTrack(seconds: seconds, sampleRate: sampleRate)
            send = Track(seconds: seconds, sampleRate: sampleRate)
        }

        mutating func add(at start: Double, duration: Double, gain: Double = 1, pan: Double = 0,
                          send amount: Double = 1, _ voice: (Double) -> Double) {
            var dry = Track(seconds: seconds, sampleRate: sampleRate)
            dry.add(at: start, duration: duration, gain: gain, voice)
            mix.add(dry, pan: pan)
            if amount > 0 { send.mix(dry, gain: amount) }
        }

        mutating func place(_ sound: [Float], at start: Double, gain: Double = 1, pan: Double = 0,
                            send amount: Double = 1) {
            var dry = Track(seconds: seconds, sampleRate: sampleRate)
            dry.place(sound, at: start, gain: gain)
            mix.add(dry, pan: pan)
            if amount > 0 { send.mix(dry, gain: amount) }
        }

        func finished(_ reverb: Reverb, wet: Double, peak: Double) -> [[Float]] {
            var out = mix
            out.addReverb(of: send, reverb, send: wet)
            out.normalize(to: peak)
            out.fadeOut(seconds: 0.012)
            return [out.left.samples, out.right.samples]
        }
    }

    private func wide(_ seconds: Double) -> Wide { Wide(seconds: seconds, sampleRate: sampleRate) }

    // MARK: Effects

    /// Everything the player can trigger.
    public enum Effect: Hashable, Sendable {
        /// The dry tick under every turn, played the instant the finger lands.
        case tap
        /// A turn's note (MIDI), plucked on the next sixteenth.
        case turn(note: Int)
        /// A cell lodging.
        case land
        /// A cluster breaking: the impact, at once. `chain` 1 is a plain clear.
        case clear(chain: Int)
        /// The score landing: brass and a glockenspiel run from the chord
        /// that is sounding, on the next sixteenth.
        case stab(chain: Int, chord: Int)
        /// A crash, on a big cluster.
        case whoosh
        /// The chain window running out.
        case lapse
        case levelCleared
        case fail
        /// Menu buttons.
        case ui
        /// Committing to something: the draw of a blade, for starting a run.
        case enter
        /// Stepping back out of a screen.
        case back
        /// One step of the score counting up on the results screen; the
        /// rung climbs as the count does.
        case tick(rung: Int)
        /// The verdict landing on the results screen. Its swell starts
        /// `stampLead` seconds before the hit.
        case stamp(cleared: Bool)
        /// A new best.
        case best

        /// Wide sounds are rendered in stereo and play from the middle;
        /// the rest are mono and panned to where they happen on the board.
        public var isWide: Bool {
            switch self {
            case .tap, .turn, .land, .clear, .lapse: return false
            default:                                  return true
            }
        }
    }

    /// Rungs of the results count-up.
    public static let tickRungs = 8
    /// How long the stamp's swell runs before the hit.
    public static let stampLead = 0.22

    /// The sounds the first touch needs, rendered before anything else.
    public static var essentialEffects: [Effect] {
        [.tap, .land, .ui, .enter, .back] + turnNotes.map { .turn(note: $0) }
            + (1...maxChainVoicing).map { .clear(chain: $0) }
    }

    /// Everything else.
    public static var secondaryEffects: [Effect] {
        var effects: [Effect] = []
        for chain in 1...maxChainVoicing {
            for chord in MusicTheory.progression.indices { effects.append(.stab(chain: chain, chord: chord)) }
        }
        effects += [.whoosh, .lapse, .levelCleared, .fail, .stamp(cleared: true), .stamp(cleared: false), .best]
        effects += (0..<tickRungs).map { .tick(rung: $0) }
        return effects
    }

    /// Every effect the game uses, for loading up front.
    public static var allEffects: [Effect] { essentialEffects + secondaryEffects }

    /// One channel for a mono effect, two (left, right) for a wide one.
    public func render(_ effect: Effect) -> [[Float]] {
        switch effect {
        case .tap:                      return mono(renderTap())
        case .turn(let note):           return mono(renderTurn(note: note))
        case .land:                     return mono(renderLand())
        case .clear(let chain):         return mono(renderClear(chain: chain))
        case .lapse:                    return mono(renderLapse())
        case let .stab(chain, chord):   return renderStab(chain: chain, chord: chord)
        case .whoosh:                   return renderCrash()
        case .levelCleared:             return renderLevelCleared()
        case .fail:                     return renderFail()
        case .ui:                       return renderUI()
        case .enter:                    return renderEnter()
        case .back:                     return renderBack()
        case .tick(let rung):           return renderTick(rung: rung)
        case .stamp(let cleared):       return renderStamp(cleared: cleared)
        case .best:                     return renderBest()
        }
    }

    private func mono(_ track: Track) -> [[Float]] {
        var track = track
        track.fadeOut(seconds: 0.01)
        return [track.samples]
    }

    /// Mixes a room into a mono one-shot.
    private func room(_ track: inout Track, _ reverb: Reverb, wet: Double) {
        let tail = track.reverberated(reverb)
        track.mix(tail, gain: wet)
    }

    // MARK: Board sounds (mono, panned)

    /// A woodblock: two resonators that do not line up, struck by a sliver
    /// of noise. Pure transient — the timing of the tap, not its pitch.
    private func renderTap() -> Track {
        var track = Track(seconds: 0.1, sampleRate: sampleRate)
        track.add(at: 0, duration: 0.1, knockVoice(partials: [(1180, 70, 1), (2560, 45, 0.55), (4300, 30, 0.2)],
                                                    burst: 0.0015, seed: 0x7A9))
        track.normalize(to: 0.5)
        return track
    }

    /// A plucked string from the chord under the tap, with a kalimba-like
    /// tine an octave up for shine.
    private func renderTurn(note: Int) -> Track {
        let f = frequency(note)
        var track = Track(seconds: 0.95, sampleRate: sampleRate)
        let string = PluckedString(frequency: f, sampleRate: sampleRate, brightness: 0.6, sustain: 0.8,
                                   seed: UInt64(note) &* 0x9E3779B1 &+ 7)
        track.add(at: 0, duration: 0.7) { t in
            string.next() * min(1, t / 0.0008) * (t > 0.55 ? max(0, 1 - (t - 0.55) / 0.15) : 1)
        }
        track.add(at: 0, duration: 0.4, gain: 0.25) { t in
            sin(2 * .pi * 2 * f * t + sin(2 * .pi * 7 * f * t) * 1.2 * exp(-t / 0.02))
                * Envelope.strike(t, attack: 0.001, decay: 0.08)
        }
        room(&track, Reverb(room: 0.55, damping: 0.5), wet: 0.9)
        track.normalize(to: 0.62)
        return track
    }

    /// A soft, low knock: a cell seating itself.
    private func renderLand() -> Track {
        var track = Track(seconds: 0.14, sampleRate: sampleRate)
        track.add(at: 0, duration: 0.14, knockVoice(partials: [(165, 6, 1), (410, 9, 0.35)],
                                                     burst: 0.006, seed: 0x1A4D))
        track.add(at: 0, duration: 0.1, gain: 0.35, boomVoice(from: 130, to: 75, decay: 0.035))
        var noise = NoiseSource(seed: 0x1A4E)
        let high = SVF(sampleRate: sampleRate)
        track.add(at: 0, duration: 0.004, gain: 0.25) { t in
            high.highPass(noise.next(), cutoff: 4000) * (1 - t / 0.004)
        }
        track.normalize(to: 0.42)
        return track
    }

    /// The break, on the frame it happens: a crisp edge, a low boom that
    /// drops in pitch, a snap of hands, and on longer chains a sizzle of
    /// metal. The tune comes a sixteenth later, with the stab.
    private func renderClear(chain: Int) -> Track {
        let level = min(max(chain, 1), Self.maxChainVoicing)
        var track = Track(seconds: 0.6, sampleRate: sampleRate)
        var edgeNoise = NoiseSource(seed: 0xC1E0)
        let edge = SVF(sampleRate: sampleRate)
        track.add(at: 0, duration: 0.002, gain: 0.55) { t in
            edge.highPass(edgeNoise.next(), cutoff: 5000) * (1 - t / 0.002)
        }
        track.add(at: 0, duration: 0.45, gain: 1,
                  boomVoice(from: 200, to: 50, decay: 0.1 + 0.014 * Double(level)))
        var noise = NoiseSource(seed: 0xC1EA)
        let band = SVF(sampleRate: sampleRate)
        track.add(at: 0, duration: 0.2, gain: 0.75) { t in
            var env = exp(-t / 0.003)
            if t >= 0.007 { env = max(env, exp(-(t - 0.007) / 0.04) * 0.7) }
            return band.bandPass(noise.next(), cutoff: 1900, q: 1.2) * env * 2
        }
        if level >= 2 {
            track.add(at: 0, duration: 0.2, gain: 0.1 + 0.05 * Double(level),
                      metalVoice(decay: 0.05 + 0.01 * Double(level), pitch: 2.2, seed: 0x5122))
        }
        room(&track, Reverb(room: 0.4, damping: 0.5), wet: 0.45)
        track.normalize(to: min(0.85, 0.6 + 0.04 * Double(level)))
        return track
    }

    /// The chain lost: two muted plucks, falling.
    private func renderLapse() -> Track {
        var track = Track(seconds: 0.55, sampleRate: sampleRate)
        for (i, midi) in [76, 69].enumerated() {
            let string = PluckedString(frequency: frequency(midi), sampleRate: sampleRate,
                                       brightness: 0.25, sustain: 0.35, seed: UInt64(0x1A95 + i))
            track.add(at: Double(i) * step, duration: 0.3) { _ in string.next() }
        }
        room(&track, Reverb(room: 0.5, damping: 0.6), wet: 0.6)
        track.normalize(to: 0.28)
        return track
    }

    // MARK: Score and ceremony (stereo)

    /// The score landing, in the manner of a news headline sting: a brass
    /// stab of the chord that is sounding, a glockenspiel running up through
    /// it from left to right, a felt-low root under it, all in a hall. Each
    /// chain link voices the brass a step higher and adds a bar to the run.
    private func renderStab(chain: Int, chord: Int) -> [[Float]] {
        let level = min(max(chain, 1), Self.maxChainVoicing)
        let ladder = MusicTheory.ladder(chord: chord, from: 60, count: 12)
        var voicing = (0..<4).map { ladder[min(ladder.count - 1, level - 1 + $0)] }
        if level >= 3 { voicing.append(MusicTheory.roots[chord % MusicTheory.roots.count] + 12) }
        let length = 0.11 + 0.015 * Double(level)

        var sound = wide(1.3)
        sound.add(at: 0, duration: 0.012, gain: 0.3, send: 0.2,
                  knockVoice(partials: [(3100, 30, 1), (5200, 25, 0.4)], burst: 0.0008, seed: 0x57AB))
        sound.add(at: 0, duration: length + 0.12, gain: 0.55, brassVoice(midis: voicing, length: length))
        let root = frequency(MusicTheory.roots[chord % MusicTheory.roots.count] + 12)
        sound.add(at: 0, duration: 0.2, gain: 0.45, send: 0) { t in
            sin(2 * .pi * root * t) * min(1, t / 0.003) * exp(-t / 0.08)
        }
        let run = MusicTheory.ladder(chord: chord, from: 74 + 2 * (level - 1), count: 2 + min(level, 4))
        let pans = [-0.45, 0.45, -0.2, 0.2, 0.05, -0.05]
        for (i, note) in run.enumerated() {
            sound.add(at: 0.012 + Double(i) * 0.026, duration: 0.9, gain: 0.32 - 0.02 * Double(i),
                      pan: pans[i % pans.count], glockVoice(midi: note, decay: 0.6))
        }
        return sound.finished(Reverb(room: 0.74, damping: 0.4), wet: 0.85,
                              peak: min(0.78, 0.55 + 0.035 * Double(level)))
    }

    private func renderCrash() -> [[Float]] {
        var sound = wide(1.6)
        sound.add(at: 0, duration: 1.6, pan: -0.15, metalVoice(decay: 0.7, pitch: 3.1, seed: 0xC7A6))
        sound.add(at: 0.004, duration: 1.6, gain: 0.8, pan: 0.2, metalVoice(decay: 0.6, pitch: 3.3, seed: 0xC7A7))
        return sound.finished(Reverb(room: 0.6, damping: 0.5), wet: 0.6, peak: 0.36)
    }

    /// The stage won: IV, V, then a long I — F, G, C — as brass hits on
    /// timpani in the rhythm "da . . da . . daaa", with a crash and a
    /// glockenspiel climbing over the last chord. The loop never resolves;
    /// this does.
    private func renderLevelCleared() -> [[Float]] {
        var sound = wide(3.4)
        let hits: [(start: Double, notes: [Int], timpani: Int, length: Double)] = [
            (0, [65, 69, 72, 77], 41, 0.16),
            (3 * step, [67, 71, 74, 79], 43, 0.16),
            (6 * step, [60, 64, 67, 72, 76], 36, 1.4),
        ]
        for (i, hit) in hits.enumerated() {
            let long = hit.length > 1
            sound.add(at: hit.start, duration: hit.length + 0.12, gain: long ? 0.5 : 0.55,
                      brassVoice(midis: hit.notes, length: hit.length, brightness: long ? 2600 : 3200,
                                 sustain: long ? 0.8 : 0.6, seed: UInt64(0xFA0 + i)))
            sound.add(at: hit.start, duration: 1.2, gain: 0.7,
                      timpaniVoice(midi: hit.timpani, decay: long ? 1.0 : 0.5, seed: UInt64(0xFA5 + i)))
        }
        sound.add(at: 6 * step, duration: hits[2].length + 0.4, gain: 0.25,
                  supersawVoice(midis: [48, 55, 64, 67], length: hits[2].length, sustain: 0.8,
                                brightness: 1800, closing: 0.6))
        sound.add(at: 6 * step, duration: 1.8, gain: 0.4, pan: 0.15, metalVoice(decay: 0.9, pitch: 3.1, seed: 0xFA2))
        let pans = [-0.5, -0.25, 0, 0.25, 0.5, 0.3, -0.3]
        for (i, midi) in [72, 76, 79, 84, 88, 91, 96].enumerated() {
            sound.add(at: 6 * step + Double(i + 1) * 0.055, duration: 1.0, gain: 0.26,
                      pan: pans[i], glockVoice(midi: midi, decay: 0.7))
        }
        return sound.finished(Reverb(room: 0.82, damping: 0.4), wet: 1.0, peak: 0.8)
    }

    /// The run lost: a chord powering down — pitch and filter falling
    /// together — over a dull thud and a low drum. (The music itself
    /// tape-stops; see `AudioManager`.)
    private func renderFail() -> [[Float]] {
        var sound = wide(1.9)
        let saw = Wavetable.saw
        for (i, midi) in [57, 60, 64].enumerated() {
            let f0 = frequency(midi) * (1 + 0.004 * Double(i))
            let filter = SVF(sampleRate: sampleRate)
            sound.add(at: 0, duration: 1.3, gain: 0.3, pan: Double(i - 1) * 0.35) { t in
                let k = log(0.42) / 0.9
                let phase = t < 0.9 ? f0 * (exp(k * t) - 1) / k
                                    : f0 * (exp(k * 0.9) - 1) / k + f0 * 0.42 * (t - 0.9)
                let cutoff = 3000 * pow(0.06, min(1, t / 1.0))
                let env = Envelope.swell(t, attack: 0.005, hold: 0.55, release: 0.7)
                return filter.lowPass(saw.value(atPhase: phase), cutoff: cutoff, q: 1.4) * env
            }
        }
        sound.add(at: 0, duration: 0.6, gain: 0.7, send: 0.4, boomVoice(from: 140, to: 38, decay: 0.28))
        sound.add(at: 0, duration: 1.2, gain: 0.5, timpaniVoice(midi: 33, decay: 0.9, seed: 0xFA11))
        return sound.finished(Reverb(room: 0.7, damping: 0.5), wet: 0.8, peak: 0.62)
    }

    // MARK: Interface (stereo)

    /// A button: the click of a good switch, a tuned pip (C6, a whisker
    /// under the time signal's 1 kHz) doubled a few cents apart left and
    /// right so it shimmers, a little low knock for weight, and a small
    /// bright plate. Crisp and expensive rather than beepy.
    private func renderUI() -> [[Float]] {
        var sound = wide(0.36)
        sound.add(at: 0, duration: 0.01, gain: 0.55, send: 0.3,
                  knockVoice(partials: [(4600, 22, 1), (7200, 18, 0.35)], burst: 0.0006, seed: 0x11C7))
        sound.add(at: 0.002, duration: 0.2, gain: 0.32, pan: -0.45, pipVoice(frequency: 1046.5, decay: 0.035))
        sound.add(at: 0.002, duration: 0.2, gain: 0.32, pan: 0.45, pipVoice(frequency: 1046.5 * 1.003, decay: 0.035))
        sound.add(at: 0, duration: 0.05, gain: 0.35, send: 0.2) { t in
            sin(2 * .pi * 240 * t) * min(1, t / 0.001) * exp(-t / 0.011)
        }
        return sound.finished(Reverb(room: 0.4, damping: 0.55), wet: 0.42, peak: 0.34)
    }

    /// Backing out: the same pip, answered a fourth lower — the button sound
    /// said in reverse.
    private func renderBack() -> [[Float]] {
        var sound = wide(0.4)
        sound.add(at: 0, duration: 0.01, gain: 0.45, send: 0.3,
                  knockVoice(partials: [(3800, 22, 1)], burst: 0.0006, seed: 0xBAC4))
        sound.add(at: 0.002, duration: 0.15, gain: 0.3, pan: 0.25, pipVoice(frequency: 1046.5, decay: 0.025, glide: 0))
        sound.add(at: 0.055, duration: 0.2, gain: 0.3, pan: -0.25, pipVoice(frequency: 784, decay: 0.04, glide: -0.01))
        sound.add(at: 0, duration: 0.05, gain: 0.3, send: 0.2) { t in
            sin(2 * .pi * 200 * t) * min(1, t / 0.001) * exp(-t / 0.011)
        }
        return sound.finished(Reverb(room: 0.38, damping: 0.55), wet: 0.3, peak: 0.28)
    }

    /// Starting a run: a blade leaving its scabbard. Noise rings up through
    /// a sweeping comb — the scrape — struck steel rings on top, spread
    /// across the field, and a low thump gives it weight. Then a hall.
    private func renderEnter() -> [[Float]] {
        var sound = wide(1.3)
        let scrape = scrapeVoice(from: 650, to: 5200, over: 0.17, feedback: 0.88, seed: 0x5B1AD3)
        sound.add(at: 0, duration: 0.45, gain: 1, pan: -0.15) { t in
            scrape(t) * Envelope.strike(t, attack: 0.004, decay: 0.11)
        }
        let partials: [(ratio: Double, gain: Double, decay: Double)] = [
            (1, 0.4, 0.55), (2.76, 0.25, 0.38), (5.4, 0.13, 0.22), (8.93, 0.07, 0.12),
        ]
        let fundamental = frequency(86)
        let limit = sampleRate * 0.45
        for p in partials where fundamental * p.ratio * 1.003 < limit {
            for (detune, pan) in [(1.0, -0.4), (1.003, 0.4)] {
                sound.add(at: 0.07, duration: 1.0, gain: p.gain * 0.5, pan: pan) { t in
                    sin(2 * .pi * fundamental * p.ratio * detune * t)
                        * Envelope.strike(t, attack: 0.0008, decay: p.decay)
                }
            }
        }
        sound.add(at: 0, duration: 0.4, gain: 0.45, send: 0.3, boomVoice(from: 160, to: 55, decay: 0.1))
        return sound.finished(Reverb(room: 0.78, damping: 0.3), wet: 1, peak: 0.75)
    }

    /// One step of the count-up: a short pip climbing the pentatonic, so the
    /// score rises in pitch as it rises in number, like a ticker.
    private func renderTick(rung: Int) -> [[Float]] {
        let notes = [84, 86, 88, 91, 93, 96, 98, 100]
        let midi = notes[min(max(rung, 0), notes.count - 1)]
        var sound = wide(0.16)
        sound.add(at: 0, duration: 0.006, gain: 0.35, send: 0.2,
                  knockVoice(partials: [(5200, 20, 1)], burst: 0.0005, seed: 0x71C))
        sound.add(at: 0.001, duration: 0.12, gain: 0.4, pipVoice(frequency: frequency(midi), decay: 0.018, glide: 0))
        return sound.finished(Reverb(room: 0.3, damping: 0.6), wet: 0.25, peak: 0.2 + 0.01 * Double(rung))
    }

    /// The verdict: a reversed cymbal and a rising rush pull into the hit,
    /// `stampLead` seconds in — timpani, sub, a brass-and-strings chord and
    /// a snap of hands, in a hall. A win lands on a bright major chord with a
    /// crash and a glint of glockenspiel; a loss on a dark low minor.
    private func renderStamp(cleared: Bool) -> [[Float]] {
        let hit = Self.stampLead
        var sound = wide(hit + 2.0)

        // The swell: a cymbal played backwards, and noise sweeping up.
        let cymbal = oneShot(0.6, metalVoice(decay: 0.25, pitch: 3.1, seed: 0x57A0))
        let lead = Int(hit * sampleRate)
        let swell = Array(cymbal.reversed().suffix(lead))
        sound.place(swell, at: 0, gain: 0.5, pan: -0.2)
        var noise = NoiseSource(seed: 0x57A1)
        let sweep = SVF(sampleRate: sampleRate)
        sound.add(at: 0, duration: hit, gain: 0.35, pan: 0.2) { t in
            let p = t / hit
            return sweep.bandPass(noise.next(), cutoff: 700 * pow(9, p), q: 1.5) * p * p * p
        }

        // The hit.
        let chord = cleared ? [60, 64, 67, 72, 76] : [45, 52, 57, 60, 64]
        sound.add(at: hit, duration: 1.4, gain: 0.8, timpaniVoice(midi: cleared ? 43 : 40, decay: 0.8, seed: 0x57A2))
        sound.add(at: hit, duration: 0.6, gain: 0.8, send: 0.3,
                  boomVoice(from: 170, to: 42, decay: cleared ? 0.2 : 0.3))
        sound.add(at: hit, duration: 0.5, gain: cleared ? 0.6 : 0.5,
                  brassVoice(midis: chord, length: 0.32, brightness: cleared ? 3400 : 1500, sustain: 0.55))
        sound.add(at: hit, duration: 0.7, gain: 0.25,
                  supersawVoice(midis: chord, length: 0.45, sustain: 0.6,
                                brightness: cleared ? 3000 : 1200, closing: 0.2))
        sound.add(at: hit, duration: 0.4, gain: 0.55, clapVoice(seed: 0x57A3))
        if cleared {
            sound.add(at: hit, duration: 1.6, gain: 0.4, pan: 0.2, metalVoice(decay: 0.7, pitch: 3.1, seed: 0x57A4))
            for (i, midi) in [88, 91, 96].enumerated() {
                sound.add(at: hit + 0.02 + Double(i) * 0.03, duration: 1.0, gain: 0.22,
                          pan: [-0.4, 0.4, 0][i], glockVoice(midi: midi, decay: 0.7))
            }
        }
        return sound.finished(Reverb(room: 0.82, damping: 0.42), wet: 0.95, peak: 0.75)
    }

    /// A new best: the headline chime — a glockenspiel spelling out C major
    /// up through two octaves from side to side, over a soft brass swell.
    private func renderBest() -> [[Float]] {
        var sound = wide(1.8)
        sound.add(at: 0, duration: 0.7, gain: 0.3,
                  brassVoice(midis: [60, 67, 72, 76], length: 0.5, brightness: 1800, sustain: 0.85))
        let pans = [-0.5, 0.5, -0.25, 0.25, 0]
        for (i, midi) in [84, 88, 91, 96, 100].enumerated() {
            sound.add(at: Double(i) * 0.06, duration: 1.2, gain: 0.34, pan: pans[i], glockVoice(midi: midi, decay: 0.8))
        }
        sound.add(at: 0.3, duration: 0.5, gain: 0.18, pipVoice(frequency: frequency(108), decay: 0.08, glide: 0))
        return sound.finished(Reverb(room: 0.8, damping: 0.35), wet: 1.0, peak: 0.55)
    }
}
