// Draws the App Store title asset in code, the same way `tools/icon.swift`
// draws the icon: change a number here and re-run instead of opening a
// design file.
//
//   swift tools/hero.swift <output-folder>
//
// Writes `hero-5244x2950.png` and `hero-3840x1646.png`, the two sizes App
// Store Connect accepts for the title asset.
//
// It carries no text. The asset is cropped to several shapes across the
// product page and search results, and the App Store lays its own title over
// it, so anything written here would either be cut or collide. What is left
// is the thing worth showing: the comb mid-turn, cel-shaded cells stacked on
// its faces, one flying in, a beat wave leaving the rim. Same shapes and same
// palette as `CombRenderer` and `Theme.hive`.
//
// The board is centred and sized off the shorter side, so both sizes are
// composed on their own rather than one being a crop of the other.

import AppKit
import CoreGraphics
import Foundation

// MARK: Colour

struct RGB {
    var r, g, b: Double
    init(_ hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }
    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    func mixed(_ o: RGB, _ t: Double) -> RGB {
        RGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t)
    }
    func lighter(_ t: Double) -> RGB { mixed(RGB(0xFFFFFF), t) }
    func deeper(_ t: Double) -> RGB { mixed(RGB(0x000000), t) }
    func cg(_ a: Double = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
}

/// `Theme.hive`, with the cell colours — the icon's palette.
enum Hive {
    static let ground = RGB(0x15120E)
    static let wedgeLight = RGB(0x2E2619)
    static let wedgeDark = RGB(0x1A1611)
    static let accent = RGB(0xFFAE00)
    static let ink = RGB(0xF4ECDD)
    static let line = RGB(0x5A5142)
    static let honey = RGB(0xFFC52E)
    static let leaf = RGB(0x1ED6A6)
    static let rose = RGB(0xFF4F64)
    static let dusk = RGB(0x3D6CFF)
}

// MARK: Canvas

func canvas(_ width: Int, _ height: Int, _ draw: (CGContext) -> Void) -> CGImage {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // y grows downward, like SwiftUI, so the geometry below reads the same
    // as CombGeometry.
    ctx.translateBy(x: 0, y: CGFloat(height))
    ctx.scaleBy(x: 1, y: -1)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    draw(ctx)
    return ctx.makeImage()!
}

func write(_ image: CGImage, to url: URL) {
    // Flattened: the store asset carries no alpha channel.
    let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

// MARK: Geometry

/// A point `reach` from `c`, heading clockwise from straight up.
func heading(_ degrees: Double, _ reach: CGFloat, from c: CGPoint) -> CGPoint {
    let a = degrees * .pi / 180
    return CGPoint(x: c.x + CGFloat(sin(a)) * reach, y: c.y - CGFloat(cos(a)) * reach)
}

/// A regular hexagon. `angle` 0 puts a corner straight up and down; 30 puts
/// corners left and right — the same convention as CombGeometry.
func hexagon(_ c: CGPoint, _ r: CGFloat, angle: Double) -> CGPath {
    let p = CGMutablePath()
    for k in 0..<6 {
        let pt = heading(angle + 60 * Double(k) + 180, r, from: c)
        if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    p.closeSubpath()
    return p
}

/// A polygon with every corner rounded by `radius`.
func rounded(_ pts: [CGPoint], _ radius: CGFloat) -> CGPath {
    let p = CGMutablePath()
    let last = pts[pts.count - 1]
    p.move(to: CGPoint(x: (last.x + pts[0].x) / 2, y: (last.y + pts[0].y) / 2))
    for i in pts.indices {
        p.addArc(tangent1End: pts[i], tangent2End: pts[(i + 1) % pts.count], radius: radius)
    }
    p.closeSubpath()
    return p
}

/// One comb cell, ported from `CombGeometry.cellPath`.
struct CellShape {
    let path: CGPath
    let outer: CGPoint
    let inner: CGPoint
}

func cell(_ c: CGPoint, distance: CGFloat, depth: CGFloat, gap: CGFloat, angle: Double,
          corner: CGFloat) -> CellShape {
    let inner = distance + gap / 2
    let outer = distance + depth - gap / 2
    let side = 1 - (gap / max(1, outer)) * 0.9
    let iw = 2 * inner / sqrt(3) * side
    let ow = 2 * outer / sqrt(3) * side
    let a = angle * .pi / 180
    let mid = (inner + outer) / 2
    let base = CGPoint(x: CGFloat(sin(a)) * mid, y: -CGFloat(cos(a)) * mid)
    let hd = (outer - inner) / 2
    let corners: [(CGFloat, CGFloat)] = [(-iw / 2, hd), (iw / 2, hd), (ow / 2, -hd), (-ow / 2, -hd)]
    let pts = corners.map { k -> CGPoint in
        let rx = CGFloat(cos(a)) * k.0 - CGFloat(sin(a)) * k.1
        let ry = CGFloat(sin(a)) * k.0 + CGFloat(cos(a)) * k.1
        return CGPoint(x: c.x + base.x + rx, y: c.y + base.y + ry)
    }
    return CellShape(path: rounded(pts, corner),
                     outer: heading(angle, outer, from: c),
                     inner: heading(angle, inner, from: c))
}

/// Three hard bands, lit outer edge to shaded inner edge: `CellLook`.
func celFill(_ ctx: CGContext, _ path: CGPath, _ base: RGB, from a: CGPoint, to b: CGPoint) {
    let l = base.lighter(0.42), s = base.deeper(0.28)
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                              colors: [l.cg(), l.cg(), base.cg(), base.cg(), s.cg(), s.cg()] as CFArray,
                              locations: [0, 0.2, 0.2, 0.8, 0.8, 1])!
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(gradient, start: a, end: b,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

func fill(_ ctx: CGContext, _ path: CGPath, _ colour: CGColor) {
    ctx.addPath(path)
    ctx.setFillColor(colour)
    ctx.fillPath()
}

// MARK: Type

/// `Font.display`: the compressed black the menus set the wordmark in.
///
/// The slant is left to `text(italic:)`. Asking the descriptor for the
/// italic trait on top of this throws the match back to SFNS-RegularItalic
/// and loses both the compression and the weight.
func displayFont(_ size: CGFloat) -> NSFont {
    NSFont.systemFont(ofSize: size, weight: .black, width: .compressed)
}

/// `Font.label`: the plain system face the menus set small copy in.
func labelFont(_ size: CGFloat, _ weight: NSFont.Weight = .bold) -> NSFont {
    NSFont.systemFont(ofSize: size, weight: weight)
}

/// Draws one line with its left edge at `x` and its baseline at `y`, in the
/// y-down space the rest of the drawing uses. Returns how wide it came out.
@discardableResult
func text(_ ctx: CGContext, _ string: String, _ font: NSFont, _ colour: RGB,
          x: CGFloat, baseline y: CGFloat, tracking: CGFloat = 0, alpha: Double = 1,
          italic: CGFloat = 0) -> CGFloat {
    var attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor(cgColor: colour.cg(alpha)) ?? .white,
    ]
    if tracking != 0 { attrs[.kern] = tracking }
    let line = CTLineCreateWithAttributedString(
        NSAttributedString(string: string, attributes: attrs))
    ctx.saveGState()
    // CoreText draws up the page; the canvas runs down it. `italic` leans
    // the glyphs from the same matrix — a synthetic oblique, which is what
    // SwiftUI's `.italic()` does to SF anyway.
    ctx.textMatrix = CGAffineTransform(a: 1, b: 0, c: italic, d: -1, tx: 0, ty: 0)
    ctx.textPosition = CGPoint(x: x, y: y)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
    return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
}

/// How wide one line comes out, without drawing it.
func measure(_ string: String, _ font: NSFont, tracking: CGFloat = 0) -> CGFloat {
    var attrs: [NSAttributedString.Key: Any] = [.font: font]
    if tracking != 0 { attrs[.kern] = tracking }
    let line = CTLineCreateWithAttributedString(
        NSAttributedString(string: string, attributes: attrs))
    return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
}

/// The beat bar the game rules across the top of a run: leaning dashes on
/// the sixteenth grid, the ones already played lit in the house colour.
func beatBar(_ ctx: CGContext, from x0: CGFloat, to x1: CGFloat, y: CGFloat, h: CGFloat,
             played: Double, count: Int = 76) {
    let pitch = (x1 - x0) / CGFloat(count)
    let w = pitch * 0.5
    let lean = h * 0.55
    for i in 0..<count {
        let x = x0 + CGFloat(i) * pitch
        let p = CGMutablePath()
        p.move(to: CGPoint(x: x + lean, y: y))
        p.addLine(to: CGPoint(x: x + w + lean, y: y))
        p.addLine(to: CGPoint(x: x + w, y: y + h))
        p.addLine(to: CGPoint(x: x, y: y + h))
        p.closeSubpath()
        let lit = Double(i) / Double(count) < played
        fill(ctx, p, lit ? Hive.accent.cg(0.9) : Hive.line.cg(0.28))
    }
}

/// The spectrum that stands along the foot of the game, driven by the
/// music. Fixed levels, so the picture is the same every time it is drawn.
func spectrum(_ ctx: CGContext, from x0: CGFloat, to x1: CGFloat, base: CGFloat,
              unit: CGFloat, count: Int = 64) {
    let levels: [CGFloat] = [
        0.18, 0.44, 0.30, 0.68, 0.92, 0.50, 0.34, 0.74, 1.00, 0.58, 0.26, 0.46,
        0.84, 0.38, 0.22, 0.56, 0.96, 0.42, 0.28, 0.70, 0.52, 0.20, 0.36, 0.62,
        0.88, 0.40, 0.24, 0.60, 0.98, 0.48, 0.30, 0.66,
    ]
    let tint = [Hive.honey, Hive.leaf, Hive.rose, Hive.dusk]
    let pitch = (x1 - x0) / CGFloat(count)
    let w = pitch * 0.46
    // More bars than the table has: stepping by five walks the whole table
    // before it comes back round, so the run does not read as a loop.
    // The loud bars take the cell colours in turn, so all four show up
    // rather than whichever one the index happened to land on.
    var loud = 0
    for i in 0..<count {
        let level = levels[(i * 5) % levels.count]
        let h = unit * (0.35 + level * 3.4)
        var colour = Hive.accent
        if level > 0.58 {
            colour = tint[loud % 4]
            loud += 1
        }
        let r = CGRect(x: x0 + CGFloat(i) * pitch, y: base - h, width: w, height: h)
        fill(ctx, CGPath(rect: r, transform: nil), colour.cg(0.34 + 0.6 * Double(level)))
    }
}

/// The leaning bar the menus put beside the game's local name.
func slant(_ c: CGContext, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, _ colour: RGB) {
    let lean = h * 0.6
    let p = CGMutablePath()
    p.move(to: CGPoint(x: x + lean, y: y))
    p.addLine(to: CGPoint(x: x + w + lean, y: y))
    p.addLine(to: CGPoint(x: x + w, y: y + h))
    p.addLine(to: CGPoint(x: x, y: y + h))
    p.closeSubpath()
    fill(c, p, colour.cg())
}

func stroke(_ ctx: CGContext, _ path: CGPath, _ colour: CGColor, _ width: CGFloat) {
    ctx.addPath(path)
    ctx.setStrokeColor(colour)
    ctx.setLineWidth(width)
    ctx.setLineJoin(.miter)
    ctx.strokePath()
}

// MARK: The banner

/// `safe` is Apple's art safe area for this placement, in pixels.
///
/// The App Store crops these assets per device and orientation, and the
/// first two cuts of this guessed at how much: both came back with the
/// name sliced to `ONEY / OMB`. Apple states it outright instead —
/// "Creative assets specifications" gives each placement a safe rectangle
/// and says to keep key artwork inside it, with background art free to run
/// to the edges. So the name, the board and the rhythm HUD are all laid
/// out inside `safe`; the wedges, scanlines and beat waves are the
/// auxiliary art that fills the rest and is expendable.
func hero(_ width: Int, _ height: Int, safe: CGRect) -> CGImage {
    let W = CGFloat(width), H = CGFloat(height)
    let reach = max(W, H) * 1.3
    // The comb is turning: everything that turns with it is offset.
    let turn = 12.0
    let lean: CGFloat = 0.21     // about 12 degrees, as `Font.display` leans

    /// The board's rim radius at a given scale: corner to centre, so the
    /// flat-topped hexagon is `2r` across and `√3·r` tall. Laying out on
    /// the rim rather than on the outermost beat wave is what finally made
    /// the board read as big as the name — the waves are nearly invisible,
    /// so sizing to them left the board looking shrunken and off-centre.
    func rimOf(_ u: CGFloat) -> CGFloat {
        let hubIn: CGFloat = 150 * u * CGFloat(sqrt(3.0)) / 2
        let limit: CGFloat = hubIn + 256 * u
        return limit * 2 / CGFloat(sqrt(3.0))
    }
    func wordmarkW(_ f: CGFloat) -> CGFloat {
        let big = displayFont(f)
        return max(measure("HONEY", big), measure("COMB", big)) + f * lean * 0.72
    }

    // The safe box, and the strip of it the lockup gets: the beat bar takes
    // the top of the box and the spectrum the bottom, so the name and the
    // board sit between them.
    let cx = safe.midX
    let lockTop = safe.minY + safe.height * 0.11
    let lockBottom = safe.minY + safe.height * 0.82
    let band = lockBottom - lockTop
    let cy = (lockTop + lockBottom) / 2
    let gap = safe.width * 0.045

    // The board stands as tall as the strip allows, and the name takes what
    // is left of the width — capped, because the board is the hero here.
    let rimR = band / CGFloat(sqrt(3.0))
    let u = rimR / rimOf(1)
    let wmW = min(safe.width - 2 * rimR - gap, 2 * rimR * 1.3)
    // Set the name to that width, then cap it so three lines and the chips
    // still clear the strip.
    let f = min(100 * wmW / wordmarkW(100), band / 2.5)
    let x0 = cx - (wordmarkW(f) + gap + 2 * rimR) / 2   // the name's left edge

    return canvas(width, height) { ctx in
        // Board to the right of the name, the pair centred in the safe box.
        let c = CGPoint(x: x0 + wordmarkW(f) + gap + rimR, y: cy)

        let hubR = 150 * u
        let hubIn = hubR * sqrt(3) / 2
        let depth = 64 * u
        let gap = 10 * u
        let rows = 4
        let limit = hubIn + CGFloat(rows) * depth
        let rimR = limit * 2 / sqrt(3)

        // Ground and the six wedges, turning with the comb, run past every
        // corner so the frame is filled at any aspect ratio.
        ctx.setFillColor(Hive.ground.cg())
        ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
        for w in 0..<6 {
            let start = turn + 60 * Double(w)
            let p = CGMutablePath()
            p.move(to: c)
            p.addLine(to: heading(start, reach, from: c))
            p.addLine(to: heading(start + 60, reach, from: c))
            p.closeSubpath()
            fill(ctx, p, (w % 2 == 0 ? Hive.wedgeLight : Hive.wedgeDark).cg())
        }

        // Scanlines, as on the game's own background: hairlines on the beat
        // grid, fading out towards the edges of a wide frame.
        // Pitched off the frame, not off the board: the board's scale now
        // follows the safe area, and tying the grid to it turned these into
        // noise on the wider placements.
        let step = H * 0.028
        var y = step / 2
        while y < H {
            let t = 1 - abs(y - H / 2) / (H / 2)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 0, y: y))
            p.addLine(to: CGPoint(x: W, y: y))
            stroke(ctx, p, Hive.line.cg(0.055 + 0.05 * Double(t)), max(1, H * 0.0012))
            y += step
        }

        // A warm bloom under the board, so it lifts off the brown ground
        // instead of sinking into it.
        let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                              colors: [Hive.accent.cg(0.13), Hive.accent.cg(0.05),
                                       Hive.accent.cg(0)] as CFArray,
                              locations: [0, 0.4, 1])!
        ctx.drawRadialGradient(glow, startCenter: c, startRadius: 0,
                               endCenter: c, endRadius: rimR * 1.3, options: [])

        // Beat waves leaving the rim; the nearer one just landed, so it is
        // the brighter and the thicker.
        let wave = Hive.line.mixed(Hive.accent, 0.35)
        // The outer two carry no weight in the safe area; they are there to
        // give the auxiliary art some of the game's own structure instead
        // of leaving the corners of a wide frame flat.
        for (reachR, alpha, width) in [(1.16, 0.7, 11.0), (1.44, 0.34, 7.0),
                                       (1.78, 0.15, 5.0), (2.40, 0.09, 4.0),
                                       (3.20, 0.05, 4.0)] {
            stroke(ctx, hexagon(c, rimR * CGFloat(reachR), angle: 30),
                   wave.cg(alpha), CGFloat(width) * u)
        }

        // What is lodged on each face, hub outward. Face f points
        // turn + 30 + 60f degrees off the hub.
        let chamber = Hive.ground.mixed(Hive.line, 0.55).cg(0.2)
        let H1 = Hive.honey, L = Hive.leaf, R = Hive.rose, D = Hive.dusk
        let stacks: [[RGB]] = [
            [D, H1, H1],      // up-right
            [R, R],           // right-down
            [L, D, H1, H1],   // down-right, full to the rim
            [H1],             // down-left
            [D, L, L],        // left-up
            [R, H1],          // up-left
        ]
        for (f, stack) in stacks.enumerated() {
            let angle = turn + 30 + 60 * Double(f)
            for row in 0..<rows {
                let shape = cell(c, distance: hubIn + CGFloat(row) * depth, depth: depth, gap: gap,
                                 angle: angle, corner: 6 * u)
                if row < stack.count {
                    celFill(ctx, shape.path, stack[row], from: shape.outer, to: shape.inner)
                } else {
                    fill(ctx, shape.path, chamber)
                }
            }
        }

        // A cell flying in down the lane of the face with the most room,
        // with flat speed streaks behind it rather than a blur.
        let laneAngle = turn + 30 + 60 * 3
        let flyDistance = hubIn + depth * 1.55
        for (k, alpha) in [(0.0, 0.55), (1.0, 0.3), (2.0, 0.14)] {
            let streak = cell(c, distance: flyDistance + depth * (1.08 + CGFloat(k) * 0.42),
                              depth: depth * 0.24, gap: gap, angle: laneAngle, corner: 4 * u)
            fill(ctx, streak.path, Hive.rose.cg(alpha))
        }
        let flyer = cell(c, distance: flyDistance, depth: depth, gap: gap, angle: laneAngle,
                         corner: 6 * u)
        celFill(ctx, flyer.path, Hive.rose, from: flyer.outer, to: flyer.inner)

        // The rim: fixed, flat-topped, in the brand colour.
        stroke(ctx, hexagon(c, rimR, angle: 30), Hive.accent.cg(), 14 * u)

        // The hub: dark plate, amber edge, an inlay, and a solid heart struck
        // by the beat.
        let hubPath = hexagon(c, hubR, angle: turn)
        fill(ctx, hubPath, Hive.ground.deeper(0.25).cg())
        stroke(ctx, hubPath, Hive.accent.cg(), 16 * u)
        stroke(ctx, hexagon(c, hubR * 0.62, angle: turn), Hive.line.cg(0.9), 6 * u)
        fill(ctx, hexagon(c, 44 * u, angle: turn), Hive.accent.cg())

        // A slow vignette, so the App Store's own title treatment has
        // somewhere quiet to sit whichever edge it lands on.
        let shadow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                colors: [Hive.ground.cg(0), Hive.ground.cg(0.5),
                                         Hive.ground.cg(0.82)] as CFArray,
                                locations: [0.3, 0.7, 1])!
        ctx.drawRadialGradient(shadow, startCenter: c, startRadius: 0,
                               endCenter: c, endRadius: max(W, H) * 0.68, options: [])

        // The game's own rhythm HUD, top and bottom: the beat bar it rules
        // across a run, and the spectrum the music drives along its foot.
        // They are what makes this a picture of a rhythm game rather than a
        // picture of a board.
        // Both sit inside the safe box — a crop that loses the beat is a
        // crop that loses the point — but they are drawn wider than it, so
        // what the box shows is the middle of a run rather than a tidy
        // little bar floating in the frame.
        let hudL = cx - safe.width * 1.15, hudR = cx + safe.width * 1.15
        beatBar(ctx, from: hudL, to: hudR,
                y: safe.minY + safe.height * 0.022,
                h: safe.height * 0.034, played: 0.42)
        spectrum(ctx, from: hudL, to: hudR,
                 base: safe.maxY - safe.height * 0.015,
                 unit: safe.height * 0.040)

        // The title block, set the way `MainMenuView.wordmark` sets it: two
        // words stacked tight, the second in the house colour, a leaning bar
        // and the name under them. It ends on a row of cell colours rather
        // than the tagline, so one file serves all five localizations
        // instead of five files each saying the same thing in its own
        // language. The subtitle field already carries that line anyway.
        let ink = Hive.ink
        let big = displayFont(f)
        // The whole block is centred on the frame's middle line.
        let drop = f * 0.76              // how far COMB sits under HONEY
        let toName = f * 0.46
        let toTag = f * 0.32
        let blockTop = cy - (drop + toName + toTag + f * 0.70) / 2
        let y1 = blockTop + f * 0.70     // HONEY's baseline

        // A darker pool under the type, so it holds up wherever the board's
        // wedges fall behind it.
        let pool = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                              colors: [Hive.ground.cg(0.62), Hive.ground.cg(0.3),
                                       Hive.ground.cg(0)] as CFArray,
                              locations: [0, 0.5, 1])!
        ctx.drawRadialGradient(pool, startCenter: CGPoint(x: x0 + f * 1.1, y: cy),
                               startRadius: f * 0.4,
                               endCenter: CGPoint(x: x0 + f * 1.1, y: cy),
                               endRadius: f * 4.6, options: [])

        text(ctx, "HONEY", big, ink, x: x0, baseline: y1, italic: lean)
        text(ctx, "COMB", big, Hive.accent, x: x0, baseline: y1 + drop, italic: lean)

        let name = labelFont(f * 0.185, .black)
        let barH = f * 0.055
        slant(ctx, x: x0 + f * 0.02, y: y1 + drop + toName - barH * 1.9, w: f * 0.21, h: barH,
              Hive.accent)
        text(ctx, "BEAT", name, ink, x: x0 + f * 0.34, baseline: y1 + drop + toName,
             tracking: f * 0.055)

        // The four cell colours, as chips on the comb's own angle.
        let chipR = f * 0.125
        let chipY = y1 + drop + toName + toTag + chipR * 0.25
        for (k, colour) in [Hive.honey, Hive.leaf, Hive.rose, Hive.dusk].enumerated() {
            let centre = CGPoint(x: x0 + f * 0.02 + chipR + CGFloat(k) * chipR * 2.45, y: chipY)
            fill(ctx, hexagon(centre, chipR, angle: turn), colour.cg())
        }
    }
}

// MARK: Main

let args = CommandLine.arguments
guard args.count >= 2 else {
    FileHandle.standardError.write("usage: swift tools/hero.swift <output-folder>\n".data(using: .utf8)!)
    exit(2)
}
let out = URL(fileURLWithPath: args[1], isDirectory: true)
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

// The two slots App Store Connect offers take different shapes, and it
// crops each one again for the placement it is showing, so they are drawn
// separately rather than one being a crop of the other.
//
// Sizes and safe areas are Apple's, from "Creative assets specifications":
//
//   Product page header   21:9   3840 x 1646   safe 1646 x 661  at (1097, 493)
//   Search results         3:2   3840 x 2560   safe 2168 x 1030 at (836, 765)
//   Universal asset       16:9   5244 x 2950   safe 1402 x 962  at (1921, 660)
//
// The universal asset would serve both slots from one file, but its safe
// area is only 27% of its width — a quarter of the canvas to hold the name
// and the board. The two dedicated sizes keep 43% and 56%, and each is
// already the shape of the placement it goes in, so they are worth the
// second file.
//
// Both carry the wordmark: a card that only shows the board reads as an
// enlarged icon.
let sizes: [(String, Int, Int, CGRect)] = [
    ("title", 3840, 1646, CGRect(x: 1097, y: 493, width: 1646, height: 661)),
    ("search", 3840, 2560, CGRect(x: 836, y: 765, width: 2168, height: 1030)),
]
for (name, w, h, safe) in sizes {
    let url = out.appendingPathComponent("\(name)-\(w)x\(h).png")
    write(hero(w, h, safe: safe), to: url)
    print("wrote \(url.path)")
}
