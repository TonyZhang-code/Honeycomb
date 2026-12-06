import SwiftUI

/// Every colour the game draws, in one place. Add a case to `Theme.named(_:)`
/// and reference it from a level's `themeName` to re-skin the game.
public struct Theme: Sendable, Equatable {
    public var name: String

    public var background: Color
    public var boardOutline: Color
    public var hexFill: Color
    public var scoreText: Color
    public var hintText: Color

    /// Block fills, keyed by logical colour.
    public var blockColors: [BlockColor: Color]
    /// Desaturated variants used on menus and the start screen.
    public var blockTints: [BlockColor: Color]

    public func color(for blockColor: BlockColor) -> Color {
        blockColors[blockColor] ?? .gray
    }

    public func tint(for blockColor: BlockColor) -> Color {
        blockTints[blockColor] ?? color(for: blockColor).opacity(0.45)
    }

    // MARK: Built-in themes

    /// The palette the original web game uses.
    public static let classic = Theme(
        name: "classic",
        background: Color(red: 0.925, green: 0.941, blue: 0.945),
        boardOutline: Color(red: 0.741, green: 0.765, blue: 0.780),
        hexFill: Color(red: 0.173, green: 0.243, blue: 0.314),
        scoreText: Color(red: 0.173, green: 0.243, blue: 0.314),
        hintText: Color(red: 0.173, green: 0.243, blue: 0.314),
        blockColors: [
            .crimson: Color(red: 0.906, green: 0.298, blue: 0.235),
            .amber:   Color(red: 0.945, green: 0.769, blue: 0.059),
            .azure:   Color(red: 0.204, green: 0.596, blue: 0.859),
            .jade:    Color(red: 0.180, green: 0.800, blue: 0.443),
        ],
        blockTints: [
            .crimson: Color(red: 0.945, green: 0.639, blue: 0.608),
            .amber:   Color(red: 0.965, green: 0.875, blue: 0.522),
            .azure:   Color(red: 0.592, green: 0.788, blue: 0.922),
            .jade:    Color(red: 0.588, green: 0.890, blue: 0.718),
        ]
    )

    /// A dark honeycomb-flavoured alternative.
    public static let midnight = Theme(
        name: "midnight",
        background: Color(red: 0.067, green: 0.078, blue: 0.106),
        boardOutline: Color(red: 0.235, green: 0.255, blue: 0.314),
        hexFill: Color(red: 0.133, green: 0.149, blue: 0.196),
        scoreText: Color(red: 0.937, green: 0.945, blue: 0.961),
        hintText: Color(red: 0.631, green: 0.655, blue: 0.710),
        blockColors: [
            .crimson: Color(red: 0.976, green: 0.361, blue: 0.396),
            .amber:   Color(red: 1.000, green: 0.792, blue: 0.231),
            .azure:   Color(red: 0.333, green: 0.698, blue: 0.976),
            .jade:    Color(red: 0.263, green: 0.859, blue: 0.561),
        ],
        blockTints: [
            .crimson: Color(red: 0.549, green: 0.247, blue: 0.282),
            .amber:   Color(red: 0.549, green: 0.451, blue: 0.180),
            .azure:   Color(red: 0.208, green: 0.392, blue: 0.549),
            .jade:    Color(red: 0.173, green: 0.482, blue: 0.345),
        ]
    )

    public static let all: [Theme] = [.classic, .midnight]

    public static func named(_ name: String) -> Theme {
        all.first { $0.name == name } ?? .classic
    }
}
