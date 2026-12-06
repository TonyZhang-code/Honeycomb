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
        /// The chord stab that answers a clear on the next sixteenth.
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
        /// One step of the score counting up on the results screen.
        case tick
        /// The verdict landing on the results screen.
        case stamp
        /// A new best.
        case best
    }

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
        effects += [.whoosh, .lapse, .levelCleared, .fail, .tick, .stamp, .best]
        return effects
    }

    /// Every effect the game uses, for loading up front.
    public static var allEffects: [Effect] { essentialEffects + secondaryEffects }

    public func render(_ effect: Effect) -> [Float] {
        var track: Track
        switch effect {
        case .tap:                      track = renderTap()
        case .turn(let note):           track = renderTurn(note: note)
        case .land:                     track = renderLand()
        case .clear(let chain):         track = renderClear(chain: chain)
        case let .stab(chain, chord):   track = renderStab(chain: chain, chord: chord)
        case .whoosh:                   track = renderCrash()
        case .lapse:                    track = renderLapse()
        case .levelCleared:             track = renderLevelCleared()
        case .fail:                     track = renderFail()
        case .ui:                       track = renderUI()
        case .enter:                    track = renderEnter()
        case .back:                     track = renderBack()
        case .tick:                     track = renderTick()
        case .stamp:                    track = renderStamp()
        case .best:                     track = renderBest()
        }
        track.fadeOut(seconds: 0.01)
        return track.samples
    }

    /// Mixes a room into a one-shot.
    private func room(_ track: inout Track, _ reverb: Reverb, wet: Double) {
        let tail = track.reverberated(reverb)
        track.mix(tail, gain: wet)
    }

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

    /// The break: a boom, a snap of hands, and on longer chains a sizzle of
    /// metal. Instant, so the clear is felt on the frame it happens.
    private func renderClear(chain: Int) -> Track {
        let level = min(max(chain, 1), Self.maxChainVoicing)
        var track = Track(seconds: 0.6, sampleRate: sampleRate)
        track.add(at: 0, duration: 0.45, gain: 1,
                  boomVoice(from: 210, to: 52, decay: 0.12 + 0.015 * Double(level)))
        var noise = NoiseSource(seed: 0xC1EA)
        let band = SVF(sampleRate: sampleRate)
        track.add(at: 0, duration: 0.2, gain: 0.8) { t in
            var env = exp(-t / 0.003)
            if t >= 0.007 { env = max(env, exp(-(t - 0.007) / 0.045) * 0.7) }
            return band.bandPass(noise.next(), cutoff: 1700, q: 1.1) * env * 2
        }
        if level >= 3 {
            track.add(at: 0, duration: 0.2, gain: 0.15 + 0.05 * Double(level),
                      metalVoice(decay: 0.06, pitch: 2.2, seed: 0x5122))
        }
        room(&track, Reverb(room: 0.45, damping: 0.5), wet: 0.6)
        track.normalize(to: min(0.85, 0.6 + 0.04 * Double(level)))
        return track
    }

    /// The chord under the clear, as a supersaw stab, climbing one inversion
    /// per chain link — the Puyo-style rise, inside the song's harmony.
    private func renderStab(chain: Int, chord: Int) -> Track {
        let level = min(max(chain, 1), Self.maxChainVoicing)
        let ladder = MusicTheory.ladder(chord: chord, from: 60, count: 12)
        var voicing = (0..<4).map { ladder[min(ladder.count - 1, level - 1 + $0)] }
        if level >= 3 { voicing.append(MusicTheory.roots[chord % MusicTheory.roots.count] + 12) }
        let length = 0.15 + 0.02 * Double(level)

        var track = Track(seconds: 1.15, sampleRate: sampleRate)
        track.add(at: 0, duration: length + 0.16, gain: 0.32, supersawVoice(midis: voicing, length: length))
        track.add(at: 0, duration: 0.6, gain: 0.22, bellVoice(midi: voicing[3] + 12, decay: 0.22))
        room(&track, Reverb(room: 0.72, damping: 0.4), wet: 1.1)
        track.normalize(to: min(0.75, 0.52 + 0.03 * Double(level)))
        return track
    }

    private func renderCrash() -> Track {
        var track = Track(seconds: 1.6, sampleRate: sampleRate)
        track.add(at: 0, duration: 1.6, metalVoice(decay: 0.7, pitch: 3.1, seed: 0xC7A6))
        room(&track, Reverb(room: 0.6, damping: 0.5), wet: 0.6)
        track.normalize(to: 0.36)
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

    /// The stage won: IV, V, then a long I — F, G, C — stabbed in the
    /// rhythm "da . . da . . daaa", with a crash and a run of bells over the
    /// last chord. The loop never resolves; this does.
    private func renderLevelCleared() -> Track {
        var track = Track(seconds: 3.4, sampleRate: sampleRate)
        let hits: [(Double, [Int], Double)] = [
            (0, [65, 69, 72, 76], 0.16),
            (3 * step, [67, 71, 74, 77], 0.16),
            (6 * step, [60, 64, 67, 72, 74, 79], 1.5),
        ]
        for (start, notes, length) in hits {
            let long = length > 1
            track.add(at: start, duration: length + 0.16, gain: long ? 0.24 : 0.3,
                      supersawVoice(midis: notes, length: length, sustain: long ? 0.75 : 0.5,
                                    brightness: long ? 4200 : 5200, closing: long ? 0.5 : 0.09))
            track.add(at: start, duration: 0.45, gain: 0.9, boomVoice(from: 200, to: 50, decay: 0.16))
        }
        track.add(at: 0, duration: 1.2, gain: 0.35, metalVoice(decay: 0.5, pitch: 3.1, seed: 0xFA1))
        track.add(at: 6 * step, duration: 1.8, gain: 0.45, metalVoice(decay: 0.9, pitch: 3.1, seed: 0xFA2))
        for (i, midi) in [72, 76, 79, 84, 88, 91, 96].enumerated() {
            track.add(at: 6 * step + Double(i + 1) * step, duration: 0.9, gain: 0.2,
                      bellVoice(midi: midi, decay: 0.4))
        }
        room(&track, Reverb(room: 0.82, damping: 0.4), wet: 1.2)
        track.normalize(to: 0.8)
        return track
    }

    /// The run lost: a chord powering down — pitch and filter falling
    /// together — over a dull thud. (The music itself tape-stops; see
    /// `AudioManager`.)
    private func renderFail() -> Track {
        var track = Track(seconds: 1.9, sampleRate: sampleRate)
        let saw = Wavetable.saw
        for (i, midi) in [57, 60, 64].enumerated() {
            let f0 = frequency(midi) * (1 + 0.004 * Double(i))
            let filter = SVF(sampleRate: sampleRate)
            track.add(at: 0, duration: 1.3, gain: 0.3) { t in
                let k = log(0.42) / 0.9
                let phase = t < 0.9 ? f0 * (exp(k * t) - 1) / k
                                    : f0 * (exp(k * 0.9) - 1) / k + f0 * 0.42 * (t - 0.9)
                let cutoff = 3000 * pow(0.06, min(1, t / 1.0))
                let env = Envelope.swell(t, attack: 0.005, hold: 0.55, release: 0.7)
                return filter.lowPass(saw.value(atPhase: phase), cutoff: cutoff, q: 1.4) * env
            }
        }
        track.add(at: 0, duration: 0.6, gain: 0.8, boomVoice(from: 140, to: 38, decay: 0.28))
        room(&track, Reverb(room: 0.7, damping: 0.5), wet: 0.8)
        track.normalize(to: 0.62)
        return track
    }

    /// A menu tick: a bright knock with a whisper of pitch, in a small room.
    private func renderUI() -> Track {
        var track = Track(seconds: 0.18, sampleRate: sampleRate)
        track.add(at: 0, duration: 0.12, knockVoice(partials: [(2300, 90, 1), (3900, 60, 0.4)],
                                                     burst: 0.001, seed: 0x11C7))
        track.add(at: 0, duration: 0.06, gain: 0.08) { t in
            sin(2 * .pi * 1568 * t) * exp(-t / 0.012)
        }
        room(&track, Reverb(room: 0.35, damping: 0.6), wet: 0.5)
        track.normalize(to: 0.3)
        return track
    }

    /// Starting a run: a blade leaving its scabbard. Noise rings up through
    /// a sweeping comb — the scrape — a struck steel partial rings on top,
    /// and a low thump gives it weight. Then a hall.
    private func renderEnter() -> Track {
        var track = Track(seconds: 1.3, sampleRate: sampleRate)
        let scrape = scrapeVoice(from: 650, to: 5200, over: 0.17, feedback: 0.88, seed: 0x5B1AD3)
        track.add(at: 0, duration: 0.45, gain: 1) { t in
            scrape(t) * Envelope.strike(t, attack: 0.004, decay: 0.11)
        }
        let partials: [(ratio: Double, gain: Double, decay: Double)] = [
            (1, 0.4, 0.55), (2.76, 0.25, 0.38), (5.4, 0.13, 0.22), (8.93, 0.07, 0.12),
        ]
        let fundamental = frequency(86)
        for p in partials {
            for detune in [1.0, 1.003] {
                track.add(at: 0.07, duration: 1.0, gain: p.gain * 0.5) { t in
                    sin(2 * .pi * fundamental * p.ratio * detune * t)
                        * Envelope.strike(t, attack: 0.0008, decay: p.decay)
                }
            }
        }
        track.add(at: 0, duration: 0.4, gain: 0.45, boomVoice(from: 160, to: 55, decay: 0.1))
        room(&track, Reverb(room: 0.78, damping: 0.3), wet: 1)
        track.normalize(to: 0.75)
        return track
    }

    /// Backing out: the same gesture reversed and small — the blade sliding
    /// home.
    private func renderBack() -> Track {
        var track = Track(seconds: 0.42, sampleRate: sampleRate)
        let scrape = scrapeVoice(from: 3800, to: 600, over: 0.1, feedback: 0.8, seed: 0xBAC4)
        track.add(at: 0, duration: 0.25) { t in
            scrape(t) * Envelope.strike(t, attack: 0.003, decay: 0.06)
        }
        track.add(at: 0.07, duration: 0.15, gain: 0.6,
                  knockVoice(partials: [(420, 30, 1), (980, 25, 0.3)], burst: 0.002, seed: 0xBAC5))
        room(&track, Reverb(room: 0.4, damping: 0.6), wet: 0.5)
        track.normalize(to: 0.3)
        return track
    }

    private func renderTick() -> Track {
        var track = Track(seconds: 0.05, sampleRate: sampleRate)
        track.add(at: 0, duration: 0.05, knockVoice(partials: [(3400, 25, 1)], burst: 0.0006, seed: 0x71C))
        track.normalize(to: 0.22)
        return track
    }

    /// The verdict landing: boom, hands and a flash of metal, in a hall.
    private func renderStamp() -> Track {
        var track = Track(seconds: 1.0, sampleRate: sampleRate)
        track.add(at: 0, duration: 0.6, boomVoice(from: 180, to: 45, decay: 0.22))
        track.add(at: 0, duration: 0.4, gain: 0.7, clapVoice(seed: 0x57A))
        track.add(at: 0, duration: 0.3, gain: 0.3, metalVoice(decay: 0.08, pitch: 2.4, seed: 0x57B))
        room(&track, Reverb(room: 0.65, damping: 0.45), wet: 0.8)
        track.normalize(to: 0.7)
        return track
    }

    /// A new best: three bells climbing E–G–C, the resolution in miniature.
    private func renderBest() -> Track {
        var track = Track(seconds: 1.4, sampleRate: sampleRate)
        for (i, midi) in [88, 91, 96].enumerated() {
            track.add(at: Double(i) * step, duration: 1.0, gain: 0.5, bellVoice(midi: midi, decay: 0.4))
        }
        let string = PluckedString(frequency: frequency(100), sampleRate: sampleRate, brightness: 0.8,
                                   sustain: 0.6, seed: 0xBE57)
        track.add(at: 2 * step, duration: 0.6, gain: 0.3) { _ in string.next() }
        room(&track, Reverb(room: 0.8, damping: 0.35), wet: 1)
        track.normalize(to: 0.5)
        return track
    }
}
