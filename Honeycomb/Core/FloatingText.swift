import Foundation

/// A score or chain label that drifts up and fades. Cosmetic, but the engine
/// owns it so the renderer can stay stateless.
public struct FloatingText: Identifiable {
    public let id = UUID()
    public var text: String
    public var x: Double
    public var y: Double
    public var color: CellColor?
    public var presence: Double = 1
    public var rise: Double = 2.6

    mutating func advance(dt: Double) {
        // Fades slowly at first, then falls away quickly.
        presence -= dt * (0.004 + 0.022 * (1 - presence))
        y -= rise * dt
        rise *= pow(0.985, dt)
    }

    var isAlive: Bool { presence > 0 }
}
