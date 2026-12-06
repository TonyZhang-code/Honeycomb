import Foundation

/// One falling or settled block.
///
/// A block is a trapezoid that always spans exactly one side of the hexagon.
/// Its geometry is fully described by `distanceFromCentre` and `angle`, which
/// is why the renderer needs no state of its own.
public final class Block: Identifiable {

    public enum Phase: Int, Codable, Sendable {
        /// Travelling inwards, not yet touching anything.
        case falling
        /// Resting on the hexagon or on another block.
        case settled
        /// Matched and fading out.
        case clearing
        /// Fade complete; the engine will drop it on the next tick.
        case gone
    }

    public let id = UUID()
    public let color: BlockColor

    /// The lane the block was fired down, 0..<6. Fixed for the block's life.
    public let spawnLane: Int
    /// Which side of the hexagon the block is attached to once settled.
    public internal(set) var attachedSide: Int = 0

    public internal(set) var phase: Phase = .falling
    /// Radial distance from the board centre to the block's inner edge.
    public internal(set) var distanceFromCentre: Double
    /// Inward speed, in logical units per frame.
    public internal(set) var speed: Double

    /// Current and target orientation in degrees. The gap between them is what
    /// produces the springy rotation of the whole stack.
    public internal(set) var angle: Double
    public internal(set) var targetAngle: Double
    public internal(set) var angularVelocity: Double = 0

    /// 0...1 fade used while clearing.
    public internal(set) var opacity: Double = 1
    /// White flash applied on impact, 0...1.
    public internal(set) var flash: Double = 0
    /// Frames since spawn, used for the grow-in animation. `nil` once grown.
    public internal(set) var growthFrames: Double? = 0
    /// Set when the block lands, consumed by the match resolver.
    public internal(set) var needsMatchCheck = false

    public init(spawnLane: Int,
                color: BlockColor,
                speed: Double,
                distanceFromCentre: Double,
                settled: Bool = false) {
        self.spawnLane = spawnLane
        self.color = color
        self.speed = speed
        self.distanceFromCentre = distanceFromCentre
        self.phase = settled ? .settled : .falling
        // Lane 0 points up and to the right; each lane is 60° clockwise.
        let a = 60 - 60 * Double(spawnLane)
        self.angle = a
        self.targetAngle = a
    }

    // MARK: Animation

    /// Eases `angle` towards `targetAngle` with constant acceleration, the same
    /// way the original game does.
    func advanceRotation(dt: Double, acceleration: Double) {
        if angle > targetAngle {
            angularVelocity -= acceleration * dt
        } else if angle < targetAngle {
            angularVelocity += acceleration * dt
        }

        if abs(angle - targetAngle + angularVelocity) <= abs(angularVelocity) {
            angle = targetAngle
            angularVelocity = 0
        } else {
            angle += angularVelocity
        }
    }

    func advanceGrowth(dt: Double, over frames: Double) {
        guard var elapsed = growthFrames else { return }
        elapsed += dt
        if elapsed >= frames {
            growthFrames = nil
        } else {
            growthFrames = elapsed
        }
    }

    /// 0...1 progress of the spawn grow-in animation.
    public func growthProgress(over frames: Double) -> Double {
        guard let elapsed = growthFrames else { return 1 }
        return min(1, elapsed / frames)
    }

    func advanceFade(dt: Double, rate: Double) {
        guard phase == .clearing else { return }
        opacity -= rate * dt
        if opacity <= 0 {
            opacity = 0
            phase = .gone
        }
    }

    func advanceFlash(dt: Double) {
        guard flash > 0 else { return }
        flash = max(0, flash - 0.02 * dt)
    }
}
