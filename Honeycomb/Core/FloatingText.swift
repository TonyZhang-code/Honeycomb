import Foundation

/// A score or combo label that drifts upwards and fades. Purely cosmetic, but
/// the engine owns it so the renderer stays stateless.
public struct FloatingText: Identifiable {
    public let id = UUID()
    public var text: String
    public var x: Double
    public var y: Double
    public var color: BlockColor?
    public var opacity: Double = 1
    public var scale: Double = 1

    mutating func advance(dt: Double) {
        let eased = pow(pow(1 - opacity, 1.0 / 3.0) + 1, 3) / 100
        opacity -= dt * eased
        y -= 3 * dt
    }

    var isAlive: Bool { opacity > 0 }
}
