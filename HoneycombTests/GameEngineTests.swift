import Testing
@testable import Honeycomb

@Suite("Game engine")
struct GameEngineTests {

    /// A level that never releases anything, so a test can build the comb by
    /// hand and know nothing else will interfere.
    private func quietLevel(objective: LevelObjective = .endless,
                            rows: Int = 6) -> LevelDefinition {
        LevelDefinition(id: "test",
                        name: "Test",
                        objective: objective,
                        palette: [.honey],
                        allowedShapes: [.drift],
                        rampSeconds: 1_000_000,
                        rows: rows,
                        seed: 42)
    }

    private func engine(_ level: LevelDefinition) -> GameEngine {
        var balance = Balance()
        // Push the first release far beyond anything a test runs for.
        balance.openingSpawnInterval = 1_000_000_000
        balance.peakSpawnInterval = 1_000_000_000
        let engine = GameEngine(level: level, baseBalance: balance)
        engine.start()
        for _ in 0..<24 { engine.step(dt: 1) }   // past the opening calm
        return engine
    }

    private func stack(_ engine: GameEngine, face: Int, colours: [CellColor]) {
        for colour in colours {
            let cell = Cell(entryLane: (6 - face) % 6,
                            color: colour,
                            speed: 1,
                            distance: 0,
                            lodged: true)
            engine.comb.seed(cell, onFace: face)
            cell.needsClusterCheck = true
        }
    }

    // MARK: Scoring

    @Test("the smallest cluster scores base value per cell")
    func baseScore() {
        let engine = engine(quietLevel())
        stack(engine, face: 0, colours: [.honey, .honey, .honey])
        engine.step(dt: 1)
        // 10 × 3 cells × no size bonus × no chain bonus
        #expect(engine.score == 30)
        #expect(engine.cellsCleared == 3)
    }

    @Test("bigger clusters are worth more per cell")
    func sizeBonusIsSuperlinear() {
        let engine = engine(quietLevel())
        stack(engine, face: 0, colours: Array(repeating: .honey, count: 6))
        engine.step(dt: 1)
        // 10 × 6 cells × (1 + 0.5 × 3) = 150, versus 60 if it were flat.
        #expect(engine.score == 150)
    }

    @Test("the score formula matches its definition")
    func scoreFormula() {
        let engine = engine(quietLevel())
        #expect(engine.value(ofClusterSized: 3) == 30)
        #expect(engine.value(ofClusterSized: 4) == 60)
        #expect(engine.value(ofClusterSized: 5) == 100)
    }

    // MARK: Clearing

    @Test("cleared cells leave the comb")
    func clearedCellsAreRemoved() {
        let engine = engine(quietLevel())
        stack(engine, face: 0, colours: [.honey, .honey, .honey])
        for _ in 0..<40 { engine.step(dt: 1) }
        #expect(engine.comb.stacks[0].isEmpty)
    }

    @Test("cells above a cleared gap drop into it")
    func cellsFallIntoGaps() {
        let engine = engine(quietLevel())
        // Three to clear, with a different colour riding on top.
        stack(engine, face: 0, colours: [.honey, .honey, .honey, .dusk])
        for _ in 0..<120 { engine.step(dt: 1) }
        #expect(engine.comb.stacks[0].count == 1)
        #expect(engine.comb.stacks[0][0].color == .dusk)
        #expect(abs(engine.comb.stacks[0][0].distance - engine.balance.hubInradius) < 0.001)
    }

    // MARK: Chains

    @Test("a second clear inside the window raises the chain")
    func chainRaises() {
        let engine = engine(quietLevel())
        stack(engine, face: 0, colours: [.honey, .honey, .honey])
        engine.step(dt: 1)
        #expect(engine.chain == 1)
        stack(engine, face: 2, colours: [.honey, .honey, .honey])
        engine.step(dt: 1)
        #expect(engine.chain == 2)
        // 10 × 3 × 1 × (1 + 0.35) = 40.5, rounded.
        #expect(engine.score == 30 + 41)
    }

    @Test("the chain lapses once the window closes")
    func chainLapses() {
        let engine = engine(quietLevel())
        stack(engine, face: 0, colours: [.honey, .honey, .honey])
        engine.step(dt: 1)
        for _ in 0..<Int(engine.balance.chainWindowFrames + 10) { engine.step(dt: 1) }
        #expect(engine.chain == 1)
        #expect(engine.chainProgress == 0)
    }

    // MARK: Objectives

    @Test("the comb overflowing ends the run")
    func overflowEndsTheRun() {
        let engine = engine(quietLevel(rows: 3))
        // Four different colours, so nothing clears and the stack just grows.
        stack(engine, face: 0, colours: [.honey, .rose, .dusk, .leaf])
        engine.step(dt: 1)
        #expect(engine.phase == .failed)
        #expect(engine.failureReason == .overflowed)
    }

    @Test("reaching the target score clears the level")
    func scoreObjective() {
        let engine = engine(quietLevel(objective: .reachScore(30)))
        stack(engine, face: 0, colours: [.honey, .honey, .honey])
        engine.step(dt: 1)
        #expect(engine.phase == .cleared)
    }

    @Test("a cell-count objective clears")
    func clearCountObjective() {
        let engine = engine(quietLevel(objective: .clearCells(3)))
        stack(engine, face: 0, colours: [.honey, .honey, .honey])
        engine.step(dt: 1)
        #expect(engine.phase == .cleared)
    }

    @Test("a survival objective clears when the clock runs out")
    func survivalObjective() {
        let engine = engine(quietLevel(objective: .survive(seconds: 1)))
        for _ in 0..<70 { engine.step(dt: 1) }
        #expect(engine.phase == .cleared)
    }

    @Test("missing the target inside the time limit ends the run")
    func timedObjectiveCanBeFailed() {
        let engine = engine(quietLevel(objective: .scoreWithinTime(score: 9999, seconds: 1)))
        for _ in 0..<70 { engine.step(dt: 1) }
        #expect(engine.phase == .failed)
        #expect(engine.failureReason == .outOfTime)
    }

    // MARK: Loop behaviour

    @Test("pausing freezes the simulation")
    func pausingFreezesTime() {
        let engine = engine(quietLevel())
        let before = engine.elapsed
        engine.pause()
        engine.advance(bySeconds: 1)
        #expect(engine.elapsed == before)
    }

    @Test("a long stall cannot fast-forward the run")
    func stallIsClamped() {
        let engine = engine(quietLevel())
        let before = engine.elapsed
        engine.advance(bySeconds: 30)
        #expect(engine.elapsed - before < 0.3)
    }

    @Test("a clear reports an event for sound and haptics")
    func clearingReportsAnEvent() {
        let engine = engine(quietLevel())
        _ = engine.drainEvents()
        stack(engine, face: 0, colours: [.honey, .honey, .honey])
        engine.step(dt: 1)
        #expect(engine.drainEvents().contains { event in
            if case .clusterCleared(let count, _, _) = event { return count == 3 }
            return false
        })
    }

    @Test("turning moves the landing face")
    func turningChangesLandingFace() {
        let engine = engine(quietLevel())
        let before = engine.comb.face(forEntryLane: 0)
        engine.turn(by: 1)
        #expect(engine.comb.face(forEntryLane: 0) != before)
    }

    @Test("seeded cells are on the comb before the first frame")
    func seededCellsArePlaced() {
        var level = quietLevel()
        level.seededCells = [
            .init(face: 2, color: .honey),
            .init(face: 2, color: .rose),
        ]
        let engine = GameEngine(level: level)
        #expect(engine.comb.stacks[2].count == 2)
    }

    @Test("restarting wipes the board and the score")
    func restartResets() {
        let engine = engine(quietLevel())
        stack(engine, face: 0, colours: [.honey, .honey, .honey])
        engine.step(dt: 1)
        #expect(engine.score > 0)
        engine.restart()
        #expect(engine.score == 0)
        #expect(engine.cellsCleared == 0)
        #expect(engine.comb.lodgedCount == 0)
        #expect(engine.phase == .playing)
    }
}
