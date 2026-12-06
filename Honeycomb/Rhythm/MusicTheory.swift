import Foundation

/// The little music theory the game needs: one key, one loop of chords, and
/// the notes a player's taps are allowed to play over each chord.
///
/// The loop is the "royal road" (王道進行): IV–V–iii–vi, Fmaj7 – G7 – Em7 –
/// Am7 in C major. It is the progression under a great deal of J-pop and of
/// the music rhythm games are built on, and it never resolves, which is what
/// a loop needs: every bar leans into the next.
public enum MusicTheory {

    /// Equal-tempered frequency of a MIDI note. A4 (69) is 440 Hz.
    public static func frequency(ofMIDINote note: Int) -> Double {
        440 * pow(2, Double(note - 69) / 12)
    }

    /// A minor pentatonic from A3 to G6 — the same five notes as C major
    /// pentatonic, so any run of them sits over every chord in the loop.
    public static let pentatonic: [Int] = {
        let degrees = [0, 3, 5, 7, 10]          // A C D E G
        var notes: [Int] = []
        for octave in 0..<3 {
            for degree in degrees { notes.append(57 + octave * 12 + degree) }
        }
        return notes
    }()

    /// One chord per bar, voiced close around middle C.
    public static let progression: [[Int]] = [
        [53, 57, 60, 64],   // Fmaj7  F A C E
        [55, 59, 62, 65],   // G7     G B D F
        [52, 55, 59, 62],   // Em7    E G B D
        [57, 60, 64, 67],   // Am7    A C E G
    ]

    /// Bass root for each chord.
    public static let roots: [Int] = [41, 43, 40, 45]   // F2 G2 E2 A2

    /// The chord's own notes, climbing from `low`: the notes a tap may play
    /// while this chord sounds. Whatever the player does, it is in the chord.
    public static func ladder(chord: Int, from low: Int = 60, count: Int = 9) -> [Int] {
        let classes = Set(progression[((chord % progression.count) + progression.count) % progression.count]
            .map { $0 % 12 })
        var notes: [Int] = []
        var note = low
        while notes.count < count {
            if classes.contains(note % 12) { notes.append(note) }
            note += 1
        }
        return notes
    }
}

/// Picks the rung of the ladder a turn plays, so a run of taps becomes a
/// little melody: turning one way climbs, turning the other way descends,
/// and a pause lets it settle back to the middle.
public struct TurnMelody: Equatable, Sendable {
    /// The rungs the melody may use.
    public let range: ClosedRange<Int>
    public private(set) var index: Int
    private var lastTurn: Double = -.infinity
    /// Seconds of silence after which the melody returns home.
    public var settleAfter: Double = 1.4

    public init(range: ClosedRange<Int> = 0...8) {
        self.range = range
        self.index = (range.lowerBound + range.upperBound) / 2
    }

    public var home: Int { (range.lowerBound + range.upperBound) / 2 }

    /// Advances the melody for a turn of `steps` at time `now` (seconds) and
    /// returns the rung to play.
    public mutating func next(steps: Int, at now: Double) -> Int {
        if now - lastTurn > settleAfter { index = home }
        lastTurn = now
        let step = steps > 0 ? 1 : -1
        var candidate = index + step
        // Bounce off the ends rather than sticking on them.
        if candidate > range.upperBound { candidate = range.upperBound - 1 }
        if candidate < range.lowerBound { candidate = range.lowerBound + 1 }
        index = candidate
        return index
    }
}
