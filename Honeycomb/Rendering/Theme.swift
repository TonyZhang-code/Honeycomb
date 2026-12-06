import SwiftUI

/// A colour as three numbers, so the theme can derive lighter and deeper
/// shades from one base instead of listing every shade by hand.
public struct RGB: Equatable, Sendable {
    public var r: Double
    public var g: Double
    public var b: Double

    public init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r; self.g = g; self.b = b
    }

    /// `RGB(hex: 0xFF2E63)`.
    public init(hex: UInt32) {
        self.init(Double((hex >> 16) & 0xFF) / 255,
                  Double((hex >> 8) & 0xFF) / 255,
                  Double(hex & 0xFF) / 255)
    }

    public var color: Color { Color(red: r, green: g, blue: b) }

    public func opacity(_ alpha: Double) -> Color { color.opacity(alpha) }

    /// Moves `amount` of the way to `other`.
    public func mixed(with other: RGB, _ amount: Double) -> RGB {
        let t = min(1, max(0, amount))
        return RGB(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
    }

    public func lighter(_ amount: Double) -> RGB { mixed(with: RGB(1, 1, 1), amount) }
    public func deeper(_ amount: Double) -> RGB { mixed(with: RGB(0, 0, 0), amount) }

    public static let white = RGB(1, 1, 1)
    public static let black = RGB(0, 0, 0)

    /// WCAG relative luminance, 0 (black) to 1 (white).
    public var luminance: Double {
        func linear(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
}

/// Everything needed to paint one cell colour.
///
/// Cells are flat, cel-shaded blocks: a lit band along the outer edge, the
/// body, and a shaded band along the inner edge, with hard steps between
/// them rather than a soft gradient. That is how a block reads as a solid
/// object at a glance, which is what a puzzle piece needs to do.
public struct CellLook: Equatable, Sendable {
    public let base: RGB
    /// Lighter than the base, for text and highlights in this colour.
    public let highlight: RGB
    /// The three hard bands, outer edge to inner edge.
    public let body: Gradient

    public init(base: RGB) {
        self.base = base
        self.highlight = base.lighter(0.3)
        let lit = base.lighter(0.42).color
        let shade = base.deeper(0.28).color
        self.body = Gradient(stops: [
            .init(color: lit, location: 0),
            .init(color: lit, location: 0.2),
            .init(color: base.color, location: 0.2),
            .init(color: base.color, location: 0.8),
            .init(color: shade, location: 0.8),
            .init(color: shade, location: 1),
        ])
    }
}

/// Every colour the game draws, in one place. Add a theme to `Theme.all` and
/// point a level's `themeName` at it to re-skin without touching the rules.
///
/// The look is flat and committed: one ground colour, one brand colour, one
/// ink, and the cells. No glow, no gradients on the chrome. Every stage gets
/// its own skin the way a rhythm game gives each song its own stage.
public struct Theme: Sendable, Equatable {
    public var name: String

    /// The flat field everything sits on.
    public var ground: RGB
    /// The two shades of the six wedges that radiate from the comb.
    public var wedgeLight: RGB
    public var wedgeDark: RGB
    /// The brand colour: rim, hub, primary buttons, the score's kick.
    public var accent: RGB
    /// Text and bright structure.
    public var ink: RGB
    /// Secondary text and quiet labels.
    public var muted: RGB
    /// Empty chambers, rules, inactive structure.
    public var line: RGB
    /// Warns of a nearly full comb.
    public var danger: RGB

    /// Cell base colours. Besides their hues they are spaced in lightness,
    /// gold lightest and blue deepest, so neighbours stay apart for players
    /// who see hue poorly.
    public var cells: [CellColor: RGB]

    public func look(for cell: CellColor) -> CellLook {
        CellLook(base: cells[cell] ?? RGB(0.5, 0.5, 0.5))
    }

    public func color(for cell: CellColor) -> Color {
        (cells[cell] ?? RGB(0.5, 0.5, 0.5)).color
    }

    public var background: Color { ground.color }
    public var primaryText: Color { ink.color }
    public var secondaryText: Color { muted.color }
    /// The panel colour for cards that sit on the ground.
    public var panel: RGB { ground.lighter(0.06) }

    // MARK: Built-in themes

    private static let cellColours: [CellColor: RGB] = [
        .honey: RGB(hex: 0xFFC52E),   // amber, the lightest
        .leaf:  RGB(hex: 0x1ED6A6),   // mint
        .rose:  RGB(hex: 0xFF4F64),   // coral
        .dusk:  RGB(hex: 0x3D6CFF),   // cobalt, the deepest
    ]

    /// Amber on warm black: the house colours, the menus, endless mode and
    /// the first stage.
    public static let hive = Theme(
        name: "hive",
        ground: RGB(hex: 0x15120E),
        wedgeLight: RGB(hex: 0x221D16),
        wedgeDark: RGB(hex: 0x1A1611),
        accent: RGB(hex: 0xFFAE00),
        ink: RGB(hex: 0xF4ECDD),
        muted: RGB(hex: 0x968D7E),
        line: RGB(hex: 0x5A5142),
        danger: RGB(hex: 0xFF3B2F),
        cells: cellColours
    )

    /// Acid lime on deep forest green: the second stage, the first with a
    /// third colour.
    public static let meadow = Theme(
        name: "meadow",
        ground: RGB(hex: 0x0B1A0F),
        wedgeLight: RGB(hex: 0x16301B),
        wedgeDark: RGB(hex: 0x102416),
        accent: RGB(hex: 0xC6F432),
        ink: RGB(hex: 0xEEF6E4),
        muted: RGB(hex: 0x8FA88A),
        line: RGB(hex: 0x3F5A3E),
        danger: RGB(hex: 0xFF5A3C),
        cells: cellColours
    )

    /// Hot pink on plum: the third stage, the one to outlast.
    public static let bloom = Theme(
        name: "bloom",
        ground: RGB(hex: 0x1D0A1B),
        wedgeLight: RGB(hex: 0x36122F),
        wedgeDark: RGB(hex: 0x290E25),
        accent: RGB(hex: 0xFF4FC4),
        ink: RGB(hex: 0xFBEAF4),
        muted: RGB(hex: 0xAB8AA2),
        line: RGB(hex: 0x6A3C62),
        danger: RGB(hex: 0xFFD23A),
        cells: cellColours
    )

    /// Electric violet on indigo: the fourth stage, where every shape is in
    /// play.
    public static let violet = Theme(
        name: "violet",
        ground: RGB(hex: 0x130C33),
        wedgeLight: RGB(hex: 0x251A5C),
        wedgeDark: RGB(hex: 0x1C1448),
        accent: RGB(hex: 0xB48BFF),
        ink: RGB(hex: 0xEFEBFC),
        muted: RGB(hex: 0x9089B8),
        line: RGB(hex: 0x4E4486),
        danger: RGB(hex: 0xFF4F64),
        cells: cellColours
    )

    /// Vermilion on scorched red-brown: the fifth stage, against the clock.
    public static let ember = Theme(
        name: "ember",
        ground: RGB(hex: 0x1A0B08),
        wedgeLight: RGB(hex: 0x331510),
        wedgeDark: RGB(hex: 0x26100B),
        accent: RGB(hex: 0xFF5A2B),
        ink: RGB(hex: 0xF7E9DE),
        muted: RGB(hex: 0xA38A7E),
        line: RGB(hex: 0x643B2F),
        danger: RGB(hex: 0xFFD23A),
        cells: cellColours
    )

    /// Ice blue on midnight navy: the last stage, the night shift.
    public static let night = Theme(
        name: "night",
        ground: RGB(hex: 0x081028),
        wedgeLight: RGB(hex: 0x13214A),
        wedgeDark: RGB(hex: 0x0D1838),
        accent: RGB(hex: 0x8FD0FF),
        ink: RGB(hex: 0xEEF4FC),
        muted: RGB(hex: 0x7F90B4),
        line: RGB(hex: 0x34466E),
        danger: RGB(hex: 0xFF4F64),
        cells: cellColours
    )

    /// In campaign order: one skin per stage, each a different part of the
    /// colour wheel from the stage before it.
    public static let all: [Theme] = [.hive, .meadow, .bloom, .violet, .ember, .night]

    public static func named(_ name: String) -> Theme {
        switch name {
        case "comb", "neon":       return .hive    // names used by earlier looks
        case "dusk", "midnight":   return .night
        default:                   return all.first { $0.name == name } ?? .hive
        }
    }
}
