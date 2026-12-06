import Foundation

/// A small seedable PRNG, so a run can be replayed exactly. Useful for tests
/// and for hand-authored levels that should play the same every attempt.
public struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    public mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

/// Decides when cells arrive, down which face, and in what colour.
///
/// Rather than rolling dice for the next shape every time, the director keeps
/// a shuffled deck of the level's shapes and deals from it, slipping a plain
/// `drift` between each one. Over a run you see every shape about equally
/// often and never the same one three times running, which makes the pacing
/// something you can read instead of something that happens to you.
public final class Swarm {

    public enum Shape: String, CaseIterable, Codable, Sendable {
        /// One cell down a random face.
        case drift
        /// Two cells of one colour down opposite faces.
        case pair
        /// Three cells across three neighbouring faces.
        case fan
        /// One cell at a time walking around the comb, turning back halfway.
        case cascade
        /// All six faces at once, in a deliberate colour layout.
        case bloom
        /// Two cells down the same face, one behind the other.
        case pulse

        /// Multiplies the gap before this shape's next release.
        var spacing: Double {
            switch self {
            case .drift:   return 1
            case .pair:    return 1.05
            case .fan:     return 1.25
            case .cascade: return 0.45
            case .bloom:   return 1.9
            case .pulse:   return 0.5
            }
        }

        /// Multiplies the fall speed of the cells it releases.
        var pace: Double {
            switch self {
            case .cascade: return 0.85
            case .bloom:   return 0.9
            default:       return 1
            }
        }

        /// How many releases the shape runs for.
        var beats: Int {
            switch self {
            case .drift:   return 1
            case .pair:    return 2
            case .fan:     return 1
            case .cascade: return 6
            case .bloom:   return 1
            case .pulse:   return 2
            }
        }
    }

    /// A cell the director wants released this tick.
    public struct Release {
        public var lane: Int
        public var color: CellColor
        public var speed: Double
    }

    private let level: LevelDefinition
    private let balance: Balance
    private var rng: SeededGenerator

    /// How far along the difficulty ramp the run is, 0...1.
    public private(set) var intensity: Double
    public private(set) var shape: Shape = .drift

    /// Game time in milliseconds.
    private var clock: Double = 0
    private var lastRelease: Double = 0
    private var beatsLeft: Int
    private var deck: [Shape] = []
    private var restingBeats = 0

    private var cascadeStep = 0
    private var cascadeForward = true
    private var pulseLane = 0

    public init(level: LevelDefinition, balance: Balance, seed: UInt64) {
        self.level = level
        self.balance = balance
        self.rng = SeededGenerator(seed: seed)
        self.intensity = level.openingIntensity
        self.beatsLeft = Shape.drift.beats
        self.shape = .drift
    }

    // MARK: Driving

    /// Advances the director and returns anything it wants released.
    public func tick(dt: Double) -> [Release] {
        clock += dt * (1000.0 / 60.0)
        advanceIntensity(dt: dt)

        guard clock - lastRelease >= releaseInterval else { return [] }
        lastRelease = clock

        let releases = emit()
        consumeBeat()
        return releases
    }

    /// Clearing cells nudges the run along its ramp.
    public func didClear(_ count: Int) {
        intensity = min(1, intensity + balance.intensityPerClearedCell * Double(count))
    }

    // MARK: Pace

    private func advanceIntensity(dt: Double) {
        guard intensity < 1 else { return }
        let rampFrames = max(1, level.rampSeconds * 60)
        intensity = min(1, intensity + (dt / rampFrames) * level.speedScale)
    }

    private func lerp(_ from: Double, _ to: Double) -> Double {
        from + (to - from) * intensity
    }

    /// Milliseconds to wait before the next release.
    private var releaseInterval: Double {
        let base = lerp(balance.openingSpawnInterval, balance.peakSpawnInterval)
        return base * shape.spacing / level.creationScale
    }

    private var fallSpeed: Double {
        lerp(balance.openingFallSpeed, balance.peakFallSpeed)
            * level.speedScale
            * shape.pace
    }

    // MARK: Shapes

    private func emit() -> [Release] {
        switch shape {
        case .drift:   return emitDrift()
        case .pair:    return emitPair()
        case .fan:     return emitFan()
        case .cascade: return emitCascade()
        case .bloom:   return emitBloom()
        case .pulse:   return emitPulse()
        }
    }

    private func emitDrift() -> [Release] {
        [release(lane: randomLane(), color: randomColor())]
    }

    private func emitPair() -> [Release] {
        let lane = randomLane()
        let colour = randomColor()
        return [
            release(lane: lane, color: colour),
            release(lane: (lane + 3) % 6, color: colour),
        ]
    }

    private func emitFan() -> [Release] {
        let start = randomLane()
        // Matching ends around a different middle: a shape you can finish
        // with one turn, or break up by turning the other way.
        let edge = randomColor()
        let middle = randomColor()
        return (0..<3).map { offset in
            release(lane: (start + offset) % 6,
                    color: offset == 1 ? middle : edge)
        }
    }

    private func emitCascade() -> [Release] {
        let lane = ((cascadeStep % 6) + 6) % 6
        cascadeStep += cascadeForward ? 1 : -1
        // Turning back halfway keeps the run from being a solved problem.
        if abs(cascadeStep) == 3 { cascadeForward.toggle() }
        return [release(lane: lane, color: randomColor())]
    }

    private func emitBloom() -> [Release] {
        let layout = bloomLayout()
        return (0..<6).map { lane in
            release(lane: lane, color: layout[lane])
        }
    }

    private func emitPulse() -> [Release] {
        [release(lane: pulseLane, color: pulseColour)]
    }

    private var pulseColour: CellColor = .honey

    /// One of three deliberate six-face layouts, rotated to a random start.
    private func bloomLayout() -> [CellColor] {
        let palette = level.palette.isEmpty ? [CellColor.honey] : level.palette
        let a = palette.randomElement(using: &rng) ?? .honey
        let b = palette.filter { $0 != a }.randomElement(using: &rng) ?? a
        let c = palette.filter { $0 != a && $0 != b }.randomElement(using: &rng) ?? b

        let base: [CellColor]
        switch Int.random(in: 0..<3, using: &rng) {
        case 0:  base = [a, b, a, b, a, b]       // alternating
        case 1:  base = [a, a, a, a, a, b]       // one odd cell out
        default: base = [a, a, b, b, c, c]       // three pairs
        }

        let offset = randomLane()
        return (0..<6).map { base[($0 + offset) % 6] }
    }

    private func release(lane: Int, color: CellColor) -> Release {
        Release(lane: lane, color: color, speed: fallSpeed)
    }

    // MARK: Shape selection

    private func consumeBeat() {
        beatsLeft -= 1
        guard beatsLeft <= 0 else { return }

        if restingBeats > 0 {
            restingBeats -= 1
            shape = .drift
            beatsLeft = Shape.drift.beats
            return
        }

        if shape != .drift {
            // A beat or two of plain cells between shapes, so each one reads.
            restingBeats = Int.random(in: 0...1, using: &rng)
            shape = .drift
            beatsLeft = Shape.drift.beats
            return
        }

        shape = dealShape()
        beatsLeft = shape.beats
        prepare(shape)
    }

    private func dealShape() -> Shape {
        if deck.isEmpty {
            deck = level.allowedShapes.filter { $0 != .drift }.shuffled(using: &rng)
        }
        guard !deck.isEmpty else { return .drift }
        return deck.removeLast()
    }

    private func prepare(_ shape: Shape) {
        switch shape {
        case .cascade:
            cascadeStep = randomLane()
            cascadeForward = Bool.random(using: &rng)
        case .pulse:
            pulseLane = randomLane()
            pulseColour = randomColor()
        default:
            break
        }
    }

    // MARK: Randomness

    private func randomLane() -> Int {
        Int.random(in: 0..<6, using: &rng)
    }

    private func randomColor() -> CellColor {
        level.palette.randomElement(using: &rng) ?? .honey
    }
}
