import Foundation

/// Where the music is, expressed in musical rather than wall-clock terms.
public struct BeatPosition: Equatable, Sendable {
    /// Beats elapsed since the clock started, counting from 0.
    public var beat: Int
    /// 0..<1 progress through the current beat.
    public var phase: Double
    /// Bars elapsed since the clock started.
    public var bar: Int
    /// Which beat of the bar this is, 0..<beatsPerBar. 0 is the downbeat.
    public var beatInBar: Int
    /// 0..<1 progress through the current bar.
    public var barPhase: Double

    /// 1 on the beat, falling away quickly: the shape of a drum hit. This is
    /// what visuals should follow so they feel struck, not sine-waved.
    public var pulse: Double { exp(-phase * 7) }

    /// Like `pulse`, but only on the downbeat; 0 for the other beats.
    public var downbeatPulse: Double { beatInBar == 0 ? pulse : 0 }

    public static let zero = BeatPosition(beat: 0, phase: 0, bar: 0, beatInBar: 0, barPhase: 0)
}

/// Turns seconds into beats. Pure arithmetic, so the audio engine and the
/// renderer can each hold a copy and still agree on where the beat falls.
public struct BeatClock: Equatable, Sendable {
    public var bpm: Double
    public var beatsPerBar: Int

    public init(bpm: Double, beatsPerBar: Int = 4) {
        self.bpm = max(1, bpm)
        self.beatsPerBar = max(1, beatsPerBar)
    }

    public var secondsPerBeat: Double { 60 / bpm }
    public var secondsPerBar: Double { secondsPerBeat * Double(beatsPerBar) }

    /// The position `seconds` after the clock started. Negative times clamp
    /// to the start, so a clock that has not begun yet reads as beat zero.
    public func position(at seconds: Double) -> BeatPosition {
        let beats = max(0, seconds) / secondsPerBeat
        let whole = Int(beats.rounded(.down))
        let phase = beats - Double(whole)
        let bar = whole / beatsPerBar
        let inBar = whole % beatsPerBar
        let barPhase = (Double(inBar) + phase) / Double(beatsPerBar)
        return BeatPosition(beat: whole, phase: phase, bar: bar,
                            beatInBar: inBar, barPhase: barPhase)
    }
}
