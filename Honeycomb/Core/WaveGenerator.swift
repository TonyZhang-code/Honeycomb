import Foundation

/// A small seedable PRNG so waves can be replayed exactly — handy for tests
/// and for hand-authored levels that should play the same every time.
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

/// Decides when blocks appear, which lane they come down, and in what colour.
///
/// It cycles between a handful of named patterns. Which patterns are allowed,
/// and how fast the whole thing ramps up, comes from the level.
public final class WaveGenerator {

    public enum Pattern: String, CaseIterable, Codable, Sendable {
        /// One block, random lane, random colour.
        case random
        /// Two blocks on neighbouring lanes.
        case double
        /// Two blocks on opposite lanes, same colour.
        case crosswise
        /// One block per frame-group, walking around the hexagon.
        case spiral
        /// All six lanes at once.
        case circle
        /// Three adjacent lanes at once.
        case halfCircle
    }

    /// A block the generator wants spawned this tick.
    public struct Spawn {
        public var lane: Int
        public var color: BlockColor
        public var speed: Double
    }

    private let level: LevelDefinition
    private let tunables: Tunables
    private var rng: SeededGenerator

    public private(set) var difficulty: Double
    public private(set) var spawnInterval: Double
    public private(set) var pattern: Pattern = .random

    /// Game time in milliseconds.
    private var clock: Double = 0
    private var lastSpawn: Double = 0
    /// How many spawns the current pattern has produced.
    private var patternProgress: Double = 0
    private var spiralClockwise = true

    public init(level: LevelDefinition, tunables: Tunables, seed: UInt64) {
        self.level = level
        self.tunables = tunables
        self.rng = SeededGenerator(seed: seed)
        self.difficulty = level.startingDifficulty ?? tunables.startingDifficulty
        self.spawnInterval = level.initialSpawnInterval ?? tunables.initialSpawnInterval
        self.pattern = level.allowedPatterns.first ?? .random
        self.spiralClockwise = Bool.random(using: &self.rng)
    }

    /// Advances the generator and returns any blocks to spawn.
    public func tick(dt: Double) -> [Spawn] {
        clock += dt * (1000.0 / 60.0)
        advanceDifficulty(dt: dt)

        let spawns = emit()
        if !spawns.isEmpty {
            lastSpawn = clock
            tightenInterval()
        }
        return spawns
    }

    /// Called when the player clears blocks: the game speeds up as a reward.
    public func didClearBlocks(_ count: Int) {
        for _ in 0..<count {
            if spawnInterval > 1350 {
                spawnInterval -= 30 * effectiveCreationModifier
            } else if spawnInterval > tunables.minimumSpawnInterval {
                spawnInterval -= 8 * effectiveCreationModifier
            } else {
                spawnInterval = tunables.minimumSpawnInterval
            }
            difficulty = min(maximumDifficulty, difficulty + 0.085 * effectiveSpeedModifier)
        }
    }

    // MARK: Difficulty

    private var maximumDifficulty: Double {
        level.maximumDifficulty ?? tunables.maximumDifficulty
    }

    private var effectiveSpeedModifier: Double {
        tunables.speedModifier * level.speedScale
    }

    private var effectiveCreationModifier: Double {
        tunables.creationSpeedModifier * level.creationScale
    }

    private func advanceDifficulty(dt: Double) {
        guard difficulty < maximumDifficulty else { return }
        // Ramp from the starting difficulty to the cap over `rampSeconds`.
        let span = maximumDifficulty - (level.startingDifficulty ?? tunables.startingDifficulty)
        let perFrame = span / (level.rampSeconds * 60)
        difficulty = min(maximumDifficulty, difficulty + perFrame * dt * effectiveSpeedModifier)
    }

    private func tightenInterval() {
        guard spawnInterval > tunables.minimumSpawnInterval else {
            spawnInterval = tunables.minimumSpawnInterval
            return
        }
        spawnInterval -= 11 * (spawnInterval / 1300) * effectiveCreationModifier
        spawnInterval = max(tunables.minimumSpawnInterval, spawnInterval)
    }

    private var blockSpeed: Double {
        (1.6 + (difficulty / 15) * 3) * effectiveSpeedModifier
    }

    // MARK: Patterns

    private var elapsedSinceSpawn: Double { clock - lastSpawn }

    private func emit() -> [Spawn] {
        switch pattern {
        case .random:      return emitRandom()
        case .double:      return emitDouble()
        case .crosswise:   return emitCrosswise()
        case .spiral:      return emitSpiral()
        case .circle:      return emitCircle()
        case .halfCircle:  return emitHalfCircle()
        }
    }

    private func emitRandom() -> [Spawn] {
        guard elapsedSinceSpawn > spawnInterval else { return [] }
        patternProgress += 1
        let spawn = Spawn(lane: randomLane(), color: randomColor(), speed: blockSpeed)
        if patternProgress > 5 { choosePatternFromRandom() }
        return [spawn]
    }

    private func emitDouble() -> [Spawn] {
        guard elapsedSinceSpawn > spawnInterval else { return [] }
        let lane = randomLane()
        patternProgress += 2
        let spawns = [
            Spawn(lane: lane, color: randomColor(), speed: blockSpeed),
            Spawn(lane: (lane + 1) % 6, color: randomColor(), speed: blockSpeed),
        ]
        maybeReturnToRandom()
        return spawns
    }

    private func emitCrosswise() -> [Spawn] {
        guard elapsedSinceSpawn > spawnInterval else { return [] }
        let lane = randomLane()
        let color = randomColor()
        let speed = (0.6 + (difficulty / 15) * 3) * effectiveSpeedModifier
        patternProgress += 1.5
        let spawns = [
            Spawn(lane: lane, color: color, speed: speed),
            Spawn(lane: (lane + 3) % 6, color: color, speed: speed),
        ]
        maybeReturnToRandom()
        return spawns
    }

    private func emitSpiral() -> [Spawn] {
        guard elapsedSinceSpawn > spawnInterval * (2.0 / 3.0) else { return [] }
        let step = Int(patternProgress) % 6
        let lane = spiralClockwise ? step : 5 - step
        patternProgress += 1
        let speed = (1.5 + (difficulty / 15) * 1.5) * effectiveSpeedModifier
        let spawn = Spawn(lane: lane, color: randomColor(), speed: speed)
        maybeReturnToRandom()
        return [spawn]
    }

    private func emitCircle() -> [Spawn] {
        guard elapsedSinceSpawn > spawnInterval + 500 else { return [] }
        let palette = distinctColors(count: Int.random(in: 1...3, using: &rng))
        let spawns = (0..<6).map { lane in
            Spawn(lane: lane,
                  color: palette[lane % palette.count],
                  speed: (1.5 + (difficulty / 15) * 3) * effectiveSpeedModifier)
        }
        patternProgress += 15
        forcePatternChange()
        return spawns
    }

    private func emitHalfCircle() -> [Spawn] {
        guard elapsedSinceSpawn > (spawnInterval + 500) / 2 else { return [] }
        let base = randomColor()
        var palette = [base, base, base]
        if Bool.random(using: &rng) {
            palette[1] = randomColor()
        }
        let start = randomLane()
        let spawns = (0..<3).map { offset in
            Spawn(lane: (start + offset) % 6,
                  color: palette[offset],
                  speed: (1.5 + (difficulty / 15) * 3) * effectiveSpeedModifier)
        }
        patternProgress += 8
        maybeReturnToRandom()
        return spawns
    }

    // MARK: Pattern selection

    private var selectablePatterns: [Pattern] {
        level.allowedPatterns.filter { $0 != .random }
    }

    private func choosePatternFromRandom() {
        guard !selectablePatterns.isEmpty else { return }
        // Weighted roughly like the original: most rolls keep it random.
        let roll = Int.random(in: 0..<24, using: &rng)
        guard roll > 1 else { return }
        patternProgress = 0
        spiralClockwise = Bool.random(using: &rng)
        pattern = selectablePatterns.randomElement(using: &rng) ?? .random
    }

    private func maybeReturnToRandom() {
        guard patternProgress > 8 else { return }
        if Bool.random(using: &rng) {
            patternProgress = 0
            pattern = .random
        }
    }

    private func forcePatternChange() {
        patternProgress = 0
        let pool = selectablePatterns.filter { $0 != .circle }
        pattern = pool.randomElement(using: &rng) ?? .random
    }

    // MARK: Randomness helpers

    private func randomLane() -> Int {
        Int.random(in: 0..<6, using: &rng)
    }

    private func randomColor() -> BlockColor {
        level.palette.randomElement(using: &rng) ?? .amber
    }

    private func distinctColors(count: Int) -> [BlockColor] {
        var pool = level.palette.shuffled(using: &rng)
        if pool.isEmpty { pool = [.amber] }
        return Array(pool.prefix(max(1, min(count, pool.count))))
    }
}
