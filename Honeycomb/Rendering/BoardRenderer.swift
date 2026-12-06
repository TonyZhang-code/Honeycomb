import SwiftUI

/// Draws one frame of the game into a SwiftUI `Canvas`.
///
/// It reads engine state and writes pixels; it holds no state of its own, so
/// changing how the game looks never risks changing how it plays.
public struct BoardRenderer {

    public let theme: Theme
    public let geometry: BoardGeometry
    public let dimmed: Bool

    public init(theme: Theme, geometry: BoardGeometry, dimmed: Bool = false) {
        self.theme = theme
        self.geometry = geometry
        self.dimmed = dimmed
    }

    public func draw(_ engine: GameEngine, into context: inout GraphicsContext) {
        let offset = BoardOffset(dx: CGFloat(engine.shakeOffset.dx),
                                 dy: CGFloat(engine.shakeOffset.dy))
        let tunables = engine.tunables

        drawBoundary(engine, offset: offset, into: &context)
        drawComboRing(engine, offset: offset, into: &context)

        for stack in engine.board.stacks {
            for block in stack {
                draw(block, tunables: tunables, offset: offset, into: &context)
            }
        }
        for block in engine.fallingBlocks {
            draw(block, tunables: tunables, offset: offset, into: &context)
        }

        drawCentreHexagon(engine, offset: offset, into: &context)
        drawFloatingTexts(engine, offset: offset, into: &context)
    }

    // MARK: Pieces

    private func drawBoundary(_ engine: GameEngine,
                              offset: BoardOffset,
                              into context: inout GraphicsContext) {
        let path = geometry.hexagonPath(circumradius: engine.tunables.boardRadius,
                                        angleDegrees: 30)
        context.fill(path, with: .color(theme.boardOutline.opacity(dimmed ? 0.45 : 1)))
    }

    private func drawCentreHexagon(_ engine: GameEngine,
                                   offset: BoardOffset,
                                   into context: inout GraphicsContext) {
        let path = geometry.hexagonPath(circumradius: engine.tunables.hexSideLength,
                                        angleDegrees: engine.board.angle,
                                        offset: offset)
        context.fill(path, with: .color(theme.hexFill))
    }

    private func draw(_ block: Block,
                      tunables: Tunables,
                      offset: BoardOffset,
                      into context: inout GraphicsContext) {
        guard block.opacity > 0 else { return }
        let growth = block.growthProgress(over: tunables.spawnGrowthFrames)
        let path = geometry.blockPath(distanceFromCentre: block.distanceFromCentre,
                                      height: tunables.blockHeight,
                                      angleDegrees: block.angle,
                                      growth: growth,
                                      offset: offset)

        let fill: Color
        if block.phase == .clearing || block.phase == .gone {
            fill = .white
        } else if dimmed {
            fill = theme.tint(for: block.color)
        } else {
            fill = theme.color(for: block.color)
        }

        context.opacity = block.opacity
        context.fill(path, with: .color(fill))
        if block.flash > 0 {
            context.opacity = block.opacity * block.flash
            context.fill(path, with: .color(.white))
        }
        context.opacity = 1
    }

    /// The segmented ring on the outer hexagon that counts down the combo window.
    private func drawComboRing(_ engine: GameEngine,
                               offset: BoardOffset,
                               into context: inout GraphicsContext) {
        let progress = engine.comboProgress
        guard progress > 0 else { return }

        let colour = theme.color(for: engine.lastClearedColor)
        // Twelve points around the outer hexagon — its corners and the middle
        // of each edge — so the ring drains one half-edge at a time.
        let corners = geometry.hexagonVertices(circumradius: engine.tunables.boardRadius,
                                               angleDegrees: 30,
                                               offset: offset)
        var ring: [CGPoint] = []
        for index in 0..<6 {
            let current = corners[index]
            let next = corners[(index + 1) % 6]
            ring.append(current)
            ring.append(CGPoint(x: (current.x + next.x) / 2,
                                y: (current.y + next.y) / 2))
        }

        let filled = progress * Double(ring.count)
        var path = Path()
        for segment in 0..<ring.count {
            let remaining = filled - Double(segment)
            guard remaining > 0 else { break }
            let fraction = min(1, remaining)
            let start = ring[segment]
            let end = ring[(segment + 1) % ring.count]
            path.move(to: start)
            path.addLine(to: CGPoint(x: start.x + (end.x - start.x) * fraction,
                                     y: start.y + (end.y - start.y) * fraction))
        }
        context.stroke(path,
                       with: .color(colour),
                       style: StrokeStyle(lineWidth: geometry.length(5), lineCap: .round))
    }

    private func drawFloatingTexts(_ engine: GameEngine,
                                   offset: BoardOffset,
                                   into context: inout GraphicsContext) {
        for text in engine.floatingTexts {
            let origin = geometry.point(x: text.x, y: text.y, offset: offset)
            let colour = text.color.map { theme.color(for: $0) } ?? theme.scoreText
            var resolved = context.resolve(
                Text(text.text)
                    .font(.system(size: geometry.length(34), weight: .heavy, design: .rounded))
                    .foregroundColor(colour)
            )
            resolved.shading = .color(colour.opacity(text.opacity))
            let size = resolved.measure(in: CGSize(width: 400, height: 200))
            context.draw(resolved,
                         at: CGPoint(x: origin.x, y: origin.y - size.height / 2))
        }
    }
}
