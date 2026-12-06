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

    /// The size of the view this geometry maps onto.
    public let size: CGSize

    public init(size: CGSize, balance: Balance) {
        self.balance = balance
        self.size = size
        self.centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let shorter = min(size.width, size.height)
        let span = CGFloat(balance.rimRadius) * 2
        self.scale = span > 0 ? (shorter * Self.fill) / span : 1
    }

    /// Fits the comb inside `fit` while the view itself is `size`, so the
    /// backdrop can fill the whole screen with the comb in one part of it.
    public init(size: CGSize, balance: Balance, fitting fit: CGRect) {
        self.balance = balance
        self.size = size
        self.centre = CGPoint(x: fit.midX, y: fit.midY)
        let shorter = min(fit.width, fit.height)
        let span = CGFloat(balance.rimRadius) * 2
        self.scale = span > 0 ? (shorter * Self.fill) / span : 1
    }

    private init(centre: CGPoint, scale: CGFloat, size: CGSize, balance: Balance) {
        self.centre = centre
        self.scale = scale
        self.size = size
        self.balance = balance
    }

    /// The same mapping, zoomed about the centre. Used to make the comb
    /// "punch" on a hit without moving anything in the engine.
    public func scaled(by factor: CGFloat) -> CombGeometry {
        CombGeometry(centre: centre, scale: scale * factor, size: size, balance: balance)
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
                         nudge: CombNudge = .still,
                         cornerRadius: Double = 0) -> Path {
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

        let points = corners.map { corner -> CGPoint in
            let rx = cos(radians) * corner.0 - sin(radians) * corner.1
            let ry = sin(radians) * corner.0 + cos(radians) * corner.1
            return point(x: baseX + rx, y: baseY + ry, nudge: nudge)
        }

        var path = Path()
        let radius = length(cornerRadius)
        if radius <= 0 {
            path.addLines(points)
            path.closeSubpath()
            return path
        }
        // Round each corner by arcing between its two edges, starting from the
        // middle of the last edge so the outline closes smoothly.
        let last = points[points.count - 1]
        path.move(to: CGPoint(x: (last.x + points[0].x) / 2, y: (last.y + points[0].y) / 2))
        for index in points.indices {
            let corner = points[index]
            let next = points[(index + 1) % points.count]
            path.addArc(tangent1End: corner, tangent2End: next, radius: radius)
        }
        path.closeSubpath()
        return path
    }

    /// The midpoints of a cell's outer and inner edges, in view space. A
    /// gradient between them lights the cell from outside in, whichever way
    /// it faces.
    public func cellAxis(distance: Double,
                         depth: Double,
                         gap: Double,
                         angleDegrees: Double,
                         nudge: CombNudge = .still) -> (outer: CGPoint, inner: CGPoint) {
        let radians = angleDegrees * .pi / 180
        let outerReach = distance + depth - gap / 2
        let innerReach = distance + gap / 2
        return (point(x: sin(radians) * outerReach, y: -cos(radians) * outerReach, nudge: nudge),
                point(x: sin(radians) * innerReach, y: -cos(radians) * innerReach, nudge: nudge))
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
