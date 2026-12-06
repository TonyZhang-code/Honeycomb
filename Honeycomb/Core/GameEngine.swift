import Foundation

/// Things the engine reports so sound, haptics and UI can react. The engine
/// itself never touches AVFoundation or UIKit.
public enum GameEvent: Equatable {
    case cellLanded(lane: Int)
    case clusterCleared(count: Int, chain: Int, color: CellColor)
    case turned(steps: Int)
    case chainLapsed
    case levelCleared
    case runFailed(reason: FailureReason, score: Int)
}

/// Why a run ended badly.
public enum FailureReason: Equatable, Sendable {
    /// A stack grew past the rim.
    case overflowed
    /// The clock ran out before the objective was met.
    case outOfTime
}

public enum GamePhase: Equatable {
    case ready
    case playing
    case paused
    case failed
    case cleared
}

/// The game, with no dependency on SwiftUI, UIKit or AVFoundation.
///
/// Call `advance(bySeconds:)` once per display frame. Internally it runs a
/// fixed 60 Hz simulation, so the game behaves the same on a 60 Hz and a
/// 120 Hz screen and a stall cannot fast-forward it.
public final class GameEngine {

    // MARK: Configuration

    public private(set) var level: LevelDefinition
    public private(set) var balance: Balance

    // MARK: State

    public private(set) var phase: GamePhase = .ready
    public private(set) var comb: Comb
    /// Cells still travelling, not yet lodged.
    public private(set) var travellingCells: [Cell] = []
    public private(set) var floatingTexts: [FloatingText] = []

    public private(set) var score = 0
    /// How many clears in a row have landed inside the chain window.
    public private(set) var chain = 1
    public private(set) var cellsCleared = 0
    /// Seconds of game time elapsed.
    public private(set) var elapsed: Double = 0

    /// Colour of the most recent clear, used to tint the chain timer.
    public private(set) var lastClearedColor: CellColor = .honey
    /// 0...1 of the chain window still left, or 0 when no chain is running.
    public private(set) var chainProgress: Double = 0
    /// Why the run ended, once `phase` is `.failed`.
    public private(set) var failureReason: FailureReason?

    /// Drained by the presentation layer every frame.
    public private(set) var pendingEvents: [GameEvent] = []

    private var swarm: Swarm
    private var finder: ClusterFinder
    private var lastClearFrame: Double = -.infinity
    private var chainWindow: Double
    private var accumulator: Double = 0
    private let fixedStep = 1.0 / 60.0
    /// Frames of calm at the start so the player can take in the board.
    private var openingCalm: Double = 18

    // MARK: Lifecycle

    public init(level: LevelDefinition = LevelCatalog.endless,
                baseBalance: Balance = Balance()) {
        self.level = level
        let resolved = level.balance(basedOn: baseBalance)
        self.balance = resolved
        self.comb = Comb(balance: resolved)
        self.finder = ClusterFinder(minimumCluster: resolved.minimumCluster)
        self.chainWindow = resolved.chainWindowFrames
        self.swarm = Swarm(level: level,
                           balance: resolved,
                           seed: level.seed ?? UInt64.random(in: 1...UInt64.max))
        seedStartingCells()
    }

    public func load(level newLevel: LevelDefinition, baseBalance: Balance = Balance()) {
        level = newLevel
        balance = newLevel.balance(basedOn: baseBalance)
        comb = Comb(balance: balance)
        finder = ClusterFinder(minimumCluster: balance.minimumCluster)
        restart()
    }

    public func restart() {
        comb.clear()
        travellingCells.removeAll()
        floatingTexts.removeAll()
        score = 0
        chain = 1
        cellsCleared = 0
        elapsed = 0
        chainProgress = 0
        chainWindow = balance.chainWindowFrames
        lastClearFrame = -.infinity
        accumulator = 0
        openingCalm = 18
        failureReason = nil
        pendingEvents.removeAll()
        swarm = Swarm(level: level,
                      balance: balance,
                      seed: level.seed ?? UInt64.random(in: 1...UInt64.max))
        seedStartingCells()
        phase = .playing
    }

    public func start() {
        if phase == .ready || phase == .failed || phase == .cleared {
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

    private func seedStartingCells() {
        for entry in level.seededCells {
            let face = ((entry.face % comb.faces) + comb.faces) % comb.faces
            // The lane whose cells land on `face` while the comb is unturned.
            let lane = (comb.faces - face) % comb.faces
            let cell = Cell(entryLane: lane,
                            color: entry.color,
                            speed: balance.openingFallSpeed,
                            distance: balance.hubInradius,
                            lodged: true)
            comb.seed(cell, onFace: face)
        }
    }

    // MARK: Input

    /// Turn the comb. `steps` is normally ±1.
    public func turn(by steps: Int) {
        guard phase == .playing else { return }
        if comb.turn(by: steps) {
            pendingEvents.append(.turned(steps: steps))
        }
    }

    // MARK: Simulation

    /// Feeds real elapsed time into the fixed-step simulation.
    public func advance(bySeconds seconds: Double) {
        guard phase == .playing else { return }
        // Clamp so a long stall — backgrounding, a breakpoint — cannot
        // fast-forward the run.
        accumulator += min(seconds, 0.25)
        while accumulator >= fixedStep {
            accumulator -= fixedStep
            step(dt: 1)
        }
    }

    /// One fixed step. `dt` is measured in 60 Hz frames.
    func step(dt: Double) {
        comb.easeHeading(dt: dt)
        comb.decayNudge(dt: dt)
        advanceAnimations(dt: dt)

        if openingCalm > 0 {
            openingCalm -= dt
            comb.frameCount += dt
            return
        }

        elapsed += dt / 60
        comb.frameCount += dt

        releaseNewCells(dt: dt)
        advanceTravellingCells(dt: dt)
        resolveClusters()
        comb.discardSpent()
        closeGaps(dt: dt)
        updateChainWindow()
        checkObjective()
    }

    private func advanceAnimations(dt: Double) {
        for cell in travellingCells {
            cell.easeHeading(dt: dt, responsiveness: balance.turnResponsiveness)
            cell.advanceEntry(dt: dt, over: balance.entryFrames)
            cell.advanceImpact(dt: dt)
        }
        for stack in comb.stacks {
            for cell in stack {
                cell.easeHeading(dt: dt, responsiveness: balance.turnResponsiveness)
                cell.advanceEntry(dt: dt, over: balance.entryFrames)
                cell.advanceImpact(dt: dt)
                cell.advanceDissolve(dt: dt, over: balance.dissolveFrames)
            }
        }
        for index in floatingTexts.indices {
            floatingTexts[index].advance(dt: dt)
        }
        floatingTexts.removeAll { !$0.isAlive }
    }

    private func releaseNewCells(dt: Double) {
        for release in swarm.tick(dt: dt) {
            travellingCells.append(Cell(entryLane: release.lane,
                                        color: release.color,
                                        speed: release.speed,
                                        distance: balance.entryDistance))
        }
    }

    private func advanceTravellingCells(dt: Double) {
        for cell in travellingCells {
            comb.advanceTravel(cell, dt: dt)
        }
        let lodged = travellingCells.filter { $0.phase != .descending }
        guard !lodged.isEmpty else { return }
        travellingCells.removeAll { $0.phase != .descending }
        for cell in lodged {
            pendingEvents.append(.cellLanded(lane: cell.entryLane))
        }
    }

    private func resolveClusters() {
        var checks: [ClusterFinder.Slot] = []
        for (face, stack) in comb.stacks.enumerated() {
            for (index, cell) in stack.enumerated() where cell.needsClusterCheck {
                cell.needsClusterCheck = false
                checks.append(.init(face: face, index: index))
            }
        }
        guard !checks.isEmpty else { return }

        for origin in checks {
            let cluster = finder.cluster(containing: origin, on: comb)
            guard !cluster.isEmpty else { continue }
            clear(cluster: cluster)
        }
    }

    private func clear(cluster: Set<ClusterFinder.Slot>) {
        var cleared: [Cell] = []
        for slot in cluster {
            guard comb.stacks.indices.contains(slot.face) else { continue }
            let stack = comb.stacks[slot.face]
            guard stack.indices.contains(slot.index) else { continue }
            let cell = stack[slot.index]
            guard cell.phase == .lodged else { continue }
            cell.phase = .dissolving
            cleared.append(cell)
        }
        guard let first = cleared.first else { return }

        advanceChain()

        let points = value(ofClusterSized: cleared.count)
        score += points
        cellsCleared += cleared.count
        lastClearedColor = first.color

        let centre = centroid(of: cleared)
        floatingTexts.append(FloatingText(text: "+\(points)",
                                          x: centre.x,
                                          y: centre.y,
                                          color: first.color))
        if chain > 1 {
            floatingTexts.append(FloatingText(text: chainLabel(chain),
                                              x: 0,
                                              y: 0,
                                              color: nil))
        }

        swarm.didClear(cleared.count)
        pendingEvents.append(.clusterCleared(count: cleared.count,
                                             chain: chain,
                                             color: first.color))
    }

    /// Bigger clusters are worth more per cell, and each link of a chain adds
    /// a flat share on top. Both curves are gentle enough that a steady player
    /// stays competitive with a lucky one.
    func value(ofClusterSized count: Int) -> Int {
        let extra = max(0, count - balance.minimumCluster)
        let sizeBonus = 1 + balance.sizeBonusPerCell * Double(extra)
        let chainBonus = 1 + balance.chainBonusPerLink * Double(chain - 1)
        let raw = Double(balance.cellValue) * Double(count) * sizeBonus * chainBonus
        return Int(raw.rounded())
    }

    private func advanceChain() {
        let now = comb.frameCount
        if now - lastClearFrame < chainWindow {
            chain += 1
            // Each link gives you a little less time than the last.
            chainWindow = max(balance.minimumChainWindowFrames,
                              chainWindow * balance.chainWindowDecay)
        } else {
            chain = 1
            chainWindow = balance.chainWindowFrames
        }
        lastClearFrame = now
    }

    private func chainLabel(_ chain: Int) -> String {
        String(format: NSLocalizedString("hud.chainLabel", comment: ""), chain)
    }

    private func centroid(of cells: [Cell]) -> (x: Double, y: Double) {
        guard !cells.isEmpty else { return (0, 0) }
        var x = 0.0
        var y = 0.0
        for cell in cells {
            let radians = cell.angle * .pi / 180
            let reach = cell.distance + balance.cellDepth / 2
            x += sin(radians) * reach
            y -= cos(radians) * reach
        }
        return (x / Double(cells.count), y / Double(cells.count))
    }

    private func closeGaps(dt: Double) {
        for face in comb.stacks.indices {
            for index in comb.stacks[face].indices {
                comb.closeGap(face: face, index: index, dt: dt)
            }
        }
    }

    private func updateChainWindow() {
        let since = comb.frameCount - lastClearFrame
        if since < chainWindow {
            chainProgress = max(0, 1 - since / chainWindow)
        } else if chainProgress > 0 {
            chainProgress = 0
            chain = 1
            chainWindow = balance.chainWindowFrames
            pendingEvents.append(.chainLapsed)
        }
    }

    // MARK: Winning and losing

    private func checkObjective() {
        if comb.hasOverflowed {
            fail(.overflowed)
            return
        }

        if let limit = level.objective.timeLimit, elapsed >= limit {
            switch level.objective {
            case .survive:
                finish()
            case .scoreWithinTime(let target, _):
                if score >= target {
                    finish()
                } else {
                    fail(.outOfTime)
                }
            default:
                break
            }
            return
        }

        switch level.objective {
        case .reachScore(let target) where score >= target:
            finish()
        case .clearCells(let target) where cellsCleared >= target:
            finish()
        default:
            break
        }
    }

    private func finish() {
        guard phase == .playing else { return }
        phase = .cleared
        pendingEvents.append(.levelCleared)
    }

    private func fail(_ reason: FailureReason) {
        guard phase == .playing else { return }
        phase = .failed
        failureReason = reason
        pendingEvents.append(.runFailed(reason: reason, score: score))
    }

    // MARK: Events

    /// Removes and returns everything queued since the last call.
    public func drainEvents() -> [GameEvent] {
        let events = pendingEvents
        pendingEvents.removeAll()
        return events
    }

    // MARK: Reporting

    /// 0...1 progress towards the objective, or `nil` for endless.
    public var objectiveProgress: Double? {
        switch level.objective {
        case .endless:
            return nil
        case .reachScore(let target), .scoreWithinTime(let target, _):
            return min(1, Double(score) / Double(max(1, target)))
        case .clearCells(let target):
            return min(1, Double(cellsCleared) / Double(max(1, target)))
        case .survive(let seconds):
            return min(1, elapsed / max(1, seconds))
        }
    }

    /// Seconds left, for objectives with a clock.
    public var timeRemaining: Double? {
        guard let limit = level.objective.timeLimit else { return nil }
        return max(0, limit - elapsed)
    }

    /// How far along the difficulty ramp the run is, 0...1.
    public var intensity: Double { swarm.intensity }
}
