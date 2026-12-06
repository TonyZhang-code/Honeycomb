import Foundation

/// Events the engine emits for audio, haptics and UI to react to. The engine
/// itself never touches AVFoundation or UIKit.
public enum GameEvent: Equatable {
    case blockLanded(lane: Int)
    case blocksCleared(count: Int, combo: Int, color: BlockColor)
    case rotated(steps: Int)
    case comboExpired
    case levelCompleted
    case gameOver(score: Int)
}

public enum GamePhase: Equatable {
    case ready
    case playing
    case paused
    case gameOver
    case completed
}

/// The whole game, with no dependency on SwiftUI, UIKit or AVFoundation.
///
/// Drive it by calling `advance(bySeconds:)` once per display frame; it runs a
/// fixed 60 Hz simulation internally so behaviour does not change with the
/// refresh rate.
public final class GameEngine {

    // MARK: Configuration

    public private(set) var level: LevelDefinition
    public private(set) var tunables: Tunables

    // MARK: State

    public private(set) var phase: GamePhase = .ready
    public private(set) var board: HexBoard
    /// Blocks still in flight, not yet attached to the hexagon.
    public private(set) var fallingBlocks: [Block] = []
    public private(set) var floatingTexts: [FloatingText] = []

    public private(set) var score = 0
    public private(set) var comboMultiplier = 1
    public private(set) var blocksCleared = 0
    /// Seconds of game time elapsed.
    public private(set) var elapsed: Double = 0

    /// Render offset produced by impact shakes.
    public private(set) var shakeOffset: (dx: Double, dy: Double) = (0, 0)
    /// Colour of the most recent clear, used to tint the combo timer ring.
    public private(set) var lastClearedColor: BlockColor = .azure
    /// 0...1 remaining fraction of the combo window, or 0 when idle.
    public private(set) var comboProgress: Double = 0

    /// Drained by the presentation layer every frame.
    public private(set) var pendingEvents: [GameEvent] = []

    private var waveGenerator: WaveGenerator
    private var resolver: MatchResolver
    private var lastComboFrame: Double = -.infinity
    private var comboWindow: Double
    private var accumulator: Double = 0
    private let fixedStep = 1.0 / 60.0
    /// Frames of grace at the start so the player can see the board.
    private var startDelay: Double = 15

    // MARK: Lifecycle

    public init(level: LevelDefinition = LevelCatalog.endless,
                baseTunables: Tunables = Tunables()) {
        self.level = level
        let resolved = level.tunables(basedOn: baseTunables)
        self.tunables = resolved
        self.board = HexBoard(tunables: resolved)
        self.resolver = MatchResolver(minimumMatch: resolved.minimumMatch)
        self.comboWindow = resolved.comboFrames
        self.waveGenerator = WaveGenerator(level: level,
                                           tunables: resolved,
                                           seed: level.seed ?? UInt64.random(in: 1...UInt64.max))
        placePreplacedBlocks()
    }

    public func load(level newLevel: LevelDefinition, baseTunables: Tunables = Tunables()) {
        level = newLevel
        tunables = newLevel.tunables(basedOn: baseTunables)
        board = HexBoard(tunables: tunables)
        resolver = MatchResolver(minimumMatch: tunables.minimumMatch)
        comboWindow = tunables.comboFrames
        waveGenerator = WaveGenerator(level: newLevel,
                                      tunables: tunables,
                                      seed: newLevel.seed ?? UInt64.random(in: 1...UInt64.max))
        restart()
    }

    public func restart() {
        board.reset()
        fallingBlocks.removeAll()
        floatingTexts.removeAll()
        score = 0
        comboMultiplier = 1
        blocksCleared = 0
        elapsed = 0
        comboProgress = 0
        lastComboFrame = -.infinity
        accumulator = 0
        startDelay = 15
        pendingEvents.removeAll()
        waveGenerator = WaveGenerator(level: level,
                                      tunables: tunables,
                                      seed: level.seed ?? UInt64.random(in: 1...UInt64.max))
        placePreplacedBlocks()
        phase = .playing
    }

    public func start() {
        if phase == .ready || phase == .gameOver || phase == .completed {
            restart()
        } else {
            phase = .playing
        }
    }

    public func pause() {
        guard phase == .playing else { return }
        phase = .paused
    }

    public func resume() {
        guard phase == .paused else { return }
        phase = .playing
    }

    private func placePreplacedBlocks() {
        for entry in level.preplacedBlocks {
            let side = ((entry.side % board.sides) + board.sides) % board.sides
            // The lane whose blocks land on `side` while the hexagon is unrotated.
            let lane = (board.sides - side) % board.sides
            let block = Block(spawnLane: lane,
                              color: entry.color,
                              speed: 1,
                              distanceFromCentre: tunables.hexInnerRadius,
                              settled: true)
            block.growthFrames = nil
            board.placeDirectly(block, onSide: side)
        }
    }

    // MARK: Input

    /// Rotate the hexagon. `steps` is usually ±1.
    public func rotate(by steps: Int) {
        guard phase == .playing else { return }
        if board.rotate(by: steps) {
            pendingEvents.append(.rotated(steps: steps))
        }
    }

    // MARK: Simulation

    /// Feeds real elapsed time into the fixed-step simulation.
    public func advance(bySeconds seconds: Double) {
        guard phase == .playing else { return }
        // Clamp so a long stall (backgrounding, a breakpoint) cannot fast
        // forward the game.
        accumulator += min(seconds, 0.25)
        while accumulator >= fixedStep {
            accumulator -= fixedStep
            step(dt: 1)
        }
    }

    /// One fixed simulation step. `dt` is in 60 Hz frames.
    func step(dt: Double) {
        board.advanceRotation(dt: dt)
        shakeOffset = board.consumeShakeOffset(dt: dt)
        advanceAnimations(dt: dt)

        if startDelay > 0 {
            startDelay -= dt
            board.frameCount += dt
            return
        }

        elapsed += dt / 60
        board.frameCount += dt

        spawnNewBlocks(dt: dt)
        moveFallingBlocks(dt: dt)
        resolveMatches()
        removeClearedBlocks()
        collapseStacks(dt: dt)
        updateComboWindow()
        checkObjective()
    }

    private func advanceAnimations(dt: Double) {
        for block in fallingBlocks {
            block.advanceRotation(dt: dt, acceleration: tunables.angularAcceleration)
            block.advanceGrowth(dt: dt, over: tunables.spawnGrowthFrames)
            block.advanceFlash(dt: dt)
        }
        for stack in board.stacks {
            for block in stack {
                block.advanceRotation(dt: dt, acceleration: tunables.angularAcceleration)
                block.advanceGrowth(dt: dt, over: tunables.spawnGrowthFrames)
                block.advanceFlash(dt: dt)
                block.advanceFade(dt: dt, rate: tunables.fadeOutFramesPerStep)
            }
        }
        for index in floatingTexts.indices {
            floatingTexts[index].advance(dt: dt)
        }
        floatingTexts.removeAll { !$0.isAlive }
    }

    private func spawnNewBlocks(dt: Double) {
        for spawn in waveGenerator.tick(dt: dt) {
            let block = Block(spawnLane: spawn.lane,
                              color: spawn.color,
                              speed: spawn.speed,
                              distanceFromCentre: tunables.spawnDistance)
            fallingBlocks.append(block)
        }
    }

    private func moveFallingBlocks(dt: Double) {
        for block in fallingBlocks {
            // A block grows into existence before it starts moving.
            guard block.growthFrames == nil else { continue }
            board.resolveFalling(block, dt: dt)
        }
        let landed = fallingBlocks.filter { $0.phase != .falling }
        if !landed.isEmpty {
            fallingBlocks.removeAll { $0.phase != .falling }
            for block in landed {
                pendingEvents.append(.blockLanded(lane: block.spawnLane))
            }
        }
    }

    private func resolveMatches() {
        var checks: [MatchResolver.Coordinate] = []
        for (side, stack) in board.stacks.enumerated() {
            for (index, block) in stack.enumerated() where block.needsMatchCheck {
                block.needsMatchCheck = false
                checks.append(.init(side: side, index: index))
            }
        }
        guard !checks.isEmpty else { return }

        for origin in checks {
            let group = resolver.group(containing: origin, on: board)
            guard !group.isEmpty else { continue }
            clear(group: group)
        }
    }

    private func clear(group: Set<MatchResolver.Coordinate>) {
        var cleared: [Block] = []
        for coordinate in group {
            guard board.stacks.indices.contains(coordinate.side) else { continue }
            let stack = board.stacks[coordinate.side]
            guard stack.indices.contains(coordinate.index) else { continue }
            let block = stack[coordinate.index]
            guard block.phase == .settled else { continue }
            block.phase = .clearing
            cleared.append(block)
            board.addShake(lane: coordinate.side, magnitude: 3)
        }
        guard let first = cleared.first else { return }

        let now = board.frameCount
        if now - lastComboFrame < comboWindow {
            comboMultiplier += 1
            comboWindow = max(60, (1 / tunables.creationSpeedModifier)
                              * (waveGenerator.spawnInterval / 16.666667) * 3)
            let centre = centroid(of: cleared)
            floatingTexts.append(FloatingText(text: "×\(comboMultiplier)",
                                              x: centre.x,
                                              y: centre.y,
                                              color: nil))
        } else {
            comboWindow = tunables.comboFrames
            comboMultiplier = 1
        }
        lastComboFrame = now

        let points = cleared.count * cleared.count * comboMultiplier
        score += points
        blocksCleared += cleared.count
        lastClearedColor = first.color
        floatingTexts.append(FloatingText(text: "+\(points)",
                                          x: 0,
                                          y: 0,
                                          color: first.color))
        waveGenerator.didClearBlocks(cleared.count)
        pendingEvents.append(.blocksCleared(count: cleared.count,
                                            combo: comboMultiplier,
                                            color: first.color))
    }

    private func centroid(of blocks: [Block]) -> (x: Double, y: Double) {
        guard !blocks.isEmpty else { return (0, 0) }
        var x = 0.0
        var y = 0.0
        for block in blocks {
            let radians = block.angle * .pi / 180
            let distance = block.distanceFromCentre + tunables.blockHeight / 2
            x += sin(radians) * distance
            y -= cos(radians) * distance
        }
        return (x / Double(blocks.count), y / Double(blocks.count))
    }

    private func removeClearedBlocks() {
        _ = board.pruneCleared()
    }

    private func collapseStacks(dt: Double) {
        for side in board.stacks.indices {
            for index in board.stacks[side].indices {
                board.settleGap(side: side, index: index, dt: dt)
            }
        }
    }

    private func updateComboWindow() {
        let since = board.frameCount - lastComboFrame
        if since < comboWindow {
            comboProgress = max(0, 1 - since / comboWindow)
        } else {
            if comboProgress > 0 {
                comboProgress = 0
                comboMultiplier = 1
                pendingEvents.append(.comboExpired)
            }
        }
    }

    // MARK: Win and loss

    private func checkObjective() {
        if board.isOverflowing {
            phase = .gameOver
            pendingEvents.append(.gameOver(score: score))
            return
        }

        if let limit = level.objective.timeLimit, elapsed >= limit {
            switch level.objective {
            case .survive:
                complete()
            case .scoreWithinTime(let target, _):
                if score >= target { complete() } else {
                    phase = .gameOver
                    pendingEvents.append(.gameOver(score: score))
                }
            default:
                break
            }
            return
        }

        switch level.objective {
        case .reachScore(let target) where score >= target:
            complete()
        case .clearBlocks(let target) where blocksCleared >= target:
            complete()
        default:
            break
        }
    }

    private func complete() {
        guard phase == .playing else { return }
        phase = .completed
        pendingEvents.append(.levelCompleted)
    }

    // MARK: Events

    /// Removes and returns everything queued since the last call.
    public func drainEvents() -> [GameEvent] {
        let events = pendingEvents
        pendingEvents.removeAll()
        return events
    }

    // MARK: Progress reporting

    /// 0...1 progress towards the level's objective, or `nil` for endless.
    public var objectiveProgress: Double? {
        switch level.objective {
        case .endless:
            return nil
        case .reachScore(let target), .scoreWithinTime(let target, _):
            return min(1, Double(score) / Double(max(1, target)))
        case .clearBlocks(let target):
            return min(1, Double(blocksCleared) / Double(max(1, target)))
        case .survive(let seconds):
            return min(1, elapsed / max(1, seconds))
        }
    }

    /// Seconds left, for objectives with a clock.
    public var timeRemaining: Double? {
        guard let limit = level.objective.timeLimit else { return nil }
        return max(0, limit - elapsed)
    }

    public var difficulty: Double { waveGenerator.difficulty }
}
