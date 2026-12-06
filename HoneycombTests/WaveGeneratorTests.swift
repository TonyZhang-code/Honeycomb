import Testing
@testable import Honeycomb

@Suite("Wave generator")
struct WaveGeneratorTests {

    private let level = LevelDefinition(id: "w", name: "W", seed: 7)

    private func run(seed: UInt64, frames: Int) -> [WaveGenerator.Spawn] {
        var level = self.level
        level.seed = seed
        let generator = WaveGenerator(level: level, tunables: Tunables(), seed: seed)
        var spawns: [WaveGenerator.Spawn] = []
        for _ in 0..<frames {
            spawns.append(contentsOf: generator.tick(dt: 1))
        }
        return spawns
    }

    @Test("the same seed produces the same waves")
    func seedIsDeterministic() {
        let first = run(seed: 1234, frames: 1200)
        let second = run(seed: 1234, frames: 1200)
        #expect(first.count == second.count)
        #expect(zip(first, second).allSatisfy { $0.lane == $1.lane && $0.color == $1.color })
    }

    @Test("different seeds diverge")
    func differentSeedsDiffer() {
        let first = run(seed: 1, frames: 1200)
        let second = run(seed: 999, frames: 1200)
        let sameLanes = zip(first, second).allSatisfy { $0.lane == $1.lane }
        #expect(!(sameLanes && first.count == second.count))
    }

    @Test("every spawn lands in a valid lane")
    func lanesAreInRange() {
        for spawn in run(seed: 42, frames: 3000) {
            #expect((0..<6).contains(spawn.lane))
            #expect(spawn.speed > 0)
        }
    }

    @Test("only the level's palette is used")
    func respectsPalette() {
        var level = self.level
        level.palette = [.amber, .azure]
        let generator = WaveGenerator(level: level, tunables: Tunables(), seed: 5)
        for _ in 0..<3000 {
            for spawn in generator.tick(dt: 1) {
                #expect([BlockColor.amber, .azure].contains(spawn.color))
            }
        }
    }

    @Test("difficulty never exceeds the cap")
    func difficultyIsCapped() {
        var level = self.level
        level.rampSeconds = 1
        level.maximumDifficulty = 10
        let generator = WaveGenerator(level: level, tunables: Tunables(), seed: 3)
        for _ in 0..<6000 { _ = generator.tick(dt: 1) }
        #expect(generator.difficulty <= 10)
    }

    @Test("spawns speed up but never past the floor")
    func intervalHasAFloor() {
        let tunables = Tunables()
        let generator = WaveGenerator(level: level, tunables: tunables, seed: 11)
        for _ in 0..<20000 { _ = generator.tick(dt: 1) }
        #expect(generator.spawnInterval >= tunables.minimumSpawnInterval)
    }
}
