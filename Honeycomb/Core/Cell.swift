import Foundation

/// One cell of the comb: either travelling inwards or lodged on a face.
///
/// A cell's position is two numbers — how far it is from the centre and which
/// way it points. Everything the renderer needs follows from those, which is
/// why nothing about drawing leaks into this file.
public final class Cell: Identifiable {

    public enum Phase: Int, Sendable {
        /// Travelling inwards, touching nothing yet.
        case descending
        /// Resting on the hub or on another cell.
        case lodged
        /// Part of a cleared cluster, fading out.
        case dissolving
        /// Fade complete; the engine drops it on the next tick.
        case spent
    }

    public let id = UUID()
    public let color: CellColor

    /// The face the cell was released down, 0..<6. Fixed for its lifetime.
    public let entryLane: Int
    /// Which face of the comb it ended up lodged against.
    public internal(set) var face: Int = 0

    public internal(set) var phase: Phase = .descending
    /// Distance from the centre of the comb to the cell's inner edge.
    public internal(set) var distance: Double
    /// Inward speed in logical units per frame.
    public internal(set) var speed: Double

    /// Where the cell points, and where it is heading. The gap between the two
    /// is what makes a turn feel like it has weight.
    public internal(set) var angle: Double
    public internal(set) var targetAngle: Double

    /// 0...1 fade-in on release; reaches 1 before the cell starts moving.
    public internal(set) var entryProgress: Double = 0
    /// 0...1 fade-out while dissolving.
    public internal(set) var presence: Double = 1
    /// Brief warm flash on landing, 0...1.
    public internal(set) var impact: Double = 0
    /// Raised when the cell lands or shifts; the cluster finder clears it.
    public internal(set) var needsClusterCheck = false

    public init(entryLane: Int,
                color: CellColor,
                speed: Double,
                distance: Double,
                lodged: Bool = false) {
        self.entryLane = entryLane
        self.color = color
        self.speed = speed
        self.distance = distance
        self.phase = lodged ? .lodged : .descending
        // Lane 0 points up and to the right; lanes run anticlockwise.
        let heading = 60 - 60 * Double(entryLane)
        self.angle = heading
        self.targetAngle = heading
        if lodged { self.entryProgress = 1 }
    }

    /// True once the fade-in is over and the cell may travel.
    public var hasEntered: Bool { entryProgress >= 1 }

    // MARK: Per-frame updates

    /// Eases the cell towards its target heading. Exponential rather than
    /// linear, so a turn starts fast and arrives softly.
    func easeHeading(dt: Double, responsiveness: Double) {
        guard angle != targetAngle else { return }
        let settle = 1 - exp(-responsiveness * dt)
        angle += (targetAngle - angle) * settle
        if abs(targetAngle - angle) < 0.01 { angle = targetAngle }
    }

    func advanceEntry(dt: Double, over frames: Double) {
        guard entryProgress < 1 else { return }
        entryProgress = min(1, entryProgress + dt / max(1, frames))
    }

    func advanceDissolve(dt: Double, over frames: Double) {
        guard phase == .dissolving else { return }
        presence -= dt / max(1, frames)
        if presence <= 0 {
            presence = 0
            phase = .spent
        }
    }

    func advanceImpact(dt: Double) {
        guard impact > 0 else { return }
        impact = max(0, impact - 0.08 * dt)
    }
}
