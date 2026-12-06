import CoreGraphics
import SwiftUI
import Foundation

/// A screen-space nudge in logical units, used for impact shakes.
public struct BoardOffset: Equatable, Sendable {
    public var dx: CGFloat
    public var dy: CGFloat
    public static let zero = BoardOffset(dx: 0, dy: 0)
    public init(dx: CGFloat, dy: CGFloat) {
        self.dx = dx
        self.dy = dy
    }
}

/// Maps the engine's logical, centre-origin coordinates onto a view.
///
/// The board is a fixed logical size; this struct works out the scale that
/// makes it fill the available space with a comfortable margin, so the game
/// looks identical on an iPhone SE and an iPad.
public struct BoardGeometry {

    public let centre: CGPoint
    public let scale: CGFloat
    public let tunables: Tunables

    /// Fraction of the shorter screen edge the board should occupy.
    public static let fillFactor: CGFloat = 0.86

    public init(size: CGSize, tunables: Tunables) {
        self.tunables = tunables
        self.centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let shorter = min(size.width, size.height)
        let logicalDiameter = CGFloat(tunables.boardRadius) * 2
        self.scale = logicalDiameter > 0
            ? (shorter * Self.fillFactor) / logicalDiameter
            : 1
    }

    public func point(x: Double, y: Double, offset: BoardOffset = .zero) -> CGPoint {
        CGPoint(x: centre.x + (CGFloat(x) + offset.dx) * scale,
                y: centre.y + (CGFloat(y) + offset.dy) * scale)
    }

    public func length(_ value: Double) -> CGFloat {
        CGFloat(value) * scale
    }

    /// The four corners of a block, in view space.
    ///
    /// A block is a trapezoid: its inner edge is shorter than its outer edge
    /// because both lie on a hexagon, and a hexagon's side grows with radius.
    public func blockPath(distanceFromCentre: Double,
                          height: Double,
                          angleDegrees: Double,
                          growth: Double,
                          offset: BoardOffset = .zero) -> Path {
        let innerWidth = 2 * distanceFromCentre / 3.0.squareRoot()
        let outerWidth = 2 * (distanceFromCentre + height) / 3.0.squareRoot()
        let radians = angleDegrees * .pi / 180

        // Local corners, relative to the middle of the block.
        let corners: [(Double, Double)] = [
            (-innerWidth / 2 * growth,  height / 2),
            ( innerWidth / 2 * growth,  height / 2),
            ( outerWidth / 2 * growth, -height / 2),
            (-outerWidth / 2 * growth, -height / 2),
        ]

        let baseDistance = distanceFromCentre + height / 2
        let baseX = sin(radians) * baseDistance
        let baseY = -cos(radians) * baseDistance

        var path = Path()
        for (index, corner) in corners.enumerated() {
            let rotatedX = cos(radians) * corner.0 - sin(radians) * corner.1
            let rotatedY = sin(radians) * corner.0 + cos(radians) * corner.1
            let p = point(x: baseX + rotatedX, y: baseY + rotatedY, offset: offset)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    /// The six corners of a regular hexagon, in view space.
    public func hexagonVertices(circumradius: Double,
                                angleDegrees: Double,
                                offset: BoardOffset = .zero) -> [CGPoint] {
        let step = Double.pi / 3
        let start = angleDegrees * .pi / 180
        return (0..<6).map { index in
            let theta = start + step * Double(index)
            return point(x: -sin(theta) * circumradius,
                         y: cos(theta) * circumradius,
                         offset: offset)
        }
    }

    /// A regular hexagon, matching the original's vertex ordering so the
    /// rotation animation lines up with the blocks.
    public func hexagonPath(circumradius: Double,
                            angleDegrees: Double,
                            offset: BoardOffset = .zero) -> Path {
        var path = Path()
        for (index, vertex) in hexagonVertices(circumradius: circumradius,
                                               angleDegrees: angleDegrees,
                                               offset: offset).enumerated() {
            if index == 0 { path.move(to: vertex) } else { path.addLine(to: vertex) }
        }
        path.closeSubpath()
        return path
    }
}
