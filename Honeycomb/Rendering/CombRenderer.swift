import SwiftUI

/// Draws one frame of the comb into a SwiftUI `Canvas`.
///
/// It reads engine and effects state and writes pixels, and holds nothing of
/// its own, so changing how the game looks can never change how it plays.
///
/// The look is flat, the way the hex games that did this best were flat: six
/// wedges radiate from the comb and turn with it, hexagon outlines flow out
/// from the rim on every beat, and the cells are solid cel-shaded blocks.
/// Nothing is blurred. Rhythm is carried by shape and timing, not by glow.
///
/// Layers, back to front: ground and wedges, beat waves, the spectrum meter,
/// the rim, empty chambers, cells, the hub, then shockwaves, shards, score
/// labels and full-screen flashes.
public struct CombRenderer {

    public let theme: Theme
    public let geometry: CombGeometry
    public let effects: Effects?
    /// Draws the board dimmed, for the idle state.
    public let muted: Bool

    /// Corner rounding on every cell, in logical units.
    public static let cornerRadius = 1.4
    /// Outlines in flight between the rim and the edge of the screen.
    public static let waves = 3
    /// Lit segments a meter bar can show.
    public static let meterSegments = 8

    public init(theme: Theme, geometry: CombGeometry, effects: Effects? = nil, muted: Bool = false) {
        self.theme = theme
        self.geometry = geometry
        self.effects = effects
        self.muted = muted
    }

    public func draw(_ engine: GameEngine, into context: inout GraphicsContext) {
        let beat = effects?.beat ?? .zero
        let punch = 1 + 0.03 * (effects?.punch ?? 0) + 0.012 * beat.downbeatPulse
        let g = geometry.scaled(by: CGFloat(punch))
        let nudge = CombNudge(dx: CGFloat(engine.comb.nudge.dx), dy: CGFloat(engine.comb.nudge.dy))

        drawGround(engine, beat: beat, into: &context)
        drawBeatWaves(g, engine, beat: beat, into: &context)
        if let effects { drawMeter(effects, into: &context) }
        drawRim(g, engine, beat: beat, into: &context)
        drawChambers(g, engine, beat: beat, nudge: nudge, into: &context)
        drawCells(litCells(g, engine, nudge: nudge), into: &context)
        drawHub(g, engine, beat: beat, nudge: nudge, into: &context)
        drawChainTimer(g, engine, nudge: nudge, into: &context)

        if let effects, !muted {
            drawShockwaves(effects, g, engine, into: &context)
            drawSparks(effects, g, into: &context)
            drawShards(effects, g, into: &context)
        }
        drawFloatingTexts(g, engine, nudge: nudge, into: &context)
        if let effects {
            drawLaneFlashes(effects, into: &context)
            drawScreenFlash(effects, beat: beat, into: &context)
        }
    }

    // MARK: Helpers

    private var failure: Double { effects?.failure ?? 0 }
    private var danger: Double { effects?.danger ?? 0 }

    /// A point `reach` view points from `centre`, heading clockwise from up.
    private func heading(_ degrees: Double, reach: CGFloat, from centre: CGPoint) -> CGPoint {
        let radians = degrees * .pi / 180
        return CGPoint(x: centre.x + CGFloat(sin(radians)) * reach,
                       y: centre.y - CGFloat(cos(radians)) * reach)
    }

    private var cellTint: RGB? {
        if case .cell(let tint) = effects?.tint { return theme.cells[tint] }
        return nil
    }

    // MARK: Stage

    /// A flat ground and six wedges radiating from the comb, alternating
    /// light and dark and turning with it. The light wedges brighten on the
    /// beat and borrow the colour of the last clear, so the whole screen is
    /// the speaker cone.
    private func drawGround(_ engine: GameEngine, beat: BeatPosition, into context: inout GraphicsContext) {
        let size = geometry.size
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(theme.ground.color))

        let bloom = effects?.bloom ?? 0
        var light = theme.wedgeLight.mixed(with: theme.accent, 0.07 * beat.pulse + 0.05 * beat.downbeatPulse)
        var dark = theme.wedgeDark
        if let tint = cellTint {
            light = light.mixed(with: tint, 0.16 * bloom)
            dark = dark.mixed(with: tint, 0.05 * bloom)
        }
        light = light.mixed(with: theme.danger, 0.2 * danger)
        dark = dark.mixed(with: theme.danger, 0.08 * danger)
        light = light.mixed(with: theme.ground, 0.7 * failure)
        dark = dark.mixed(with: theme.ground, 0.7 * failure)
        if muted {
            light = light.mixed(with: theme.ground, 0.4)
            dark = dark.mixed(with: theme.ground, 0.4)
        }

        let centre = geometry.centre
        let far = CGFloat(hypot(size.width, size.height)) * 1.5
        var lit = Path()
        var shade = Path()
        for wedge in 0..<6 {
            let start = engine.comb.angle + 60 * Double(wedge)
            var path = Path()
            path.move(to: centre)
            path.addLine(to: heading(start, reach: far, from: centre))
            path.addLine(to: heading(start + 60, reach: far, from: centre))
            path.closeSubpath()
            if wedge % 2 == 0 { lit.addPath(path) } else { shade.addPath(path) }
        }
        context.fill(shade, with: .color(dark.color))
        context.fill(lit, with: .color(light.color))
    }

    /// Hexagon outlines that leave the rim on every beat and travel out to
    /// the edge of the screen: the beat made visible as a shape, not a dot.
    private func drawBeatWaves(_ g: CombGeometry, _ engine: GameEngine, beat: BeatPosition,
                               into context: inout GraphicsContext) {
        guard !muted else { return }
        let rim = engine.balance.rimRadius
        let colour = theme.line.mixed(with: theme.danger, danger)
        for k in 0..<Self.waves {
            let age = (Double(k) + beat.phase) / Double(Self.waves)
            let radius = rim * (1.08 + 0.95 * age)
            let alpha = (1 - age) * 0.55 * (1 - 0.6 * failure)
            guard alpha > 0.01 else { continue }
            let path = g.hexagonPath(circumradius: radius, angleDegrees: 30)
            context.stroke(path, with: .color(colour.opacity(alpha)),
                           lineWidth: g.length(1.6 + 2.4 * (1 - age) * (k == 0 ? beat.pulse : 0)))
        }
    }

    /// A segmented LED meter along the bottom edge, mirrored small along the
    /// top: hardware, not a visualiser. Segments light from the bottom up and
    /// the top lit segment of each bar is its peak cap.
    private func drawMeter(_ effects: Effects, into context: inout GraphicsContext) {
        let bars = effects.spectrum
        guard !bars.isEmpty else { return }
        let size = geometry.size
        let count = bars.count
        let slot = size.width / CGFloat(count)
        let width = (slot * 0.64).rounded()
        let segments = Self.meterSegments
        let tall = size.height * 0.105
        let pitch = tall / CGFloat(segments)
        let segmentHeight = max(2, pitch - 3)
        let fade = 1 - 0.7 * failure

        var colour = theme.accent
        if let tint = effects.spectrumTint.flatMap({ theme.cells[$0] }) {
            colour = colour.mixed(with: tint, 0.6 * min(1, effects.bloom))
        }
        colour = colour.mixed(with: theme.danger, danger)

        // One path per brightness step keeps a full meter to a handful of
        // fills.
        let steps = 4
        var lowRows = [Path](repeating: Path(), count: steps)
        var caps = Path()
        var topRow = Path()

        for (index, raw) in bars.enumerated() {
            let level = min(1, max(0, raw))
            let lit = Int((level * Double(segments)).rounded())
            guard lit > 0 else { continue }
            let x = (slot * (CGFloat(index) + 0.5) - width / 2).rounded()
            for s in 0..<lit {
                let y = size.height - CGFloat(s + 1) * pitch
                let rect = CGRect(x: x, y: y, width: width, height: segmentHeight)
                if s == lit - 1 && lit >= 3 {
                    caps.addRect(rect)
                } else {
                    lowRows[min(steps - 1, s * steps / segments)].addRect(rect)
                }
            }
            // The top row hangs from the edge, half as tall.
            for s in 0..<max(1, lit / 2) {
                topRow.addRect(CGRect(x: x, y: CGFloat(s) * pitch + 2, width: width, height: segmentHeight))
            }
        }
        for (step, path) in lowRows.enumerated() where !path.isEmpty {
            let alpha = (0.28 + 0.5 * Double(step) / Double(steps - 1)) * fade
            context.fill(path, with: .color(colour.opacity(alpha)))
        }
        context.fill(caps, with: .color(theme.ink.mixed(with: colour, 0.25).opacity(0.95 * fade)))
        context.fill(topRow, with: .color(colour.opacity(0.32 * fade)))
    }

    private func drawRim(_ g: CombGeometry, _ engine: GameEngine, beat: BeatPosition,
                         into context: inout GraphicsContext) {
        let path = g.hexagonPath(circumradius: engine.balance.rimRadius, angleDegrees: 30)
        // In danger the rim throbs on every half beat.
        let halfBeat = (beat.phase * 2).truncatingRemainder(dividingBy: 1)
        let alarm = danger * exp(-halfBeat * 5)
        var colour = theme.accent.mixed(with: theme.danger, danger)
        colour = colour.mixed(with: theme.line, 0.75 * failure)
        if muted { colour = colour.mixed(with: theme.line, 0.6) }
        context.stroke(path, with: .color(colour.color),
                       style: StrokeStyle(lineWidth: g.length(2.6 + 2.2 * beat.downbeatPulse + 2 * alarm),
                                          lineJoin: .miter))
    }

    /// Empty chambers show how much room each face has left. A wave of light
    /// runs outward through them on every beat.
    private func drawChambers(_ g: CombGeometry, _ engine: GameEngine, beat: BeatPosition,
                              nudge: CombNudge, into context: inout GraphicsContext) {
        let balance = engine.balance
        let crest = beat.phase * Double(balance.rows + 2) - 1
        for row in 0..<balance.rows {
            var path = Path()
            for face in 0..<engine.comb.faces where engine.comb.stacks[face].count <= row {
                // A cell lodged on `face` points 60f + 30 degrees off the hub.
                let heading = engine.comb.angle + 30 + 60 * Double(face)
                let distance = balance.hubInradius + balance.cellDepth * Double(row)
                path.addPath(g.cellPath(distance: distance, depth: balance.cellDepth, gap: balance.cellGap,
                                        angleDegrees: heading, nudge: nudge,
                                        cornerRadius: Self.cornerRadius))
            }
            guard !path.isEmpty else { continue }
            let wave = muted ? 0 : max(0, 1 - abs(Double(row) - crest) / 1.4)
            let alpha = (0.2 + 0.16 * wave) * (1 - 0.5 * failure)
            context.fill(path, with: .color(theme.ground.mixed(with: theme.line, 0.55).opacity(alpha)))
        }
    }

    // MARK: Cells

    private struct LitCell {
        var path: Path
        var look: CellLook
        var alpha: Double
        var outer: CGPoint
        var inner: CGPoint
        /// White overlay: full while dissolving, a blink on landing.
        var flash: Double
    }

    private func litCells(_ g: CombGeometry, _ engine: GameEngine, nudge: CombNudge) -> [LitCell] {
        let balance = engine.balance
        var looks: [CellColor: CellLook] = [:]
        for colour in CellColor.allCases { looks[colour] = theme.look(for: colour) }

        var result: [LitCell] = []
        func add(_ cell: Cell) {
            guard cell.presence > 0, let look = looks[cell.color] else { return }
            let path = g.cellPath(distance: cell.distance, depth: balance.cellDepth, gap: balance.cellGap,
                                  angleDegrees: cell.angle, nudge: nudge, cornerRadius: Self.cornerRadius)
            let axis = g.cellAxis(distance: cell.distance, depth: balance.cellDepth, gap: balance.cellGap,
                                  angleDegrees: cell.angle, nudge: nudge)
            // A clearing cell goes white at once and then thins out: the hit
            // frame every action game uses to say "that connected".
            let flash = cell.phase == .dissolving ? 1 : cell.impact * 0.7
            result.append(LitCell(path: path, look: look,
                                  alpha: cell.presence * cell.entryProgress * (muted ? 0.5 : 1),
                                  outer: axis.outer, inner: axis.inner, flash: flash))
        }
        for stack in engine.comb.stacks { stack.forEach(add) }
        engine.travellingCells.forEach(add)
        return result
    }

    private func drawCells(_ cells: [LitCell], into context: inout GraphicsContext) {
        for cell in cells {
            context.opacity = cell.alpha
            context.fill(cell.path, with: .linearGradient(cell.look.body,
                                                          startPoint: cell.outer, endPoint: cell.inner))
            if cell.flash > 0.01 {
                context.fill(cell.path, with: .color(.white.opacity(min(1, cell.flash) * 0.92)))
            }
        }
        context.opacity = 1

        // After a loss the colour drains out of the board.
        if failure > 0.01 {
            var grey = context
            grey.blendMode = .saturation
            for cell in cells {
                grey.fill(cell.path, with: .color(Color(white: 0.5).opacity(failure * 0.9)))
            }
        }
    }

    // MARK: Hub

    private func drawHub(_ g: CombGeometry, _ engine: GameEngine, beat: BeatPosition,
                         nudge: CombNudge, into context: inout GraphicsContext) {
        let radius = engine.balance.hubRadius
        let angle = engine.comb.angle
        let hubFlash = effects?.hubFlash ?? 0
        let outline = g.hexagonPath(circumradius: radius, angleDegrees: angle, nudge: nudge)

        context.fill(outline, with: .color(theme.ground.deeper(0.25).color))
        var edge = theme.accent.mixed(with: theme.ink, 0.5 * hubFlash).mixed(with: theme.line, 0.75 * failure)
        if muted { edge = edge.mixed(with: theme.line, 0.6) }
        context.stroke(outline, with: .color(edge.color),
                       style: StrokeStyle(lineWidth: g.length(2.6 + 1.6 * hubFlash), lineJoin: .miter))

        let inlay = g.hexagonPath(circumradius: radius * 0.62, angleDegrees: angle, nudge: nudge)
        context.stroke(inlay, with: .color(theme.line.opacity(0.7)), lineWidth: g.length(1.2))

        // A solid heart at the very centre, struck by the beat.
        let heart = g.hexagonPath(circumradius: 13 * (1 + 0.32 * beat.pulse + 0.35 * hubFlash),
                                  angleDegrees: angle, nudge: nudge)
        context.fill(heart, with: .color(edge.opacity(muted ? 0.5 : 1)))
    }

    /// The chain timer: a band around the hub that runs out as the window
    /// closes, in the colour of the chain. It sits where the player is
    /// already looking.
    private func drawChainTimer(_ g: CombGeometry, _ engine: GameEngine, nudge: CombNudge,
                                into context: inout GraphicsContext) {
        let progress = engine.chainProgress
        guard progress > 0 else { return }
        let centre = g.point(x: 0, y: 0, nudge: nudge)
        let radius = g.length(engine.balance.hubRadius * 0.8)
        let style = StrokeStyle(lineWidth: g.length(6), lineCap: .butt)

        var track = Path()
        track.addArc(center: centre, radius: radius, startAngle: .degrees(0), endAngle: .degrees(360),
                     clockwise: false)
        context.stroke(track, with: .color(theme.line.opacity(0.45)), style: style)

        var path = Path()
        path.addArc(center: centre, radius: radius,
                    startAngle: .degrees(-90),
                    endAngle: .degrees(-90 + 360 * progress),
                    clockwise: false)
        context.stroke(path, with: .color(theme.color(for: engine.lastClearedColor)), style: style)
    }

    // MARK: Effects

    /// Hexagonal shockwaves off a clear, solid and thinning as they go.
    private func drawShockwaves(_ effects: Effects, _ g: CombGeometry, _ engine: GameEngine,
                                into context: inout GraphicsContext) {
        for ring in effects.rings where ring.delay <= 0 {
            let f = ring.fraction
            let colour = ring.color.map { theme.cells[$0] ?? theme.ink } ?? theme.ink
            let path = g.hexagonPath(circumradius: ring.radius, angleDegrees: engine.comb.angle)
            context.stroke(path, with: .color(colour.opacity(min(1, f * 1.4) * ring.strength)),
                           style: StrokeStyle(lineWidth: g.length(ring.width * 1.3 * f), lineJoin: .miter))
        }
    }

    /// A small hexagon that snaps open where a cell lands.
    private func drawSparks(_ effects: Effects, _ g: CombGeometry, into context: inout GraphicsContext) {
        for spark in effects.sparks {
            let f = spark.fraction
            let colour = theme.look(for: spark.color).highlight
            let centre = g.point(x: spark.x, y: spark.y)
            let reach = g.length(3 + 13 * (1 - f))
            var path = Path()
            path.addLines((0..<6).map { heading(Double($0) * 60 + 30, reach: reach, from: centre) })
            path.closeSubpath()
            context.stroke(path, with: .color(colour.opacity(f)), lineWidth: g.length(1.8 * f + 0.4))
        }
    }

    /// Shards: flat diamonds that point the way they fly. Batched by colour
    /// and a few steps of opacity, so a burst of hundreds costs a couple of
    /// dozen fills.
    private func drawShards(_ effects: Effects, _ g: CombGeometry, into context: inout GraphicsContext) {
        guard !effects.particles.isEmpty else { return }
        let colours = CellColor.allCases
        let steps = 3
        var buckets: [Int: Path] = [:]
        for particle in effects.particles {
            let f = particle.fraction
            let step = min(steps - 1, Int(f * Double(steps)))
            let colourIndex = particle.color.flatMap { colours.firstIndex(of: $0) } ?? colours.count
            let speed = max(1e-6, hypot(particle.vx, particle.vy))
            let dx = CGFloat(particle.vx / speed)
            let dy = CGFloat(particle.vy / speed)
            let length = g.length(particle.size * (1.2 + 1.6 * f))
            let width = g.length(particle.size * 0.55 * (0.5 + 0.5 * f))
            let c = g.point(x: particle.x, y: particle.y)
            let key = colourIndex * steps + step
            var path = buckets[key] ?? Path()
            path.move(to: CGPoint(x: c.x + dx * length, y: c.y + dy * length))
            path.addLine(to: CGPoint(x: c.x - dy * width, y: c.y + dx * width))
            path.addLine(to: CGPoint(x: c.x - dx * length * 0.5, y: c.y - dy * length * 0.5))
            path.addLine(to: CGPoint(x: c.x + dy * width, y: c.y - dx * width))
            path.closeSubpath()
            buckets[key] = path
        }
        for (key, path) in buckets {
            let colourIndex = key / steps
            let alpha = (Double(key % steps) + 1) / Double(steps)
            let colour = colourIndex < colours.count
                ? (theme.cells[colours[colourIndex]] ?? theme.ink)
                : theme.ink
            context.fill(path, with: .color(colour.opacity(alpha)))
        }
    }

    /// Points and chain calls, set like a fighting game's hit numbers: black,
    /// compressed, leaning forward, with a hard offset shadow instead of a
    /// glow.
    private func drawFloatingTexts(_ g: CombGeometry, _ engine: GameEngine, nudge: CombNudge,
                                   into context: inout GraphicsContext) {
        for text in engine.floatingTexts {
            let origin = g.point(x: text.x, y: text.y, nudge: nudge)
            let isChain = text.color == nil
            let alpha = min(1, text.presence)
            let font = Font.system(size: g.length(isChain ? 40 : 28), weight: .black)
                .width(.compressed).italic()
            var resolved = context.resolve(Text(text.text).font(font))

            let shadowOffset = g.length(isChain ? 3.5 : 2.5)
            resolved.shading = .color((isChain ? theme.accent : RGB.black).opacity(alpha * (isChain ? 1 : 0.7)))
            context.draw(resolved, at: CGPoint(x: origin.x + shadowOffset, y: origin.y + shadowOffset))

            let fill = text.color.map { theme.look(for: $0).highlight } ?? theme.ink
            resolved.shading = .color(fill.opacity(alpha))
            context.draw(resolved, at: origin)
        }
    }

    // MARK: Screen

    /// The half of the screen that was tapped answers with a solid bar at its
    /// edge, so every touch is acknowledged even mid-turn.
    private func drawLaneFlashes(_ effects: Effects, into context: inout GraphicsContext) {
        let size = geometry.size
        func lane(_ amount: Double, colour: RGB, fromLeft: Bool) {
            guard amount > 0.01 else { return }
            let wash = size.width * 0.16
            let washRect = CGRect(x: fromLeft ? 0 : size.width - wash, y: 0, width: wash, height: size.height)
            context.fill(Path(washRect), with: .color(colour.opacity(0.07 * amount)))
            let bar = CGRect(x: fromLeft ? 0 : size.width - 6, y: 0, width: 6, height: size.height)
            context.fill(Path(bar), with: .color(colour.opacity(amount)))
        }
        lane(effects.leftFlash, colour: theme.accent, fromLeft: true)
        lane(effects.rightFlash, colour: theme.ink, fromLeft: false)
    }

    private func drawScreenFlash(_ effects: Effects, beat: BeatPosition, into context: inout GraphicsContext) {
        let size = geometry.size

        // Near overflow, a warning frame pulses on the half beat.
        if effects.danger > 0.05 {
            let halfBeat = (beat.phase * 2).truncatingRemainder(dividingBy: 1)
            let pulse = 0.5 + 0.5 * exp(-halfBeat * 5)
            let width = 10 * effects.danger * pulse
            let frame = Path(CGRect(origin: .zero, size: size).insetBy(dx: width / 2, dy: width / 2))
            context.stroke(frame, with: .color(theme.danger.opacity(0.85 * effects.danger)), lineWidth: width)
        }

        guard effects.screenFlash > 0.01 else { return }
        let colour: RGB
        switch effects.tint {
        case .white:            colour = .white
        case .cell(let cell):   colour = theme.cells[cell] ?? .white
        case .danger:           colour = theme.danger
        }
        context.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .color(colour.opacity(effects.screenFlash * 0.7)))
    }
}
