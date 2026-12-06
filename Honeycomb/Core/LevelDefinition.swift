import Foundation

/// What a level asks of the player.
public enum LevelObjective: Codable, Sendable, Equatable {
    /// Play until the comb overflows.
    case endless
    /// Reach a score before the comb overflows.
    case reachScore(Int)
    /// Clear a number of cells before the comb overflows.
    case clearCells(Int)
    /// Stay alive for a number of seconds.
    case survive(seconds: Double)
    /// Reach a score inside a time limit.
    case scoreWithinTime(score: Int, seconds: Double)

    public var summary: String {
        switch self {
        case .endless:
            return localized("objective.endless")
        case .reachScore(let target):
            return String(format: localized("objective.reachScore"), target)
        case .clearCells(let count):
            return String(format: localized("objective.clearCells"), count)
        case .survive(let seconds):
            return String(format: localized("objective.survive"), Int(seconds))
        case .scoreWithinTime(let score, let seconds):
            return String(format: localized("objective.scoreWithinTime"), score, Int(seconds))
        }
    }

    /// Time limit in seconds, for the objectives that have a clock.
    public var timeLimit: Double? {
        switch self {
        case .survive(let seconds): return seconds
        case .scoreWithinTime(_, let seconds): return seconds
        default: return nil
        }
    }
}

/// Everything that makes one level different from another.
///
/// A level is a plain value, so levels can be written in Swift (see
/// `LevelCatalog`) or loaded from a bundled `Levels.json`. The engine does not
/// care which.
public struct LevelDefinition: Codable, Sendable, Identifiable, Equatable {

    public var id: String
    public var name: String
    public var objective: LevelObjective

    /// The colours this level may use. Fewer colours is easier.
    public var palette: [CellColor]
    /// The shapes the swarm director may deal.
    public var allowedShapes: [Swarm.Shape]

    /// Multiplies fall speed and how fast the ramp climbs.
    public var speedScale: Double
    /// Multiplies how often cells arrive.
    public var creationScale: Double
    /// Seconds of play to climb from the opening pace to the peak.
    public var rampSeconds: Double
    /// Where on the ramp the level starts, 0...1. Raise it to open hot.
    public var openingIntensity: Double

    /// Stack height allowed before the comb overflows. `nil` uses the default.
    public var rows: Int?

    /// Cells already on the comb when the level starts, stacked outwards.
    /// Lets you author a shape the player has to dig their way out of.
    public var seededCells: [SeededCell]

    /// Which visual theme to use. See `Theme.named(_:)`.
    public var themeName: String

    /// Fixed RNG seed. `nil` means a fresh seed on every attempt.
    public var seed: UInt64?

    public struct SeededCell: Codable, Sendable, Equatable {
        public var face: Int
        public var color: CellColor
        public init(face: Int, color: CellColor) {
            self.face = face
            self.color = color
        }
    }

    public init(id: String,
                name: String,
                objective: LevelObjective = .endless,
                palette: [CellColor] = CellColor.allCases,
                allowedShapes: [Swarm.Shape] = Swarm.Shape.allCases,
                speedScale: Double = 1,
                creationScale: Double = 1,
                rampSeconds: Double = 300,
                openingIntensity: Double = 0,
                rows: Int? = nil,
                seededCells: [SeededCell] = [],
                themeName: String = "comb",
                seed: UInt64? = nil) {
        self.id = id
        self.name = name
        self.objective = objective
        self.palette = palette
        self.allowedShapes = allowedShapes
        self.speedScale = speedScale
        self.creationScale = creationScale
        self.rampSeconds = rampSeconds
        self.openingIntensity = openingIntensity
        self.rows = rows
        self.seededCells = seededCells
        self.themeName = themeName
        self.seed = seed
    }

    /// Lays this level's overrides on top of the global balance.
    public func balance(basedOn base: Balance) -> Balance {
        var result = base
        if let rows { result.rows = rows }
        return result
    }
}

private func localized(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}
