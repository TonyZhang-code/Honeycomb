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

func stroke(_ ctx: CGContext, _ path: CGPath, _ colour: CGColor, _ width: CGFloat) {
    ctx.addPath(path)
    ctx.setStrokeColor(colour)
    ctx.setLineWidth(width)
    ctx.setLineJoin(.miter)
    ctx.strokePath()
}

// MARK: The banner

func hero(_ width: Int, _ height: Int) -> CGImage {
    let W = CGFloat(width), H = CGFloat(height)
    // Everything is sized off the shorter side, so the board keeps its
    // proportions and its margin whichever shape is asked for.
    let u = min(W, H) / 1024 * 0.78
    let reach = max(W, H) * 1.3

    return canvas(width, height) { ctx in
        let c = CGPoint(x: W / 2, y: H / 2)
        // The comb is turning: everything that turns with it is offset.
        let turn = 12.0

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
        let step = 46 * u
        var y = step / 2
        while y < H {
            let t = 1 - abs(y - H / 2) / (H / 2)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 0, y: y))
            p.addLine(to: CGPoint(x: W, y: y))
            stroke(ctx, p, Hive.line.cg(0.055 + 0.05 * Double(t)), 2 * u)
            y += step
        }

        // Beat waves leaving the rim; the nearer one just landed, so it is
        // the brighter and the thicker.
        let wave = Hive.line.mixed(Hive.accent, 0.35)
        stroke(ctx, hexagon(c, rimR * 1.16, angle: 30), wave.cg(0.7), 11 * u)
        stroke(ctx, hexagon(c, rimR * 1.44, angle: 30), wave.cg(0.34), 7 * u)
        stroke(ctx, hexagon(c, rimR * 1.78, angle: 30), wave.cg(0.15), 5 * u)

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
                                colors: [Hive.ground.cg(0), Hive.ground.cg(0.55)] as CFArray,
                                locations: [0.55, 1])!
        ctx.drawRadialGradient(shadow, startCenter: c, startRadius: 0,
                               endCenter: c, endRadius: max(W, H) * 0.62, options: [])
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

for (w, h) in [(5244, 2950), (3840, 1646)] {
    let url = out.appendingPathComponent("hero-\(w)x\(h).png")
    write(hero(w, h), to: url)
    print("wrote \(url.path)")
}
