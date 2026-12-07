// Draws the app icon in code, the way the music is synthesized in code:
// change a number here and re-run instead of opening a design file.
//
//   swift tools/icon.swift <output-folder> [concept]
//
// Concepts: hub (the shipped icon), mark, glass. Each writes
// `<concept>.png`, `<concept>-dark.png` and `<concept>-tinted.png` at
// 1024×1024, plus `sheet.png` comparing every concept at home-screen sizes.
//
// The hub concept is the game frozen on a beat: the comb mid-turn over its
// six wedges, cel-shaded cells stacked on its faces, one cell flying in and a
// beat wave leaving the rim. It uses the same shapes and the same palette as
// `CombRenderer` and `Theme.hive`, so the icon is a frame of the game rather
// than a picture of it.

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
    var grey: RGB {
        let l = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return RGB(r: l, g: l, b: l)
    }
}

/// `Theme.hive`, with the cell colours.
enum Hive {
    static let ground = RGB(0x15120E)
    static let wedgeLight = RGB(0x221D16)
    static let wedgeDark = RGB(0x1A1611)
    static let accent = RGB(0xFFAE00)
    static let ink = RGB(0xF4ECDD)
    static let line = RGB(0x5A5142)
    static let honey = RGB(0xFFC52E)
    static let leaf = RGB(0x1ED6A6)
    static let rose = RGB(0xFF4F64)
    static let dusk = RGB(0x3D6CFF)
}

/// How a variant recolours the drawing: the light icon, the dark one iOS
/// shows in dark mode, and the greyscale one it tints.
enum Appearance { case light, dark, tinted }

// MARK: Canvas

let S: CGFloat = 1024

func canvas(_ size: Int = 1024, _ draw: (CGContext) -> Void) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // y grows downward, like SwiftUI, so the geometry below reads the same
    // as CombGeometry.
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: CGFloat(size) / S, y: -CGFloat(size) / S)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    draw(ctx)
    return ctx.makeImage()!
}

func write(_ image: CGImage, opaque: Bool = true, to url: URL) {
    var output = image
    if opaque {
        // The App Store rejects an icon with an alpha channel.
        let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        output = ctx.makeImage()!
    }
    let rep = NSBitmapImageRep(cgImage: output)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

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

/// One comb cell, ported from `CombGeometry.cellPath`: a trapezoid whose
/// outer edge is longer than its inner one, with the gap taken off every edge.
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

/// Fills `path` with three hard bands, lit outer edge to shaded inner edge:
/// the cel shading from `CellLook`.
func celFill(_ ctx: CGContext, _ path: CGPath, _ base: RGB, from a: CGPoint, to b: CGPoint,
             lit: Double = 0.42, shade: Double = 0.28, bands: (CGFloat, CGFloat) = (0.2, 0.8)) {
    let l = base.lighter(lit), s = base.deeper(shade)
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                              colors: [l.cg(), l.cg(), base.cg(), base.cg(), s.cg(), s.cg()] as CFArray,
                              locations: [0, bands.0, bands.0, bands.1, bands.1, 1])!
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

// MARK: Concept: hub

/// The comb mid-turn, on the beat.
func hub(_ look: Appearance) -> CGImage {
    func tone(_ c: RGB) -> RGB { look == .tinted ? c.grey : c }

    let ground: RGB = look == .light ? Hive.ground : RGB(0x000000)
    let wedgeLight: RGB = look == .light ? RGB(0x2E2619) : RGB(0x1C1812)
    let wedgeDark: RGB = look == .light ? RGB(0x1A1611) : RGB(0x0A0907)
    let accent = tone(Hive.accent)

    return canvas { ctx in
        let c = CGPoint(x: S / 2, y: S / 2)
        // The comb is turning: everything that turns with it is offset.
        let turn = 12.0

        // Logical units at icon scale. Fewer, deeper rows than the game so a
        // cell still reads at 60 points.
        let hubR: CGFloat = 150
        let hubIn = hubR * sqrt(3) / 2
        let depth: CGFloat = 64
        let gap: CGFloat = 10
        let rows = 4
        let limit = hubIn + CGFloat(rows) * depth
        let rimR = limit * 2 / sqrt(3)

        // Ground and the six wedges, turning with the comb.
        ctx.setFillColor(tone(ground).cg())
        ctx.fill(CGRect(x: 0, y: 0, width: S, height: S))
        for w in 0..<6 {
            let start = turn + 60 * Double(w)
            let p = CGMutablePath()
            p.move(to: c)
            p.addLine(to: heading(start, 2000, from: c))
            p.addLine(to: heading(start + 60, 2000, from: c))
            p.closeSubpath()
            fill(ctx, p, tone(w % 2 == 0 ? wedgeLight : wedgeDark).cg())
        }

        // Beat waves leaving the rim; the nearer one is the beat that just
        // landed, so it is the brighter and thicker.
        let waveColour = tone(Hive.line.mixed(Hive.accent, 0.35))
        stroke(ctx, hexagon(c, rimR * 1.16, angle: 30), waveColour.cg(0.7), 11)

        // Empty chambers.
        let chamber = tone(ground.mixed(Hive.line, 0.55)).cg(look == .light ? 0.2 : 0.16)

        // What is lodged on each face, hub outward. Face f points
        // turn + 30 + 60f degrees off the hub.
        let H = Hive.honey, L = Hive.leaf, R = Hive.rose, D = Hive.dusk
        let stacks: [[RGB]] = [
            [D, H, H],       // up-right
            [R, R],          // right-down
            [L, D, H, H],    // down-right, full to the rim
            [H],             // down-left
            [D, L, L],       // left-up
            [R, H],          // up-left
        ]
        for (f, stack) in stacks.enumerated() {
            let angle = turn + 30 + 60 * Double(f)
            for row in 0..<rows {
                let shape = cell(c, distance: hubIn + CGFloat(row) * depth, depth: depth, gap: gap,
                                 angle: angle, corner: 6)
                if row < stack.count {
                    celFill(ctx, shape.path, tone(stack[row]), from: shape.outer, to: shape.inner)
                } else {
                    fill(ctx, shape.path, chamber)
                }
            }
        }

        // A cell flying in down the lane of the face that has the most
        // room, with flat speed streaks behind it rather than a blur.
        let laneAngle = turn + 30 + 60 * 3
        let flyDistance = hubIn + depth * 1.55
        for (k, alpha) in [(0.0, 0.55), (1.0, 0.3), (2.0, 0.14)] {
            let streak = cell(c, distance: flyDistance + depth * (1.08 + CGFloat(k) * 0.42),
                              depth: depth * 0.24, gap: gap, angle: laneAngle, corner: 4)
            fill(ctx, streak.path, tone(Hive.rose).cg(alpha))
        }
        let flyer = cell(c, distance: flyDistance, depth: depth, gap: gap, angle: laneAngle, corner: 6)
        celFill(ctx, flyer.path, tone(Hive.rose), from: flyer.outer, to: flyer.inner)

        // The rim: fixed, flat-topped, in the brand colour.
        stroke(ctx, hexagon(c, rimR, angle: 30), accent.cg(), 14)

        // The hub: dark plate, amber edge, an inlay, and a solid heart struck
        // by the beat.
        let hubPath = hexagon(c, hubR, angle: turn)
        fill(ctx, hubPath, tone(ground.deeper(0.25)).cg())
        stroke(ctx, hubPath, accent.cg(), 16)
        stroke(ctx, hexagon(c, hubR * 0.62, angle: turn), tone(Hive.line).cg(0.9), 6)
        fill(ctx, hexagon(c, 44, angle: turn), accent.cg())
    }
}

// MARK: Concept: mark

/// The house mark from the menus, drawn big as three keycaps over a hard
/// shadow: the arcade side of the interface kit rather than the board.
func mark(_ look: Appearance) -> CGImage {
    func tone(_ c: RGB) -> RGB { look == .tinted ? c.grey : c }
    let field: RGB = look == .light ? Hive.accent : RGB(0x000000)
    return canvas { ctx in
        ctx.setFillColor(tone(field).cg())
        ctx.fill(CGRect(x: 0, y: 0, width: S, height: S))

        // A few hard diagonal stripes, leaning like the slanted plates.
        for k in 0..<4 {
            let x = CGFloat(k) * 110 - 120
            let p = CGMutablePath()
            p.addLines(between: [CGPoint(x: x + 260, y: 0), CGPoint(x: x + 300, y: 0),
                                 CGPoint(x: x - 200, y: S), CGPoint(x: x - 240, y: S)])
            p.closeSubpath()
            fill(ctx, p, (look == .light ? RGB(0xFFC94D) : RGB(0x1A1611)).cg(0.7))
        }

        let r: CGFloat = 230
        let c = CGPoint(x: S / 2 - 12, y: S / 2 - 6)
        let dx = r * sqrt(3) / 2
        let cells: [(CGPoint, RGB)] = [
            (CGPoint(x: c.x, y: c.y - r * 0.75), look == .light ? Hive.ground : Hive.accent),
            (CGPoint(x: c.x - dx, y: c.y + r * 0.75), Hive.ink),
            (CGPoint(x: c.x + dx, y: c.y + r * 0.75), Hive.rose),
        ]
        let drop = CGSize(width: 22, height: 34)
        let shadow = look == .light ? RGB(0x7A4A00) : RGB(0x000000).lighter(0.12)
        for (p, _) in cells {
            fill(ctx, hexagon(CGPoint(x: p.x + drop.width, y: p.y + drop.height), r * 0.9, angle: 0),
                 tone(shadow).cg())
        }
        for (p, colour) in cells {
            let shape = hexagon(p, r * 0.9, angle: 0)
            celFill(ctx, shape, tone(colour), from: CGPoint(x: p.x, y: p.y - r * 0.9),
                    to: CGPoint(x: p.x, y: p.y + r * 0.9), lit: 0.3, shade: 0.3, bands: (0.16, 0.84))
        }
    }
}

// MARK: Concept: glass

/// The liquid-glass take, for comparison: a frosted hub over blurred cells.
func glass(_ look: Appearance) -> CGImage {
    func tone(_ c: RGB) -> RGB { look == .tinted ? c.grey : c }
    // Blurred colour behind the glass.
    let back = canvas { ctx in
        ctx.setFillColor(tone(look == .light ? RGB(0x1F1A14) : RGB(0x050403)).cg())
        ctx.fill(CGRect(x: 0, y: 0, width: S, height: S))
        let c = CGPoint(x: S / 2, y: S / 2)
        let colours = [Hive.honey, Hive.rose, Hive.dusk, Hive.leaf, Hive.honey, Hive.rose]
        for (k, colour) in colours.enumerated() {
            let shape = cell(c, distance: 200, depth: 150, gap: 20, angle: 12 + 30 + 60 * Double(k), corner: 30)
            fill(ctx, shape.path, tone(colour).cg())
        }
    }
    // Blur by shrinking and stretching back: soft enough behind glass, and
    // it needs no GPU.
    let blurred = boxBlur(back, size: 256, radius: 14, passes: 3)

    return canvas { ctx in
        ctx.saveGState()
        ctx.translateBy(x: 0, y: S)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(blurred, in: CGRect(x: 0, y: 0, width: S, height: S))
        ctx.restoreGState()

        let c = CGPoint(x: S / 2, y: S / 2)
        let pane = hexagon(c, 330, angle: 12)
        // Frosted body: a soft vertical sheen.
        ctx.saveGState()
        ctx.addPath(pane)
        ctx.clip()
        let sheen = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                               colors: [RGB(0xFFFFFF).cg(0.34), RGB(0xFFFFFF).cg(0.10),
                                        RGB(0xFFFFFF).cg(0.18)] as CFArray,
                               locations: [0, 0.55, 1])!
        ctx.drawLinearGradient(sheen, start: CGPoint(x: c.x - 200, y: c.y - 330),
                               end: CGPoint(x: c.x + 200, y: c.y + 330), options: [])
        ctx.restoreGState()
        // Specular edge, brighter at the top left.
        stroke(ctx, pane, RGB(0xFFFFFF).cg(0.55), 6)
        stroke(ctx, hexagon(c, 318, angle: 12), RGB(0xFFFFFF).cg(0.12), 10)
        // The heart, solid.
        fill(ctx, hexagon(c, 92, angle: 12), tone(Hive.accent).cg())
        stroke(ctx, hexagon(c, 160, angle: 12), RGB(0xFFFFFF).cg(0.35), 5)
    }
}

/// A Gaussian-ish blur from three box passes over a small copy, in plain
/// Swift so it needs no GPU.
func boxBlur(_ image: CGImage, size n: Int, radius: Int, passes: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
    let data = ctx.data!.bindMemory(to: UInt8.self, capacity: n * n * 4)
    var a = [Double](repeating: 0, count: n * n * 4)
    for i in 0..<(n * n * 4) { a[i] = Double(data[i]) }
    var b = a
    func pass(horizontal: Bool) {
        for line in 0..<n {
            for ch in 0..<4 {
                var sum = 0.0
                func at(_ k: Int) -> Int {
                    let c = min(n - 1, max(0, k))
                    return (horizontal ? line * n + c : c * n + line) * 4 + ch
                }
                for k in -radius...radius { sum += a[at(k)] }
                for k in 0..<n {
                    b[at(k)] = sum / Double(2 * radius + 1)
                    sum += a[at(k + radius + 1)] - a[at(k - radius)]
                }
            }
        }
        swap(&a, &b)
    }
    for _ in 0..<passes { pass(horizontal: true); pass(horizontal: false) }
    for i in 0..<(n * n * 4) { data[i] = UInt8(max(0, min(255, a[i].rounded()))) }
    return ctx.makeImage()!
}

// MARK: Comparison sheet

/// The squircle iOS cuts the icon to, close enough to judge by.
func squircle(_ rect: CGRect) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: rect.width * 0.2237, cornerHeight: rect.width * 0.2237,
           transform: nil)
}

func sheet(_ icons: [(String, CGImage, CGImage)]) -> CGImage {
    let columns = icons.count
    let w = 1400, h = 900
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    // A wallpaper-ish background: the top half light, the bottom half dark.
    ctx.setFillColor(RGB(0x7A8BA6).cg())
    ctx.fill(CGRect(x: 0, y: h / 2, width: w, height: h / 2))
    ctx.setFillColor(RGB(0x101114).cg())
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h / 2))
    let slot = CGFloat(w) / CGFloat(columns)
    for (i, (_, light, dark)) in icons.enumerated() {
        let x0 = slot * CGFloat(i)
        for (image, top) in [(light, true), (dark, false)] {
            let yBase: CGFloat = top ? CGFloat(h) / 2 : 0
            for (size, dx, dy) in [(CGFloat(240), CGFloat(40), CGFloat(130)),
                                   (CGFloat(120), CGFloat(300), CGFloat(250)),
                                   (CGFloat(60), CGFloat(300), CGFloat(160))] {
                let rect = CGRect(x: x0 + dx * slot / 466, y: yBase + dy - 60, width: size, height: size)
                ctx.saveGState()
                ctx.addPath(squircle(rect))
                ctx.clip()
                ctx.draw(image, in: rect)
                ctx.restoreGState()
            }
        }
    }
    return ctx.makeImage()!
}

// MARK: Main

let args = CommandLine.arguments
guard args.count >= 2 else {
    print("usage: swift tools/icon.swift <output-folder> [hub|mark|glass]")
    exit(1)
}
let out = URL(fileURLWithPath: args[1], isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let concepts: [(String, (Appearance) -> CGImage)] = [("hub", hub), ("mark", mark), ("glass", glass)]
let chosen = args.count >= 3 ? concepts.filter { $0.0 == args[2] } : concepts
var rendered: [(String, CGImage, CGImage)] = []
for (name, draw) in chosen {
    let light = draw(.light), dark = draw(.dark), tinted = draw(.tinted)
    write(light, to: out.appendingPathComponent("\(name).png"))
    write(dark, to: out.appendingPathComponent("\(name)-dark.png"))
    write(tinted, to: out.appendingPathComponent("\(name)-tinted.png"))
    rendered.append((name, light, dark))
    print("wrote \(name)")
}
if rendered.count > 1 {
    write(sheet(rendered), to: out.appendingPathComponent("sheet.png"))
    print("wrote sheet")
}
