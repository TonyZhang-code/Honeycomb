import Foundation

/// What a level asks of the player.
public enum LevelObjective: Codable, Sendable, Equatable {
    /// Play until the board overflows. The classic mode.
    case endless
    /// Reach a score before the board overflows.
    case reachScore(Int)
    /// Clear a number of blocks before the board overflows.
    case clearBlocks(Int)
    /// Stay alive for a number of seconds.
    case survive(seconds: Double)
    /// Reach a score within a time limit.
    case scoreWithinTime(score: Int, seconds: Double)

    public var summary: String {
        switch self {
        case .endless:
            return String(localized: "objective.endless")
        case .reachScore(let target):
            return String(format: String(localized: "objective.reachScore"), target)
        case .clearBlocks(let count):
            return String(format: String(localized: "objective.clearBlocks"), count)
        case .survive(let seconds):
            return String(format: String(localized: "objective.survive"), Int(seconds))
        case .scoreWithinTime(let score, let seconds):
            return String(format: String(localized: "objective.scoreWithinTime"), score, Int(seconds))
        }
    }

    /// Time limit in seconds, if the objective has one.
    public var timeLimit: Double? {
        switch self {
        case .survive(let seconds): return seconds
        case .scoreWithinTime(_, let seconds): return seconds
        default: return nil
        }
    }
}

/// Everything that distinguishes one level from another.
///
/// Levels are plain values, so they can be written in Swift (see
/// `LevelCatalog`) or loaded from a bundled `Levels.json` — the loader accepts
/// either and the engine does not care which.
public struct LevelDefinition: Codable, Sendable, Identifiable, Equatable {

    public var id: String
    public var name: String
    public var objective: LevelObjective

    /// Colours this level may use. Fewer colours is easier.
    public var palette: [BlockColor]
    /// Patterns the wave generator may pick from.
    public var allowedPatterns: [WaveGenerator.Pattern]

    /// Multiplies the global fall speed.
    public var speedScale: Double
    /// Multiplies how often blocks spawn.
    public var creationScale: Double
    /// Seconds taken to ramp from the starting difficulty to the cap.
    public var rampSeconds: Double

    /// Overrides of the global tunables. `nil` means "use the default".
    public var startingDifficulty: Double?
    public var maximumDifficulty: Double?
    public var initialSpawnInterval: Double?
    /// Stack height allowed before overflow. `nil` uses the global value.
    public var rows: Int?

    /// Blocks already on the board when the level starts, as
    /// `(side, colour)` pairs stacked outwards. Lets you author a shape the
    /// player has to dig out of.
    public var preplacedBlocks: [PreplacedBlock]

    /// Name of the visual theme to use. See `Theme.named(_:)`.
    public var themeName: String

    /// Fixed RNG seed. `nil` means a fresh random seed each attempt.
    public var seed: UInt64?

    public struct PreplacedBlock: Codable, Sendable, Equatable {
        public var side: Int
        public var color: BlockColor
        public init(side: Int, color: BlockColor) {
            self.side = side
            self.color = color
        }
    }

    public init(id: String,
                name: String,
                objective: LevelObjective = .endless,
                palette: [BlockColor] = BlockColor.allCases,
                allowedPatterns: [WaveGenerator.Pattern] = WaveGenerator.Pattern.allCases,
                speedScale: Double = 1,
                creationScale: Double = 1,
                rampSeconds: Double = 420,
                startingDifficulty: Double? = nil,
                maximumDifficulty: Double? = nil,
                initialSpawnInterval: Double? = nil,
                rows: Int? = nil,
                preplacedBlocks: [PreplacedBlock] = [],
                themeName: String = "classic",
                seed: UInt64? = nil) {
        self.id = id
        self.name = name
        self.objective = objective
        self.palette = palette
        self.allowedPatterns = allowedPatterns
        self.speedScale = speedScale
        self.creationScale = creationScale
        self.rampSeconds = rampSeconds
        self.startingDifficulty = startingDifficulty
        self.maximumDifficulty = maximumDifficulty
        self.initialSpawnInterval = initialSpawnInterval
        self.rows = rows
        self.preplacedBlocks = preplacedBlocks
        self.themeName = themeName
        self.seed = seed
    }

    /// Applies this level's overrides on top of the global tunables.
    public func tunables(basedOn base: Tunables) -> Tunables {
        var result = base
        if let rows { result.rows = rows }
        if let startingDifficulty { result.startingDifficulty = startingDifficulty }
        if let maximumDifficulty { result.maximumDifficulty = maximumDifficulty }
        if let initialSpawnInterval { result.initialSpawnInterval = initialSpawnInterval }
        return result
    }
}

private extension String {
    init(localized key: String) {
        self = NSLocalizedString(key, comment: "")
    }
}
