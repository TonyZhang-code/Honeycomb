import CoreGraphics
import SwiftUI

/// A nudge in logical units, applied when a cell lands.
public struct CombNudge: Equatable, Sendable {
    public var dx: CGFloat
    public var dy: CGFloat
    public static let still = CombNudge(dx: 0, dy: 0)
    public init(dx: CGFloat, dy: CGFloat) {
        self.dx = dx
        self.dy = dy
    }
}

/// Maps the engine's centre-origin logical units onto a view.
///
/// The comb has a fixed logical size. This works out the one scale factor that
/// makes it fill the available space, so the board reads identically on an
/// iPhone SE and an iPad without any per-device layout code.
public struct CombGeometry {

    public let centre: CGPoint
    public let scale: CGFloat
    public let balance: Balance

    /// How much of the shorter screen edge the comb occupies.
    public static let fill: CGFloat = 0.88

    public init(size: CGSize, balance: Balance) {
        self.balance = balance
        self.centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let shorter = min(size.width, size.height)
        let span = CGFloat(balance.rimRadius) * 2
        self.scale = span > 0 ? (shorter * Self.fill) / span : 1
    }

    public func point(x: Double, y: Double, nudge: CombNudge = .still) -> CGPoint {
        CGPoint(x: centre.x + (CGFloat(x) + nudge.dx) * scale,
                y: centre.y + (CGFloat(y) + nudge.dy) * scale)
    }

    public func length(_ value: Double) -> CGFloat {
        CGFloat(value) * scale
    }

    /// The outline of one cell.
    ///
    /// A cell is a trapezoid: its outer edge is longer than its inner one,
    /// because both lie on a hexagon and a hexagon's side grows with radius.
    /// The gap is taken off every edge so the cells read as separate chambers
    /// of a comb rather than as continuous rings.
    public func cellPath(distance: Double,
                         depth: Double,
                         gap: Double,
                         angleDegrees: Double,
                         nudge: CombNudge = .still) -> Path {
        let inset = gap / 2
        let inner = distance + inset
        let outer = distance + depth - inset
        guard outer > inner else { return Path() }

        // Shrink the arc a touch as well, so neighbours on the same ring part.
        let sideways = 1 - (gap / max(1, outer)) * 0.9
        let innerWidth = 2 * inner / 3.0.squareRoot() * sideways
        let outerWidth = 2 * outer / 3.0.squareRoot() * sideways

        let radians = angleDegrees * .pi / 180
        let mid = (inner + outer) / 2
        let baseX = sin(radians) * mid
        let baseY = -cos(radians) * mid
        let halfDepth = (outer - inner) / 2

        let corners: [(Double, Double)] = [
            (-innerWidth / 2,  halfDepth),
            ( innerWidth / 2,  halfDepth),
            ( outerWidth / 2, -halfDepth),
            (-outerWidth / 2, -halfDepth),
        ]

        var path = Path()
        for (index, corner) in corners.enumerated() {
            let rx = cos(radians) * corner.0 - sin(radians) * corner.1
            let ry = sin(radians) * corner.0 + cos(radians) * corner.1
            let p = point(x: baseX + rx, y: baseY + ry, nudge: nudge)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    /// The six corners of a regular hexagon, in view space.
    public func hexagonCorners(circumradius: Double,
                               angleDegrees: Double,
                               nudge: CombNudge = .still) -> [CGPoint] {
        let step = Double.pi / 3
        let start = angleDegrees * .pi / 180
        return (0..<6).map { index in
            let theta = start + step * Double(index)
            return point(x: -sin(theta) * circumradius,
                         y: cos(theta) * circumradius,
                         nudge: nudge)
        }
    }

    public func hexagonPath(circumradius: Double,
                            angleDegrees: Double,
                            nudge: CombNudge = .still) -> Path {
        var path = Path()
        for (index, corner) in hexagonCorners(circumradius: circumradius,
                                              angleDegrees: angleDegrees,
                                              nudge: nudge).enumerated() {
            if index == 0 { path.move(to: corner) } else { path.addLine(to: corner) }
        }
        path.closeSubpath()
        return path
    }
}
