import Foundation

/// Offline synthesis: the handful of building blocks the game's sounds are
/// made from. Nothing here runs on the audio thread. Sounds are rendered once,
/// into plain `[Float]` buffers, and then simply played back.
///
/// Rendering in code rather than shipping recordings keeps the app free of
/// third-party audio and makes every sound a few numbers you can tweak.

/// A mono buffer being written into.
public struct Track {
    public let sampleRate: Double
    public private(set) var samples: [Float]
    /// When true, writes past the end wrap round to the start, so a note's
    /// tail that crosses the loop point is heard at the top of the loop
    /// instead of being cut off with a click.
    public let wraps: Bool

    public init(seconds: Double, sampleRate: Double, wraps: Bool = false) {
        self.sampleRate = sampleRate
        self.wraps = wraps
        self.samples = [Float](repeating: 0, count: max(1, Int((seconds * sampleRate).rounded())))
    }

    public var duration: Double { Double(samples.count) / sampleRate }

    /// Mixes `voice` in, starting at `start` seconds, for `duration` seconds.
    /// `voice` receives the time since the note began.
    public mutating func add(at start: Double,
                             duration: Double,
                             gain: Double = 1,
                             _ voice: (Double) -> Double) {
        let rate = sampleRate
        let first = Int((start * rate).rounded())
        let count = Int((duration * rate).rounded())
        let wraps = self.wraps
        samples.withUnsafeMutableBufferPointer { buffer in
            let n = buffer.count
            guard n > 0, count > 0, let out = buffer.baseAddress else { return }
            var i = 0
            while i < count {
                var index = first + i
                if wraps {
                    index %= n
                    if index < 0 { index += n }
                } else if index >= n {
                    break
                } else if index < 0 {
                    i += 1
                    continue
                }
                out[index] += Float(voice(Double(i) / rate) * gain)
                i += 1
            }
        }
    }

    /// Mixes a rendered sample in at `start` seconds — for drum hits, which
    /// are rendered once and then placed many times.
    public mutating func place(_ sound: [Float], at start: Double, gain: Double = 1) {
        let first = Int((start * sampleRate).rounded())
        let g = Float(gain)
        let wraps = self.wraps
        sound.withUnsafeBufferPointer { source in
            samples.withUnsafeMutableBufferPointer { buffer in
                let n = buffer.count
                guard n > 0, let out = buffer.baseAddress, let x = source.baseAddress else { return }
                var i = 0
                while i < source.count {
                    var index = first + i
                    if wraps {
                        index %= n
                        if index < 0 { index += n }
                    } else if index >= n {
                        break
                    }
                    if index >= 0 { out[index] += x[i] * g }
                    i += 1
                }
            }
        }
    }

    /// Mixes another track in, sample for sample.
    public mutating func mix(_ other: Track, gain: Double = 1) {
        mixRaw(other.samples, count: other.samples.count, gain: Float(gain))
    }

    /// Runs `body` over the raw samples: tight loops over a pointer stay
    /// quick even in an unoptimized build, where array subscripts do not.
    @inline(__always)
    mutating func eachSample(_ body: (UnsafeMutablePointer<Float>, Int) -> Void) {
        samples.withUnsafeMutableBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return }
            body(base, buffer.count)
        }
    }

    public mutating func scale(by factor: Double) {
        let f = Float(factor)
        eachSample { x, n in
            var i = 0
            while i < n { x[i] *= f; i += 1 }
        }
    }

    public var peak: Float {
        samples.withUnsafeBufferPointer { buffer in
            guard let x = buffer.baseAddress else { return 0 }
            var p: Float = 0
            var i = 0
            while i < buffer.count {
                let v = abs(x[i])
                if v > p { p = v }
                i += 1
            }
            return p
        }
    }

    /// Scales so the loudest sample sits at `target`.
    public mutating func normalize(to target: Double) {
        let p = Double(peak)
        guard p > 0 else { return }
        scale(by: target / p)
    }

    /// Gently rounds off anything near full scale instead of clipping it.
    /// `drive` above 1 pushes harder into the curve, for warmth.
    public mutating func softClip(drive: Double = 1) {
        let d = drive
        let norm = 1 / tanh(d)
        eachSample { x, n in
            var i = 0
            while i < n { x[i] = Float(tanh(Double(x[i]) * d) * norm); i += 1 }
        }
    }

    /// Fades the last `seconds` to silence so playback never ends on a click.
    public mutating func fadeOut(seconds: Double) {
        let count = min(samples.count, Int(seconds * sampleRate))
        guard count > 0 else { return }
        let start = samples.count - count
        for i in 0..<count {
            samples[start + i] *= Float(1 - Double(i + 1) / Double(count))
        }
    }

    /// Pumps the level down on every beat and lets it swell back: the
    /// "side-chain" breathing that makes a pad move with the kick.
    public mutating func duck(everySeconds period: Double, depth: Double, recovery: Double) {
        let rate = sampleRate
        eachSample { x, n in
            var i = 0
            while i < n {
                let since = (Double(i) / rate).truncatingRemainder(dividingBy: period)
                x[i] *= Float(1 - depth * exp(-since / recovery))
                i += 1
            }
        }
    }

    /// A feedback echo. On a wrapping track the echoes wrap too, so the loop
    /// stays seamless.
    public mutating func echo(delay: Double, feedback: Double, mix: Double) {
        let offset = Int((delay * sampleRate).rounded())
        let n = samples.count
        guard offset > 0, offset < n else { return }
        var wet = [Float](repeating: 0, count: n)
        let fb = Float(feedback)
        // Two passes round a wrapping buffer let the tail settle across the seam.
        let passes = wraps ? 2 : 1
        for _ in 0..<passes {
            for i in 0..<n {
                var source = i - offset
                if source < 0 {
                    guard wraps else { continue }
                    source += n
                }
                wet[i] = samples[source] + wet[source] * fb
            }
        }
        let m = Float(mix)
        for i in 0..<n { samples[i] += wet[i] * m }
    }
}

/// One cycle of a waveform, read back at any pitch. Far cheaper than summing
/// sines per sample, which matters when rendering several seconds of chords.
public struct Wavetable: Sendable {
    /// The cycle, held in raw memory so reading it is a pointer access even
    /// in an unoptimized build; it is written once and never freed for the
    /// built-in tables.
    private final class Storage: @unchecked Sendable {
        let samples: UnsafeMutablePointer<Double>
        let count: Int
        init(_ values: [Double]) {
            count = values.count
            samples = .allocate(capacity: values.count + 1)
            samples.initialize(from: values, count: values.count)
            // One guard sample past the end, so interpolation never wraps.
            (samples + values.count).initialize(to: values.first ?? 0)
        }
        deinit { samples.deallocate() }
    }

    private let storage: Storage

    /// `harmonics[k]` is the amplitude of harmonic k+1.
    public init(harmonics: [Double], size: Int = 2048) {
        var t = [Double](repeating: 0, count: size)
        for (k, amplitude) in harmonics.enumerated() where amplitude != 0 {
            let n = Double(k + 1)
            for i in 0..<size {
                t[i] += amplitude * sin(2 * .pi * n * Double(i) / Double(size))
            }
        }
        let peak = t.reduce(0) { max($0, abs($1)) }
        storage = Storage(peak > 0 ? t.map { $0 / peak } : t)
    }

    /// `phase` in cycles; only its fractional part matters.
    @inline(__always)
    public func value(atPhase phase: Double) -> Double {
        let table = storage.samples
        let size = Double(storage.count)
        var position = (phase - phase.rounded(.down)) * size
        if position >= size { position -= size }
        let i = Int(position)
        let frac = position - Double(i)
        let a = table[i]
        return a + (table[i + 1] - a) * frac
    }

    public static let sine = Wavetable(harmonics: [1])
    /// A saw with its top rolled off: warm rather than buzzy.
    public static let softSaw = Wavetable(harmonics: (1...8).map { 1 / pow(Double($0), 1.4) })
    /// Odd harmonics only, for a hollow, glassy tone.
    public static let glass = Wavetable(harmonics: [1, 0, 0.35, 0, 0.12, 0, 0.05])
    /// Fundamental plus bright overtones, for plucks and arpeggios.
    public static let pluck = Wavetable(harmonics: [1, 0.55, 0.3, 0.18, 0.1, 0.05])
    /// A full saw, sixteen harmonics deep: the raw material of a supersaw.
    public static let saw = Wavetable(harmonics: (1...16).map { 1 / Double($0) })
    /// A square, for bass grit.
    public static let square = Wavetable(harmonics: (1...15).map { $0 % 2 == 1 ? 1 / Double($0) : 0 })
}

/// Deterministic white noise, so every build sounds identical.
public struct NoiseSource {
    private var state: UInt64

    public init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }

    public mutating func next() -> Double {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Double(state >> 11) / Double(1 << 53) * 2 - 1
    }
}

/// Envelope shapes, in seconds.
public enum Envelope {
    /// Linear attack, exponential decay: a struck or plucked note.
    @inline(__always)
    public static func strike(_ t: Double, attack: Double, decay: Double) -> Double {
        if t < attack { return t / max(attack, 1e-6) }
        return exp(-(t - attack) / max(decay, 1e-6))
    }

    /// Attack, hold, release: a sustained note of known length.
    @inline(__always)
    public static func swell(_ t: Double, attack: Double, hold: Double, release: Double) -> Double {
        if t < attack { return t / max(attack, 1e-6) }
        if t < attack + hold { return 1 }
        return max(0, 1 - (t - attack - hold) / max(release, 1e-6))
    }
}

/// A one-pole filter whose state lives between calls, for use inside voices.
public final class OnePole {
    private var low = 0.0
    private var previousInput = 0.0
    private var high = 0.0
    public init() {}

    /// Low-pass at `cutoff` Hz.
    public func lowPass(_ x: Double, cutoff: Double, sampleRate: Double) -> Double {
        let a = 1 - exp(-2 * .pi * cutoff / sampleRate)
        low += a * (x - low)
        return low
    }

    /// High-pass at `cutoff` Hz.
    public func highPass(_ x: Double, cutoff: Double, sampleRate: Double) -> Double {
        let rc = 1 / (2 * .pi * cutoff)
        let dt = 1 / sampleRate
        let a = rc / (rc + dt)
        high = a * (high + x - previousInput)
        previousInput = x
        return high
    }
}

/// A state-variable filter in the topology-preserving form: resonant low-,
/// band- and high-pass from one structure, stable at any cutoff below
/// Nyquist. The one-pole filters above are fine for taming noise; anything
/// that has to *ring* — a drum body, a bass's filter sweep, a woodblock —
/// needs resonance, and this is where it comes from.
public final class SVF {
    private let sampleRate: Double
    private var ic1 = 0.0
    private var ic2 = 0.0
    private var k = 1.0
    private var a1 = 0.0, a2 = 0.0, a3 = 0.0
    private var lastCutoff = -1.0
    private var lastQ = -1.0

    public init(sampleRate: Double) { self.sampleRate = sampleRate }

    @inline(__always)
    private func tune(_ cutoff: Double, _ q: Double) {
        guard cutoff != lastCutoff || q != lastQ else { return }
        lastCutoff = cutoff
        lastQ = q
        let fc = min(max(cutoff, 10), sampleRate * 0.45)
        let g = tan(.pi * fc / sampleRate)
        k = 1 / max(q, 0.05)
        a1 = 1 / (1 + g * (g + k))
        a2 = g * a1
        a3 = g * a2
    }

    @inline(__always)
    private func run(_ x: Double) -> (low: Double, band: Double, high: Double) {
        let v3 = x - ic2
        let v1 = a1 * ic1 + a2 * v3
        let v2 = ic2 + a2 * ic1 + a3 * v3
        ic1 = 2 * v1 - ic1
        ic2 = 2 * v2 - ic2
        return (v2, v1, x - k * v1 - v2)
    }

    public func lowPass(_ x: Double, cutoff: Double, q: Double = 0.707) -> Double {
        tune(cutoff, q)
        return run(x).low
    }

    /// Band-pass with unity gain at the centre, however high the Q.
    public func bandPass(_ x: Double, cutoff: Double, q: Double = 1) -> Double {
        tune(cutoff, q)
        return run(x).band * k
    }

    public func highPass(_ x: Double, cutoff: Double, q: Double = 0.707) -> Double {
        tune(cutoff, q)
        return run(x).high
    }
}

/// A plucked string by the Karplus–Strong method: a burst of noise
/// circulating in a delay line one period long, softened a little on every
/// pass. Tuned with an all-pass so high notes stay in tune with the track.
/// It is what makes a pluck sound like a thing being played rather than an
/// oscillator being gated.
public final class PluckedString {
    private var line: [Double]
    private var index = 0
    private let decay: Double
    private let brightness: Double
    private let allpass: Double
    private var apIn = 0.0
    private var apOut = 0.0
    private var previous = 0.0

    /// `brightness` 0...1 sets how much top the pluck starts with and keeps;
    /// `sustain` is roughly the seconds it takes to fall silent.
    public init(frequency: Double, sampleRate: Double, brightness: Double = 0.5,
                sustain: Double = 1, seed: UInt64) {
        let period = max(2.5, sampleRate / max(20, frequency))
        // The averaging filter adds half a sample; the all-pass makes up the
        // fraction the integer line cannot.
        let whole = max(2, Int(period - 0.5 - 0.001))
        let fraction = min(0.999, max(0.001, period - 0.5 - Double(whole)))
        allpass = (1 - fraction) / (1 + fraction)
        line = [Double](repeating: 0, count: whole)
        self.brightness = min(1, max(0, brightness))
        // Per-pass loss that gives a 60 dB fall over `sustain` seconds.
        decay = pow(0.001, 1 / max(1, sustain * frequency))
        var noise = NoiseSource(seed: seed)
        var smooth = 0.0
        let mellow = 0.15 + 0.8 * (1 - self.brightness)
        for i in 0..<whole {
            smooth += (noise.next() - smooth) * (1 - mellow)
            line[i] = smooth
        }
        let mean = line.reduce(0, +) / Double(whole)
        for i in 0..<whole { line[i] -= mean }
    }

    @inline(__always)
    public func next() -> Double {
        let current = line[index]
        // A two-point average, leaned towards the current sample for bright
        // strings so the top survives longer.
        let w = 0.5 + 0.45 * brightness * 0.5
        let averaged = (w * current + (1 - w) * previous) * decay
        previous = current
        // First-order all-pass for the fractional part of the period.
        let tuned = allpass * averaged + apIn - allpass * apOut
        apIn = averaged
        apOut = tuned
        line[index] = tuned
        index += 1
        if index == line.count { index = 0 }
        return current
    }
}

/// A feedback comb filter whose delay can move while it runs: noise through
/// a comb rings at the comb's pitch, and sweeping the delay turns that ring
/// into the scrape of metal on metal.
public final class SweepComb {
    private var line: [Double]
    private var write = 0

    public init(maxDelaySamples: Int) {
        line = [Double](repeating: 0, count: max(4, maxDelaySamples + 2))
    }

    @inline(__always)
    public func run(_ x: Double, delay: Double, feedback: Double) -> Double {
        let n = line.count
        let d = min(Double(n - 2), max(1, delay))
        var readPosition = Double(write) - d
        if readPosition < 0 { readPosition += Double(n) }
        let i = Int(readPosition)
        let frac = readPosition - Double(i)
        let a = line[i]
        let b = line[(i + 1) % n]
        let delayed = a + (b - a) * frac
        let y = x + feedback * delayed
        line[write] = y
        write += 1
        if write == n { write = 0 }
        return y
    }
}

/// A plate-like reverb in the Freeverb shape: eight damped combs in parallel
/// into four all-passes in series, with the right channel's lines a little
/// longer than the left's for width. Synthesized sounds read as "made by a
/// program" more than anything because they happen nowhere; this gives them
/// a room.
public struct Reverb: Sendable {
    /// 0...1: how long the tail is.
    public var room: Double
    /// 0...1: how quickly the tail loses its top.
    public var damping: Double

    public init(room: Double, damping: Double) {
        self.room = room
        self.damping = damping
    }

    private static let combs = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]
    private static let allpasses = [556, 441, 341, 225]
    private static let spread = 23

    /// The wet signal only. On a looping track the input is run round twice
    /// so the tail that crosses the seam is already there at the top.
    public func process(_ input: [Float], sampleRate: Double, wraps: Bool,
                        stereo: Bool = true) -> (left: [Float], right: [Float]) {
        let left = channel(input, sampleRate: sampleRate, wraps: wraps, offset: 0)
        let right = stereo ? channel(input, sampleRate: sampleRate, wraps: wraps, offset: Self.spread) : left
        return (left, right)
    }

    /// One channel. The combs run in parallel, so each is run on its own
    /// over the whole input and summed, then the all-passes in series — the
    /// same sum as running them sample by sample, but as tight loops over
    /// raw pointers, which keeps it quick even in an unoptimized build.
    private func channel(_ input: [Float], sampleRate: Double, wraps: Bool, offset: Int) -> [Float] {
        let n = input.count
        guard n > 0 else { return [] }
        let scale = sampleRate / 44_100
        let passes = wraps ? 2 : 1
        let feedback = Float(0.7 + 0.28 * min(1, max(0, room)))
        let damp = Float(min(1, max(0, damping)) * 0.4)
        let undamp = 1 - damp

        // Every pass's sum is kept, so the all-passes are primed by the
        // first pass exactly as the combs are.
        var sums = [Float](repeating: 0, count: n * passes)
        input.withUnsafeBufferPointer { xb in
            sums.withUnsafeMutableBufferPointer { sb in
                let x = xb.baseAddress!
                let sum = sb.baseAddress!
                for base in Self.combs {
                    let size = max(2, Int(Double(base + offset) * scale))
                    let line = UnsafeMutablePointer<Float>.allocate(capacity: size)
                    line.initialize(repeating: 0, count: size)
                    var index = 0
                    var store: Float = 0
                    var out = sum
                    var pass = 0
                    while pass < passes {
                        var i = 0
                        while i < n {
                            let y = line[index]
                            store = y * undamp + store * damp
                            line[index] = x[i] * 0.015 + store * feedback
                            index += 1
                            if index == size { index = 0 }
                            out[i] += y
                            i += 1
                        }
                        out += n
                        pass += 1
                    }
                    line.deallocate()
                }
                let total = n * passes
                for base in Self.allpasses {
                    let size = max(2, Int(Double(base + offset) * scale))
                    let line = UnsafeMutablePointer<Float>.allocate(capacity: size)
                    line.initialize(repeating: 0, count: size)
                    var index = 0
                    var i = 0
                    while i < total {
                        let buffered = line[index]
                        let v = sum[i]
                        sum[i] = buffered - v
                        line[index] = v + buffered * 0.5
                        index += 1
                        if index == size { index = 0 }
                        i += 1
                    }
                    line.deallocate()
                }
            }
        }
        return Array(sums[((passes - 1) * n)...])
    }
}

/// Two tracks, left and right. The music is rendered in stereo — width is
/// half of what makes a mix sound produced rather than generated.
public struct StereoTrack {
    public var left: Track
    public var right: Track

    public init(seconds: Double, sampleRate: Double, wraps: Bool = false) {
        left = Track(seconds: seconds, sampleRate: sampleRate, wraps: wraps)
        right = Track(seconds: seconds, sampleRate: sampleRate, wraps: wraps)
    }

    public var sampleRate: Double { left.sampleRate }
    public var wraps: Bool { left.wraps }

    /// Mixes a mono track in, placed by an equal-power pan (-1 left, +1 right).
    public mutating func add(_ mono: Track, gain: Double = 1, pan: Double = 0) {
        let angle = (min(1, max(-1, pan)) + 1) * .pi / 4
        left.mix(mono, gain: gain * cos(angle) * 2.0.squareRoot())
        right.mix(mono, gain: gain * sin(angle) * 2.0.squareRoot())
    }

    /// Mixes a pair of channels in.
    public mutating func add(left l: [Float], right r: [Float], gain: Double = 1) {
        let g = Float(gain)
        let count = min(left.samples.count, l.count, r.count)
        var lt = left
        var rt = right
        lt.mixRaw(l, count: count, gain: g)
        rt.mixRaw(r, count: count, gain: g)
        left = lt
        right = rt
    }

    /// Sends a mono track through `reverb` and mixes the tail in.
    public mutating func addReverb(of source: Track, _ reverb: Reverb, send: Double) {
        let wet = reverb.process(source.samples, sampleRate: sampleRate, wraps: wraps)
        add(left: wet.left, right: wet.right, gain: send)
    }

    /// A ping-pong echo of a mono source: the first repeat on the left, the
    /// next on the right, and so on, each `feedback` quieter.
    public mutating func addPingPong(of source: Track, delay: Double, feedback: Double, mix: Double) {
        let d = Int((delay * sampleRate).rounded())
        let n = source.samples.count
        guard d > 0, d < n else { return }
        var l = [Float](repeating: 0, count: n)
        var r = [Float](repeating: 0, count: n)
        let fb = Float(feedback)
        let passes = wraps ? 2 : 1
        let wraps = self.wraps
        source.samples.withUnsafeBufferPointer { xb in
            l.withUnsafeMutableBufferPointer { lb in
                r.withUnsafeMutableBufferPointer { rb in
                    let x = xb.baseAddress!, lp = lb.baseAddress!, rp = rb.baseAddress!
                    var pass = 0
                    while pass < passes {
                        var i = 0
                        while i < n {
                            var j = i - d
                            if j < 0 && wraps { j += n }
                            if j >= 0 {
                                lp[i] = x[j] + rp[j] * fb
                                rp[i] = lp[j] * fb
                            }
                            i += 1
                        }
                        pass += 1
                    }
                }
            }
        }
        add(left: l, right: r, gain: mix)
    }

    public mutating func duck(everySeconds period: Double, depth: Double, recovery: Double) {
        left.duck(everySeconds: period, depth: depth, recovery: recovery)
        right.duck(everySeconds: period, depth: depth, recovery: recovery)
    }

    public var peak: Float { max(left.peak, right.peak) }

    public mutating func fadeOut(seconds: Double) {
        left.fadeOut(seconds: seconds)
        right.fadeOut(seconds: seconds)
    }

    public mutating func normalize(to target: Double) {
        let p = Double(peak)
        guard p > 0 else { return }
        left.scale(by: target / p)
        right.scale(by: target / p)
    }

    public mutating func softClip(drive: Double = 1) {
        left.softClip(drive: drive)
        right.softClip(drive: drive)
    }
}

extension Track {
    /// Adds raw samples from the start, for stereo bookkeeping.
    mutating func mixRaw(_ other: [Float], count: Int, gain: Float) {
        other.withUnsafeBufferPointer { source in
            eachSample { x, n in
                guard let y = source.baseAddress else { return }
                let m = min(count, n, source.count)
                var i = 0
                while i < m { x[i] += y[i] * gain; i += 1 }
            }
        }
    }

    /// The same track through a reverb, mono, wet only, for one-shot effects.
    func reverberated(_ reverb: Reverb) -> Track {
        var copy = self
        let wet = reverb.process(samples, sampleRate: sampleRate, wraps: wraps, stereo: false)
        copy.samples = wet.left
        return copy
    }
}
