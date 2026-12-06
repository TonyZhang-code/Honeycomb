import Foundation

/// The list of playable levels.
///
/// If a `Levels.json` is present in the bundle it wins, so levels can be
/// edited without recompiling. Otherwise the built-in ladder below is used.
/// Add a level by appending to `builtIn` or by shipping the JSON.
public struct LevelCatalog {

    public static let endless = LevelDefinition(
        id: "endless",
        name: NSLocalizedString("level.endless.name", comment: ""),
        objective: .endless
    )

    public static let builtIn: [LevelDefinition] = [
        LevelDefinition(
            id: "L01",
            name: NSLocalizedString("level.01.name", comment: ""),
            objective: .reachScore(300),
            palette: [.amber, .crimson],
            allowedPatterns: [.random],
            speedScale: 0.7,
            creationScale: 0.75,
            rampSeconds: 600,
            initialSpawnInterval: 3000
        ),
        LevelDefinition(
            id: "L02",
            name: NSLocalizedString("level.02.name", comment: ""),
            objective: .clearBlocks(40),
            palette: [.amber, .crimson, .azure],
            allowedPatterns: [.random, .double],
            speedScale: 0.8,
            creationScale: 0.85,
            rampSeconds: 540
        ),
        LevelDefinition(
            id: "L03",
            name: NSLocalizedString("level.03.name", comment: ""),
            objective: .survive(seconds: 90),
            palette: [.amber, .crimson, .azure],
            allowedPatterns: [.random, .double, .crosswise],
            speedScale: 0.9,
            creationScale: 0.9,
            rampSeconds: 420
        ),
        LevelDefinition(
            id: "L04",
            name: NSLocalizedString("level.04.name", comment: ""),
            objective: .reachScore(1200),
            palette: BlockColor.allCases,
            allowedPatterns: [.random, .double, .crosswise, .halfCircle],
            speedScale: 1,
            creationScale: 1,
            rampSeconds: 360,
            preplacedBlocks: [
                .init(side: 0, color: .amber),
                .init(side: 2, color: .azure),
                .init(side: 4, color: .jade),
            ]
        ),
        LevelDefinition(
            id: "L05",
            name: NSLocalizedString("level.05.name", comment: ""),
            objective: .scoreWithinTime(score: 2000, seconds: 180),
            palette: BlockColor.allCases,
            allowedPatterns: WaveGenerator.Pattern.allCases,
            speedScale: 1.1,
            creationScale: 1.1,
            rampSeconds: 240,
            rows: 6
        ),
        LevelDefinition(
            id: "L06",
            name: NSLocalizedString("level.06.name", comment: ""),
            objective: .reachScore(4000),
            palette: BlockColor.allCases,
            allowedPatterns: WaveGenerator.Pattern.allCases,
            speedScale: 1.25,
            creationScale: 1.2,
            rampSeconds: 180,
            startingDifficulty: 6,
            themeName: "midnight"
        ),
    ]

    /// Every level, JSON-provided if available.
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
