import Testing
@testable import Honeycomb

@Suite("Swarm director")
struct SwarmTests {

    private func level(seed: UInt64 = 7,
                       palette: [CellColor] = CellColor.allCases,
                       shapes: [Swarm.Shape] = Swarm.Shape.allCases) -> LevelDefinition {
        LevelDefinition(id: "w", name: "W",
                        palette: palette,
                        allowedShapes: shapes,
                        seed: seed)
    }

    private func run(seed: UInt64, frames: Int) -> [Swarm.Release] {
        let swarm = Swarm(level: level(seed: seed), balance: Balance(), seed: seed)
        var releases: [Swarm.Release] = []
        for _ in 0..<frames {
            releases.append(contentsOf: swarm.tick(dt: 1))
        }
        return releases
    }

    @Test("the same seed plays the same run")
    func seedIsDeterministic() {
        let first = run(seed: 1234, frames: 2400)
        let second = run(seed: 1234, frames: 2400)
        #expect(first.count == second.count)
        #expect(!first.isEmpty)
        #expect(zip(first, second).allSatisfy { $0.lane == $1.lane && $0.color == $1.color })
    }

    @Test("different seeds diverge")
    func differentSeedsDiffer() {
        let first = run(seed: 1, frames: 2400)
        let second = run(seed: 999, frames: 2400)
        let identical = first.count == second.count
            && zip(first, second).allSatisfy { $0.lane == $1.lane && $0.color == $1.color }
        #expect(!identical)
    }

    @Test("every release lands in a real lane at a real speed")
    func releasesAreWellFormed() {
        for release in run(seed: 42, frames: 4000) {
            #expect((0..<6).contains(release.lane))
            #expect(release.speed > 0)
        }
    }

    @Test("only the level's palette is used")
    func respectsPalette() {
        let allowed: [CellColor] = [.honey, .dusk]
        let swarm = Swarm(level: level(palette: allowed), balance: Balance(), seed: 5)
        for _ in 0..<4000 {
            for release in swarm.tick(dt: 1) {
                #expect(allowed.contains(release.color))
            }
        }
    }

    @Test("only the level's shapes are dealt")
    func respectsShapeList() {
        let swarm = Swarm(level: level(shapes: [.drift, .pair]),
                          balance: Balance(), seed: 11)
        var seen: Set<Swarm.Shape> = []
        for _ in 0..<6000 {
            _ = swarm.tick(dt: 1)
            seen.insert(swarm.shape)
        }
        #expect(seen.isSubset(of: [.drift, .pair]))
    }

    @Test("the deck deals every shape before repeating the set")
    func deckCoversEveryShape() {
        let swarm = Swarm(level: level(), balance: Balance(), seed: 3)
        var seen: Set<Swarm.Shape> = []
        for _ in 0..<40000 {
            _ = swarm.tick(dt: 1)
            seen.insert(swarm.shape)
        }
        #expect(seen == Set(Swarm.Shape.allCases))
    }

    @Test("intensity climbs to one and stops there")
    func intensityIsCapped() {
        var level = self.level()
        level.rampSeconds = 1
        let swarm = Swarm(level: level, balance: Balance(), seed: 3)
        for _ in 0..<6000 { _ = swarm.tick(dt: 1) }
        #expect(swarm.intensity == 1)
    }

    @Test("clearing cells pushes the run along its ramp")
    func clearingAdvancesIntensity() {
        var level = self.level()
        level.rampSeconds = 1_000_000
        let swarm = Swarm(level: level, balance: Balance(), seed: 3)
        let before = swarm.intensity
        swarm.didClear(50)
        #expect(swarm.intensity > before)
        #expect(swarm.intensity <= 1)
    }

    @Test("releases get faster as intensity rises")
    func paceRisesWithIntensity() {
        let balance = Balance()
        let slow = Swarm(level: level(), balance: balance, seed: 8)
        let fast = Swarm(level: level(), balance: balance, seed: 8)
        fast.didClear(10_000)

        func firstSpeed(_ swarm: Swarm) -> Double {
            for _ in 0..<6000 {
                if let release = swarm.tick(dt: 1).first { return release.speed }
            }
            return 0
        }
        #expect(firstSpeed(fast) > firstSpeed(slow))
    }
}
