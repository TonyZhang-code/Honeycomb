import Testing
@testable import Honeycomb

@Suite("Game engine")
struct GameEngineTests {

    /// A level that never spawns anything, so a test can set up the board by hand.
    private func quietLevel(objective: LevelObjective = .endless,
                            rows: Int = 7) -> LevelDefinition {
        LevelDefinition(id: "test",
                        name: "Test",
                        objective: objective,
                        palette: [.amber],
                        allowedPatterns: [.random],
                        speedScale: 1,
                        creationScale: 1,
                        rampSeconds: 1_000_000,
                        initialSpawnInterval: 1_000_000_000,
                        rows: rows,
                        seed: 42)
    }

    private func engine(_ level: LevelDefinition) -> GameEngine {
        let engine = GameEngine(level: level)
        engine.start()
        // Step past the opening grace period.
        for _ in 0..<20 { engine.step(dt: 1) }
        return engine
    }

    private func stack(_ engine: GameEngine, side: Int, colors: [BlockColor]) {
        for color in colors {
            let block = Block(spawnLane: (6 - side) % 6,
                              color: color,
                              speed: 1,
                              distanceFromCentre: 0,
                              settled: true)
            block.growthFrames = nil
            engine.board.placeDirectly(block, onSide: side)
        }
        engine.board.stacks[side].last?.needsMatchCheck = true
    }

    @Test("clearing three blocks scores nine points")
    func scoreFormula() {
        let engine = engine(quietLevel())
        stack(engine, side: 0, colors: [.amber, .amber, .amber])
        engine.step(dt: 1)
        #expect(engine.score == 9)
        #expect(engine.blocksCleared == 3)
    }

    @Test("a bigger group scores more than two smaller ones")
    func groupSizeIsSuperlinear() {
        let big = engine(quietLevel())
        stack(big, side: 0, colors: [.amber, .amber, .amber, .amber, .amber, .amber])
        big.step(dt: 1)
        #expect(big.score == 36)
    }

    @Test("cleared blocks disappear from the board")
    func clearedBlocksAreRemoved() {
        let engine = engine(quietLevel())
        stack(engine, side: 0, colors: [.amber, .amber, .amber])
        // Long enough for the fade-out to finish.
        for _ in 0..<40 { engine.step(dt: 1) }
        #expect(engine.board.stacks[0].isEmpty)
    }

    @Test("the game ends when a stack passes the row limit")
    func overflowEndsTheGame() {
        let engine = engine(quietLevel(rows: 3))
        // Four different colours, so nothing matches and nothing clears.
        stack(engine, side: 0, colors: [.amber, .crimson, .azure, .jade])
        engine.step(dt: 1)
        #expect(engine.phase == .gameOver)
    }

    @Test("reaching the target score completes the level")
    func scoreObjectiveCompletes() {
        let engine = engine(quietLevel(objective: .reachScore(9)))
        stack(engine, side: 0, colors: [.amber, .amber, .amber])
        engine.step(dt: 1)
        #expect(engine.phase == .completed)
    }

    @Test("a clear-count objective completes")
    func clearObjectiveCompletes() {
        let engine = engine(quietLevel(objective: .clearBlocks(3)))
        stack(engine, side: 0, colors: [.amber, .amber, .amber])
        engine.step(dt: 1)
        #expect(engine.phase == .completed)
    }

    @Test("a survival objective completes when the clock runs out")
    func survivalObjectiveCompletes() {
        let engine = engine(quietLevel(objective: .survive(seconds: 1)))
        for _ in 0..<70 { engine.step(dt: 1) }
        #expect(engine.phase == .completed)
    }

    @Test("pausing stops the simulation")
    func pausingFreezesTime() {
        let engine = engine(quietLevel())
        let before = engine.elapsed
        engine.pause()
        engine.advance(bySeconds: 1)
        #expect(engine.elapsed == before)
    }

    @Test("a long stall cannot fast-forward the game")
    func stallIsClamped() {
        let engine = engine(quietLevel())
        let before = engine.elapsed
        engine.advance(bySeconds: 30)
        // 0.25 s of clamped time, i.e. 15 frames.
        #expect(engine.elapsed - before < 0.3)
    }

    @Test("a clear emits an event for audio and haptics")
    func clearingEmitsAnEvent() {
        let engine = engine(quietLevel())
        _ = engine.drainEvents()
        stack(engine, side: 0, colors: [.amber, .amber, .amber])
        engine.step(dt: 1)
        let events = engine.drainEvents()
        #expect(events.contains { event in
            if case .blocksCleared(let count, _, _) = event { return count == 3 }
            return false
        })
    }

    @Test("rotating the board moves the landing side")
    func rotationChangesLandingSide() {
        let engine = engine(quietLevel())
        let before = engine.board.landingSide(forSpawnLane: 0)
        engine.rotate(by: 1)
        #expect(engine.board.landingSide(forSpawnLane: 0) != before)
    }

    @Test("pre-placed blocks are on the board from the start")
    func preplacedBlocksArePlaced() {
        var level = quietLevel()
        level.preplacedBlocks = [
            .init(side: 2, color: .amber),
            .init(side: 2, color: .crimson),
        ]
        let engine = GameEngine(level: level)
        #expect(engine.board.stacks[2].count == 2)
    }
}
