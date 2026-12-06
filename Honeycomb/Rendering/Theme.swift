import SwiftUI

/// Every colour the game draws, in one place. Add a theme to `Theme.all` and
/// point a level's `themeName` at it to re-skin without touching the rules.
public struct Theme: Sendable, Equatable {
    public var name: String

    public var background: Color
    /// The waxy frame the cells stack inside.
    public var rim: Color
    /// The hub at the centre of the comb.
    public var hub: Color
    /// A slightly lighter inlay on the hub, for depth.
    public var hubInlay: Color
    public var primaryText: Color
    public var secondaryText: Color

    /// Cell fills, keyed by identity.
    public var cellColors: [CellColor: Color]
    /// Muted variants, used on menus and while the board is idle.
    public var cellMuted: [CellColor: Color]

    public func color(for cell: CellColor) -> Color {
        cellColors[cell] ?? .gray
    }

    public func muted(for cell: CellColor) -> Color {
        cellMuted[cell] ?? color(for: cell).opacity(0.4)
    }

    // MARK: Built-in themes

    /// Warm paper and wax: the default look.
    public static let comb = Theme(
        name: "comb",
        background:    Color(red: 0.984, green: 0.969, blue: 0.937),
        rim:           Color(red: 0.890, green: 0.851, blue: 0.776),
        hub:           Color(red: 0.227, green: 0.196, blue: 0.157),
        hubInlay:      Color(red: 0.302, green: 0.263, blue: 0.212),
        primaryText:   Color(red: 0.227, green: 0.196, blue: 0.157),
        secondaryText: Color(red: 0.510, green: 0.467, blue: 0.408),
        cellColors: [
            .honey: Color(red: 0.949, green: 0.663, blue: 0.231),
            .rose:  Color(red: 0.839, green: 0.200, blue: 0.424),
            .dusk:  Color(red: 0.486, green: 0.361, blue: 1.000),
            .leaf:  Color(red: 0.122, green: 0.616, blue: 0.420),
        ],
        cellMuted: [
            .honey: Color(red: 0.933, green: 0.855, blue: 0.722),
            .rose:  Color(red: 0.918, green: 0.773, blue: 0.820),
            .dusk:  Color(red: 0.820, green: 0.788, blue: 0.945),
            .leaf:  Color(red: 0.741, green: 0.859, blue: 0.800),
        ]
    )

    /// The same comb after dark.
    public static let dusk = Theme(
        name: "dusk",
        background:    Color(red: 0.086, green: 0.071, blue: 0.055),
        rim:           Color(red: 0.192, green: 0.165, blue: 0.129),
        hub:           Color(red: 0.133, green: 0.114, blue: 0.090),
        hubInlay:      Color(red: 0.208, green: 0.180, blue: 0.141),
        primaryText:   Color(red: 0.961, green: 0.941, blue: 0.902),
        secondaryText: Color(red: 0.639, green: 0.600, blue: 0.541),
        cellColors: [
            .honey: Color(red: 1.000, green: 0.745, blue: 0.294),
            .rose:  Color(red: 0.937, green: 0.333, blue: 0.549),
            .dusk:  Color(red: 0.600, green: 0.502, blue: 1.000),
            .leaf:  Color(red: 0.235, green: 0.761, blue: 0.541),
        ],
        cellMuted: [
            .honey: Color(red: 0.400, green: 0.318, blue: 0.157),
            .rose:  Color(red: 0.384, green: 0.176, blue: 0.251),
            .dusk:  Color(red: 0.263, green: 0.231, blue: 0.424),
            .leaf:  Color(red: 0.137, green: 0.325, blue: 0.247),
        ]
    )

    public static let all: [Theme] = [.comb, .dusk]

    public static func named(_ name: String) -> Theme {
        all.first { $0.name == name } ?? .comb
    }

    /// The colour scheme a theme reads best in.
    public var preferredColorScheme: ColorScheme {
        self == .dusk ? .dark : .light
    }
}
