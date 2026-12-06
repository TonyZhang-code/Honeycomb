import Foundation

/// All gameplay constants live here, in *logical* units.
///
/// The logical coordinate system is centred on the hexagon. Distances are
/// expressed as "distance from the centre of the board", and the renderer
/// scales the whole board to fit the device. Tweaking anything in this file
/// changes game feel without touching engine or rendering code.
public struct Tunables: Codable, Sendable, Equatable {

    // MARK: Board geometry

    /// Side length (== circumradius) of the central hexagon.
    public var hexSideLength: Double = 87
    /// Radial thickness of a single block.
    public var blockHeight: Double = 20
    /// How many blocks may stack on one side before the player loses.
    public var rows: Int = 7
    /// Distance from the centre at which new blocks spawn.
    public var spawnDistance: Double = 227

    // MARK: Motion

    /// Multiplies the fall speed of every block.
    public var speedModifier: Double = 0.73
    /// Multiplies how often new blocks are generated.
    public var creationSpeedModifier: Double = 0.73
    /// Frames a block spends growing from a sliver to full width on spawn.
    public var spawnGrowthFrames: Double = 60
    /// Acceleration applied to the hexagon's rotation, in degrees/frame².
    public var angularAcceleration: Double = 4
    /// Frames a freshly deleted block takes to fade out.
    public var fadeOutFramesPerStep: Double = 0.075
    /// Minimum interval between two rotations, in seconds. Guards against
    /// accidental double taps.
    public var rotationCooldown: Double = 0.075

    // MARK: Scoring

    /// Frames the player has to score again before the combo multiplier resets.
    public var comboFrames: Double = 310
    /// Minimum number of touching same-coloured blocks required to clear.
    public var minimumMatch: Int = 3

    // MARK: Difficulty curve

    public var startingDifficulty: Double = 1
    public var maximumDifficulty: Double = 35
    /// Initial interval between spawns, in milliseconds of game time.
    public var initialSpawnInterval: Double = 2700
    /// Floor for the spawn interval, in milliseconds of game time.
    public var minimumSpawnInterval: Double = 600

    public init() {}

    // MARK: Derived geometry

    /// Inner radius of the central hexagon: where the first block comes to rest.
    public var hexInnerRadius: Double { hexSideLength / 2 * 3.0.squareRoot() }

    /// Circumradius of the outer boundary hexagon.
    public var boardRadius: Double {
        (Double(rows) * blockHeight) * (2 / 3.0.squareRoot()) + hexSideLength
    }

    /// Distance from the centre at which a block is "out of bounds".
    public var boardInnerRadius: Double { boardRadius * 3.0.squareRoot() / 2 }
}
