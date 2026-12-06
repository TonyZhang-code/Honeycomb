// Renders every sound in SoundDesign to WAV files, so you can listen to a
// change without building the app. Run `tools/render-audio.sh`.
//
// Besides the stems and one-shots it writes two sketches that play the way
// the game does: `demo-run.wav`, with human, off-grid taps whose notes land
// on the next sixteenth and a win whose fanfare drops the band on the beat,
// and `demo-fail.wav`, a run that ends in the tape stop.

import Foundation

func writeWAV(left: [Float], right: [Float], sampleRate: Int, to url: URL) throws {
    var data = Data()
    func append<T: FixedWidthInteger>(_ value: T) {
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }
    let frames = min(left.count, right.count)
    let bytes = frames * 4
    data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + bytes))
    data.append(contentsOf: Array("WAVE".utf8))
    data.append(contentsOf: Array("fmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(2))
    append(UInt32(sampleRate)); append(UInt32(sampleRate * 4)); append(UInt16(4)); append(UInt16(16))
    data.append(contentsOf: Array("data".utf8)); append(UInt32(bytes))
    data.reserveCapacity(44 + bytes)
    for i in 0..<frames {
        append(Int16(max(-1, min(1, left[i])) * 32_767))
        append(Int16(max(-1, min(1, right[i])) * 32_767))
    }
    try data.write(to: url)
}

func name(_ effect: SoundDesign.Effect) -> String? {
    switch effect {
    case .turn(let note):        return note == 72 ? "sfx-turn-C5" : nil   // one is enough to hear
    case .stab(let chain, let chord):
        return chord == 0 ? "sfx-stab-chain\(chain)" : nil
    case .clear(let chain):      return "sfx-clear-chain\(chain)"
    case .tap:                   return "sfx-tap"
    case .land:                  return "sfx-land"
    case .whoosh:                return "sfx-crash"
    case .lapse:                 return "sfx-lapse"
    case .levelCleared:          return "sfx-level-cleared"
    case .fail:                  return "sfx-fail"
    case .ui:                    return "sfx-ui"
    case .enter:                 return "sfx-enter"
    case .back:                  return "sfx-back"
    case .tick(let rung):        return rung == 0 || rung == SoundDesign.tickRungs - 1 ? "sfx-tick-\(rung)" : nil
    case .stamp(let cleared):    return cleared ? "sfx-stamp-clear" : "sfx-stamp-fail"
    case .best:                  return "sfx-best"
    }
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "audio-preview")
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let rate = 44_100
let design = SoundDesign(sampleRate: Double(rate))
let started = Date()

var stems: [SoundDesign.Layer: (left: [Float], right: [Float])] = [:]
for layer in SoundDesign.Layer.allCases {
    let stem = design.render(layer)
    stems[layer] = stem
    try writeWAV(left: stem.left, right: stem.right, sampleRate: rate,
                 to: out.appendingPathComponent("music-\(layer).wav"))
}
var effects: [SoundDesign.Effect: [[Float]]] = [:]
for effect in SoundDesign.allEffects {
    let channels = design.render(effect)
    effects[effect] = channels
    if let file = name(effect) {
        try writeWAV(left: channels[0], right: channels.last!, sampleRate: rate,
                     to: out.appendingPathComponent(file + ".wav"))
    }
}

// MARK: Sketches

struct Mix {
    var left: [Float]
    var right: [Float]
    init(seconds: Double) {
        left = [Float](repeating: 0, count: Int(seconds * Double(rate)))
        right = left
    }

    /// Mono sounds are panned, as the game pans them; wide ones keep their
    /// own stereo picture.
    mutating func drop(_ channels: [[Float]], at seconds: Double, gain: Float = 1, pan: Float = 0) {
        let start = Int(seconds * Double(rate))
        let wide = channels.count > 1
        let angle = (Double(max(-1, min(1, wide ? 0 : pan))) + 1) * .pi / 4
        let l = gain * Float(cos(angle)) * 1.414, r = gain * Float(sin(angle)) * 1.414
        let a = channels[0], b = channels[wide ? 1 : 0]
        for i in 0..<a.count where start + i < left.count && start + i >= 0 {
            left[start + i] += a[i] * (wide ? gain : l)
            right[start + i] += b[i] * (wide ? gain : r)
        }
    }

    mutating func limit(to ceiling: Float = 0.98) {
        let peak = max(left.reduce(0) { max($0, abs($1)) }, right.reduce(0) { max($0, abs($1)) })
        guard peak > ceiling else { return }
        left = left.map { $0 * ceiling / peak }
        right = right.map { $0 * ceiling / peak }
    }
}

let loopFrames = stems[.core]!.left.count
let bar = SoundDesign.clock.secondsPerBar
let beat = SoundDesign.clock.secondsPerBeat

/// Lays the band down bar by bar, each stem at the level that bar asks for.
func band(into mix: inout Mix, bars: Int, levels: (Int) -> [Float]) {
    let barFrames = Int(bar * Double(rate))
    for b in 0..<bars {
        let level = levels(b)
        for (index, layer) in SoundDesign.Layer.allCases.enumerated() where level[index] > 0 {
            let stem = stems[layer]!
            for i in 0..<barFrames {
                let at = b * barFrames + i
                guard at < mix.left.count else { break }
                let source = at % loopFrames
                mix.left[at] += stem.left[source] * level[index] * 0.8
                mix.right[at] += stem.right[source] * level[index] * 0.8
            }
        }
    }
}

/// The next sixteenth at or after `t`, as the game finds it.
func grid(after t: Double, every n: Int = 1) -> (time: Double, step: Int) {
    let loop = SoundDesign.loopSeconds
    let laps = (t / loop).rounded(.down)
    let within = t - laps * loop
    let steps = SoundDesign.bars * SoundDesign.stepsPerBar
    var step = Int((within / SoundDesign.stepSeconds).rounded(.down))
    step -= step % n
    while step < steps && SoundDesign.time(ofStep: step) < within { step += n }
    var time = laps * loop
    if step >= steps { time += loop; step = 0 }
    return (time + SoundDesign.time(ofStep: step), step)
}

var noise: UInt64 = 0x5EED
func jitter() -> Double {
    noise = noise &* 6364136223846793005 &+ 1442695040888963407
    return Double(noise >> 11) / Double(1 << 53) - 0.5
}

// The run: sixteen bars, building, a few chains, and the win.
let winAt = 15 * bar + 2.3 * beat
let fanfare = grid(after: winAt, every: 4)
var run = Mix(seconds: fanfare.time + 3.6)
var chainBars = Set<Int>()
for b in [9, 10, 13, 14] { chainBars.insert(b) }
band(into: &run, bars: Int((fanfare.time / bar).rounded(.up))) { b in
    let drive: Float = b < 4 ? 0.4 : (b < 8 ? 0.7 : 1)
    let sparkle: Float = chainBars.contains(b) || b >= 12 ? 0.9 : 0
    return [1, drive, sparkle]
}
// Silence the band from the fanfare's beat on, as the game does.
let cut = Int(fanfare.time * Double(rate))
for i in cut..<run.left.count { run.left[i] = 0; run.right[i] = 0 }

var melody = TurnMelody(range: SoundDesign.turnSteps)
var t = 1.5 * bar
let pattern = [1, 1, -1, 1, 1, -1, -1, 1, 1, 1, -1, 1, -1, -1, 1, 1]
var tap = 0
while t < winAt - beat {
    let steps = pattern[tap % pattern.count]
    let side: Float = steps > 0 ? -0.3 : 0.3
    run.drop(effects[.tap]!, at: t, gain: 0.9, pan: side)
    let rung = melody.next(steps: steps, at: t)
    let slot = grid(after: t + 0.012)
    let note = SoundDesign.turnNote(chord: SoundDesign.chord(atStep: slot.step), rung: rung)
    run.drop(effects[.turn(note: note)]!, at: slot.time, gain: 0.8, pan: side * 0.6)
    // A player taps in bursts, not on a metronome.
    t += (tap % 5 == 4 ? 0.62 : 0.21) + 0.08 * jitter()
    tap += 1
}
for b in stride(from: 2 * bar + 0.3, to: winAt, by: beat * 2.6) {
    run.drop(effects[.land]!, at: b + 0.05 * jitter(), gain: 0.7)
}
let clears: [(at: Double, chain: Int, count: Int, pan: Float)] = [
    (5 * bar + 0.7, 1, 3, -0.3), (7 * bar + 1.1, 1, 4, 0.4),
    (9 * bar + 0.2, 1, 3, 0.2), (9 * bar + 1.3, 2, 3, -0.2), (10 * bar + 0.4, 3, 4, 0.3),
    (11 * bar + 1.6, 1, 3, 0),
    (13 * bar + 0.5, 1, 3, -0.4), (13 * bar + 1.5, 2, 4, 0.1), (14 * bar + 0.6, 3, 3, 0.4),
    (14 * bar + 1.4, 4, 5, -0.2), (15 * bar + 0.5, 5, 6, 0),
]
for clear in clears {
    let level = min(clear.chain, SoundDesign.maxChainVoicing)
    run.drop(effects[.clear(chain: level)]!, at: clear.at, pan: clear.pan)
    let slot = grid(after: clear.at + 0.012)
    let chord = SoundDesign.chord(atStep: slot.step)
    run.drop(effects[.stab(chain: level, chord: chord)]!, at: slot.time, gain: 0.85, pan: clear.pan * 0.5)
    if clear.count >= 5 { run.drop(effects[.whoosh]!, at: slot.time, gain: 0.8, pan: clear.pan) }
}
run.drop(effects[.lapse]!, at: 12 * bar - 0.3, gain: 0.7)
run.drop(effects[.levelCleared]!, at: fanfare.time)
run.limit()
try writeWAV(left: run.left, right: run.right, sampleRate: rate, to: out.appendingPathComponent("demo-run.wav"))

// The loss: six bars, then the tape stop under the power-down.
let failAt = 6 * bar + 1.2 * beat
var band6 = Mix(seconds: failAt + 0.2)
band(into: &band6, bars: 7) { b in [1, b < 2 ? 0.4 : 0.8, b == 5 ? 0.9 : 0] }
var fail = Mix(seconds: failAt + 2.4)
let failFrame = Int(failAt * Double(rate))
for i in 0..<failFrame { fail.left[i] = band6.left[i]; fail.right[i] = band6.right[i] }
// Read on through the band at a falling rate, fading, as the varispeed does.
var position = Double(failFrame)
var full = Mix(seconds: failAt + 1.5)
band(into: &full, bars: 8) { b in [1, b < 2 ? 0.4 : 0.8, b == 5 ? 0.9 : 0] }
let stopFrames = Int(0.95 * Double(rate))
for i in 0..<stopFrames {
    let p = Double(i) / Double(stopFrames)
    let speed = 1 - 0.75 * pow(p, 0.7)
    let gain = Float(1 - p * p)
    let index = Int(position)
    guard index + 1 < full.left.count else { break }
    let frac = Float(position - Double(index))
    fail.left[failFrame + i] = (full.left[index] * (1 - frac) + full.left[index + 1] * frac) * gain
    fail.right[failFrame + i] = (full.right[index] * (1 - frac) + full.right[index + 1] * frac) * gain
    position += speed
}
fail.drop(effects[.fail]!, at: failAt)
fail.limit()
try writeWAV(left: fail.left, right: fail.right, sampleRate: rate, to: out.appendingPathComponent("demo-fail.wav"))

// The results screen after a win: the stamp's swell into its hit, the
// score counting up in rising pips, and the new-best chime.
var results = Mix(seconds: 3.4)
results.drop(effects[.stamp(cleared: true)]!, at: 0)
let countStart = SoundDesign.stampLead + 0.22
let countSteps = 20
for step in 0..<countSteps {
    let rung = step * SoundDesign.tickRungs / countSteps
    results.drop(effects[.tick(rung: rung)]!, at: countStart + Double(step) * 0.034,
                 gain: 0.6 + 0.4 * Float(step) / Float(countSteps))
}
results.drop(effects[.best]!, at: countStart + Double(countSteps) * 0.034 + 0.05)
results.limit()
try writeWAV(left: results.left, right: results.right, sampleRate: rate,
             to: out.appendingPathComponent("demo-results.wav"))

// A few button presses: forward, forward, back, then committing to a run.
var buttons = Mix(seconds: 2.6)
buttons.drop(effects[.ui]!, at: 0.05)
buttons.drop(effects[.ui]!, at: 0.45)
buttons.drop(effects[.back]!, at: 0.85)
buttons.drop(effects[.enter]!, at: 1.3)
buttons.limit()
try writeWAV(left: buttons.left, right: buttons.right, sampleRate: rate,
             to: out.appendingPathComponent("demo-buttons.wav"))

print("rendered \(stems.count) stems and \(effects.count) effects in \(String(format: "%.2f", Date().timeIntervalSince(started)))s")
print("→ \(out.path)")
