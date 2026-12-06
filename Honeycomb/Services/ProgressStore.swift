import Foundation

/// High scores and level progress, persisted in `UserDefaults`.
///
/// Small enough that a database would be overkill; swap the two `save`
/// functions for something else if that changes.
@MainActor
public final class ProgressStore: ObservableObject {

    public static let shared = ProgressStore()

    /// Best endless score.
    @Published public private(set) var bestScore: Int
    /// Best score per level id.
    @Published public private(set) var levelBestScores: [String: Int]
    /// Ids of levels the player has finished.
    @Published public private(set) var completedLevelIDs: Set<String>

    private enum Keys {
        static let bestScore = "honeycomb.progress.bestScore"
        static let levelBest = "honeycomb.progress.levelBestScores"
        static let completed = "honeycomb.progress.completedLevels"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.bestScore = defaults.integer(forKey: Keys.bestScore)
        self.levelBestScores = defaults.dictionary(forKey: Keys.levelBest) as? [String: Int] ?? [:]
        let completed = defaults.array(forKey: Keys.completed) as? [String] ?? []
        self.completedLevelIDs = Set(completed)
    }

    public func bestScore(forLevel id: String) -> Int {
        levelBestScores[id] ?? 0
    }

    public func isCompleted(_ id: String) -> Bool {
        completedLevelIDs.contains(id)
    }

    /// A level is unlocked when the one before it is finished. The first level
    /// and endless mode are always available.
    public func isUnlocked(_ level: LevelDefinition, in catalog: [LevelDefinition]) -> Bool {
        guard let index = catalog.firstIndex(where: { $0.id == level.id }) else { return true }
        guard index > 0 else { return true }
        return isCompleted(catalog[index - 1].id)
    }

    public func record(score: Int, forLevel id: String, completed: Bool) {
        if score > bestScore(forLevel: id) {
            levelBestScores[id] = score
            defaults.set(levelBestScores, forKey: Keys.levelBest)
        }
        if score > bestScore {
            bestScore = score
            defaults.set(score, forKey: Keys.bestScore)
        }
        if completed, !completedLevelIDs.contains(id) {
            completedLevelIDs.insert(id)
            defaults.set(Array(completedLevelIDs), forKey: Keys.completed)
        }
    }

    public func resetAll() {
        bestScore = 0
        levelBestScores = [:]
        completedLevelIDs = []
        defaults.removeObject(forKey: Keys.bestScore)
        defaults.removeObject(forKey: Keys.levelBest)
        defaults.removeObject(forKey: Keys.completed)
    }
}
