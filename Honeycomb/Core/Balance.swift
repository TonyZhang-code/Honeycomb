import Foundation

/// Every number that decides how the game feels.
///
/// The comb is described from the inside out: a hub at the centre, a number of
/// cell rings stacked around it, and a rim the stacks must not cross. Each
/// measurement below is either a design choice or derived from one, so
/// changing `rows` or `cellDepth` leaves the board self-consistent.
public struct Balance: Codable, Sendable, Equatable {

    // MARK: Comb geometry, in logical units

    /// Circumradius of the hub at the centre of the comb.
    public var hubRadius: Double = 96
    /// Radial thickness of one cell.
    public var cellDepth: Double = 26
    /// Gap drawn between neighbouring cells, taken out of `cellDepth`.
    public var cellGap: Double = 2.5
    /// How many cells may stack on one face before the comb overflows.
    public var rows: Int = 6

    // MARK: Motion

    /// Inward speed at the start of a run, in units per frame.
    public var openingFallSpeed: Double = 1.1
    /// Inward speed once the pace has peaked.
    public var peakFallSpeed: Double = 3.4
    /// Frames a cell spends fading in before it starts travelling.
    public var entryFrames: Double = 26
    /// Frames a dissolving cell takes to disappear.
    public var dissolveFrames: Double = 14
    /// How sharply the comb settles onto a new angle, per frame. Higher snaps.
    public var turnResponsiveness: Double = 0.22
    /// Seconds that must pass between two accepted turns.
    public var turnCooldown: Double = 0.08
    /// Fraction of the landing nudge that survives each frame.
    public var nudgeDecay: Double = 0.78
    /// Size of the nudge a landing cell gives the comb.
    public var nudgeStrength: Double = 5

    // MARK: Clusters and scoring

    /// Touching same-coloured cells needed to clear.
    public var minimumCluster: Int = 3
    /// Base value of one cleared cell.
    public var cellValue: Int = 10
    /// Extra multiplier per cell above `minimumCluster`.
    public var sizeBonusPerCell: Double = 0.5
    /// Extra multiplier per link in a chain.
    public var chainBonusPerLink: Double = 0.35
    /// Frames available to start the next link of a chain.
    public var chainWindowFrames: Double = 200
    /// The chain window tightens by this factor with every link.
    public var chainWindowDecay: Double = 0.9
    public var minimumChainWindowFrames: Double = 90

    // MARK: Pace

    /// Milliseconds between releases at the start of a run.
    public var openingSpawnInterval: Double = 2400
    /// Milliseconds between releases once the pace has peaked.
    public var peakSpawnInterval: Double = 520
    /// Seconds of play taken to go from the opening pace to the peak.
    public var rampSeconds: Double = 300
    /// How far each cleared cell pushes the pace along, on a 0...1 scale.
    public var intensityPerClearedCell: Double = 0.004

    public init() {}

    // MARK: Derived geometry

    /// Where the first cell of a stack rests: against the flat of the hub.
    public var hubInradius: Double { hubRadius * 3.0.squareRoot() / 2 }

    /// How far out the tallest legal stack reaches.
    public var stackLimit: Double { hubInradius + Double(rows) * cellDepth }

    /// Circumradius of the rim, placed so a full stack sits flush inside it.
    public var rimRadius: Double { stackLimit * 2 / 3.0.squareRoot() }

    /// Where cells appear: the outermost chamber, so a cell is never drawn
    /// outside the rim and a face that is already full overflows at once.
    public var entryDistance: Double { stackLimit - cellDepth }
}
