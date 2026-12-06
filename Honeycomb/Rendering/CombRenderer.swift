import SwiftUI

/// Draws one frame of the comb into a SwiftUI `Canvas`.
///
/// It reads engine state and writes pixels, and holds nothing of its own, so
/// changing how the game looks can never change how it plays.
public struct CombRenderer {

    public let theme: Theme
    public let geometry: CombGeometry
    /// Draws the board in muted colours, for menu backdrops and the idle state.
    public let muted: Bool

    public init(theme: Theme, geometry: CombGeometry, muted: Bool = false) {
        self.theme = theme
        self.geometry = geometry
        self.muted = muted
    }

    public func draw(_ engine: GameEngine, into context: inout GraphicsContext) {
        let nudge = CombNudge(dx: CGFloat(engine.comb.nudge.dx),
                              dy: CGFloat(engine.comb.nudge.dy))

        drawRim(engine, into: &context)
        drawEmptyChambers(engine, nudge: nudge, into: &context)

        for stack in engine.comb.stacks {
            for cell in stack {
                draw(cell, balance: engine.balance, nudge: nudge, into: &context)
            }
        }
        for cell in engine.travellingCells {
            draw(cell, balance: engine.balance, nudge: nudge, into: &context)
        }

        drawHub(engine, nudge: nudge, into: &context)
        drawChainTimer(engine, nudge: nudge, into: &context)
        drawFloatingTexts(engine, nudge: nudge, into: &context)
    }

    // MARK: Structure

    private func drawRim(_ engine: GameEngine, into context: inout GraphicsContext) {
        let path = geometry.hexagonPath(circumradius: engine.balance.rimRadius,
                                        angleDegrees: 30)
        context.fill(path, with: .color(theme.rim.opacity(muted ? 0.5 : 1)))
    }

    /// A faint outline of the chambers still waiting to be filled, so the
    /// player can see how much room is left on each face at a glance.
    private func drawEmptyChambers(_ engine: GameEngine,
                                   nudge: CombNudge,
                                   into context: inout GraphicsContext) {
        guard !muted else { return }
        let balance = engine.balance
        var path = Path()
        for face in 0..<engine.comb.faces {
            let filled = engine.comb.stacks[face].count
            guard filled < balance.rows else { continue }
            // A cell lodged on `face` points 60f + 30 degrees off the hub.
            let heading = engine.comb.angle + 30 + 60 * Double(face)
            for row in filled..<balance.rows {
                let distance = balance.hubInradius + balance.cellDepth * Double(row)
                path.addPath(geometry.cellPath(distance: distance,
                                               depth: balance.cellDepth,
                                               gap: balance.cellGap,
                                               angleDegrees: heading,
                                               nudge: nudge))
            }
        }
        context.fill(path, with: .color(theme.background.opacity(0.28)))
    }

    private func drawHub(_ engine: GameEngine,
                         nudge: CombNudge,
                         into context: inout GraphicsContext) {
        let angle = engine.comb.angle
        let outer = geometry.hexagonPath(circumradius: engine.balance.hubRadius,
                                         angleDegrees: angle,
                                         nudge: nudge)
        context.fill(outer, with: .color(theme.hub))

        let inlay = geometry.hexagonPath(circumradius: engine.balance.hubRadius * 0.62,
                                         angleDegrees: angle,
                                         nudge: nudge)
        context.fill(inlay, with: .color(theme.hubInlay))
    }

    private func draw(_ cell: Cell,
                      balance: Balance,
                      nudge: CombNudge,
                      into context: inout GraphicsContext) {
        guard cell.presence > 0 else { return }
        let path = geometry.cellPath(distance: cell.distance,
                                     depth: balance.cellDepth,
                                     gap: balance.cellGap,
                                     angleDegrees: cell.angle,
                                     nudge: nudge)

        let fill: Color = muted ? theme.muted(for: cell.color) : theme.color(for: cell.color)

        // Dissolving cells brighten as they go, so a clear reads as a flash
        // rather than as something merely disappearing.
        context.opacity = cell.presence * cell.entryProgress
        context.fill(path, with: .color(fill))

        if cell.phase == .dissolving {
            context.opacity = (1 - cell.presence) * 0.9
            context.fill(path, with: .color(.white))
        } else if cell.impact > 0 {
            context.opacity = cell.impact * 0.5
            context.fill(path, with: .color(.white))
        }
        context.opacity = 1
    }

    /// The chain timer: a ring around the hub that sweeps away as the window
    /// closes. It sits where the player is already looking.
    private func drawChainTimer(_ engine: GameEngine,
                                nudge: CombNudge,
                                into context: inout GraphicsContext) {
        let progress = engine.chainProgress
        guard progress > 0 else { return }

        let radius = geometry.length(engine.balance.hubRadius * 0.82)
        let origin = geometry.point(x: 0, y: 0, nudge: nudge)
        let width = geometry.length(5)

        var path = Path()
        path.addArc(center: origin,
                    radius: radius,
                    startAngle: .degrees(-90),
                    endAngle: .degrees(-90 + 360 * progress),
                    clockwise: false)

        context.stroke(path,
                       with: .color(theme.color(for: engine.lastClearedColor)),
                       style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func drawFloatingTexts(_ engine: GameEngine,
                                   nudge: CombNudge,
                                   into context: inout GraphicsContext) {
        for text in engine.floatingTexts {
            let origin = geometry.point(x: text.x, y: text.y, nudge: nudge)
            let colour = text.color.map { theme.color(for: $0) } ?? theme.primaryText
            var resolved = context.resolve(
                Text(text.text)
                    .font(.system(size: geometry.length(30),
                                  weight: .heavy,
                                  design: .rounded))
            )
            resolved.shading = .color(colour.opacity(min(1, text.presence)))
            let size = resolved.measure(in: CGSize(width: 400, height: 200))
            context.draw(resolved,
                         at: CGPoint(x: origin.x, y: origin.y - size.height / 2))
        }
    }
}
