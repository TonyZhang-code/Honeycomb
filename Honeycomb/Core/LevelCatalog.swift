import Foundation

/// The playable levels.
///
/// A `Levels.json` in the bundle wins if there is one, so the ladder can be
/// retuned without recompiling. Otherwise the built-in list below is used.
public struct LevelCatalog {

    // Computed rather than stored, so the names follow a change of language.
    public static var endless: LevelDefinition { LevelDefinition(
        id: "endless",
        name: L10n.string("level.endless.name"),
        objective: .endless
    ) }

    public static var builtIn: [LevelDefinition] { [
        LevelDefinition(
            id: "L01",
            name: L10n.string("level.01.name"),
            objective: .reachScore(400),
            palette: [.honey, .leaf],
            allowedShapes: [.drift, .pair],
            speedScale: 0.7,
            creationScale: 0.8,
            rampSeconds: 420,
            themeName: "hive"
        ),
        LevelDefinition(
            id: "L02",
            name: L10n.string("level.02.name"),
            objective: .clearCells(45),
            palette: [.honey, .leaf, .dusk],
            allowedShapes: [.drift, .pair, .pulse],
            speedScale: 0.8,
            creationScale: 0.9,
            rampSeconds: 380,
            themeName: "meadow"
        ),
        LevelDefinition(
            id: "L03",
            name: L10n.string("level.03.name"),
            objective: .survive(seconds: 90),
            palette: [.honey, .leaf, .dusk],
            allowedShapes: [.drift, .pair, .fan, .cascade],
            speedScale: 0.9,
            creationScale: 0.95,
            rampSeconds: 320,
            themeName: "bloom"
        ),
        LevelDefinition(
            id: "L04",
            name: L10n.string("level.04.name"),
            objective: .reachScore(1600),
            allowedShapes: [.drift, .pair, .fan, .pulse, .bloom],
            speedScale: 1,
            creationScale: 1,
            rampSeconds: 280,
            seededCells: [
                .init(face: 0, color: .honey),
                .init(face: 2, color: .dusk),
                .init(face: 4, color: .leaf),
            ],
            themeName: "violet"
        ),
        LevelDefinition(
            id: "L05",
            name: L10n.string("level.05.name"),
            objective: .scoreWithinTime(score: 2600, seconds: 180),
            speedScale: 1.1,
            creationScale: 1.1,
            rampSeconds: 200,
            rows: 5,
            themeName: "ember"
        ),
        LevelDefinition(
            id: "L06",
            name: L10n.string("level.06.name"),
            objective: .reachScore(5000),
            speedScale: 1.25,
            creationScale: 1.2,
            rampSeconds: 150,
            openingIntensity: 0.25,
            themeName: "night"
        ),
    ] }

    /// The menu's self-playing board: a few cells on every face, no two
    /// neighbours alike so nothing ever clears, and nothing new ever falls.
    public static let showcase: LevelDefinition = {
        let heights = [3, 2, 3, 1, 2, 3]
        let palette = CellColor.allCases
        var cells: [LevelDefinition.SeededCell] = []
        for (face, height) in heights.enumerated() {
            for row in 0..<height {
                cells.append(.init(face: face, color: palette[(face + 2 * row) % palette.count]))
            }
        }
        return LevelDefinition(id: "showcase",
                               name: "",
                               objective: .endless,
                               creationScale: 1e-9,
                               seededCells: cells,
                               seed: 1)
    }()

    /// Every level, preferring a bundled `Levels.json` when present.
    public static func all(bundle: Bundle = .main) -> [LevelDefinition] {
        if let loaded = loadFromJSON(bundle: bundle), !loaded.isEmpty {
            return loaded
        }
        return builtIn
    }

    static func loadFromJSON(bundle: Bundle) -> [LevelDefinition]? {
        guard let url = bundle.url(forResource: "Levels", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([LevelDefinition].self, from: data)
    }
}
