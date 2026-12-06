import Combine
import SwiftUI
#if DEBUG
import os
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Owns the engine, drives it from the display refresh, and turns engine
/// events into sound, haptics and effects.
///
/// This is the only type that knows about both the simulation and the
/// platform, which is what keeps `GameEngine` testable and the views
/// declarative.
@MainActor
public final class GameController: ObservableObject {

    public let engine: GameEngine
    public let effects = Effects()
    /// The menu's self-playing board: turns on the beat, makes no sound and
    /// records nothing.
    public let isAttract: Bool
    @Published public private(set) var theme: Theme
    /// Bumped once per rendered frame so the canvas redraws.
    @Published public private(set) var renderTick: UInt64 = 0
    /// Points won in the last few moments, for the HUD to throw upward.
    @Published public private(set) var scorePops: [ScorePop] = []
    /// Bumped on every gain, so the HUD can kick the digits off it.
    @Published public private(set) var scoreKick: UInt64 = 0
    /// This stage's best score from before the run, so the results screen
    /// can tell a new best from an old one after the result is recorded.
    public private(set) var bestBeforeRun = 0
    /// The timestamp of the frame being drawn, so age-based effects in SwiftUI
    /// move with the same clock as the canvas.
    public private(set) var frameTime: CFTimeInterval = 0

    /// One award of points, on its way up the screen.
    public struct ScorePop: Identifiable, Equatable {
        public let id = UUID()
        public var amount: Int
        public var chain: Int
        public var born: CFTimeInterval

        /// 0 at birth, 1 when it should be gone.
        public func progress(at now: CFTimeInterval) -> Double {
            min(1, max(0, (now - born) / ScorePop.life))
        }

        public static let life: Double = 1.05
    }

    private let progress: ProgressStore
    private let audio: AudioManager
    private let haptics: HapticsManager

    #if canImport(UIKit)
    private var displayLink: CADisplayLink?
    private var displayLinkProxy: DisplayLinkProxy?
    #endif
    private var lastTimestamp: CFTimeInterval?
    private var hasRecordedResult = false
    private var lastScore = 0
    private var lastAttractBar = -1
    private var attractStep = 0
    #if DEBUG
    private var frameStats = FrameStats()
    #endif

    public init(level: LevelDefinition = LevelCatalog.endless,
                progress: ProgressStore? = nil,
                audio: AudioManager? = nil,
                haptics: HapticsManager? = nil,
                attract: Bool = false) {
        self.engine = GameEngine(level: level)
        self.theme = Theme.named(level.themeName)
        self.progress = progress ?? .shared
        self.audio = audio ?? .shared
        self.haptics = haptics ?? .shared
        self.isAttract = attract
    }

    // MARK: Session control

    public func startNewRun(level: LevelDefinition) {
        engine.load(level: level)
        theme = Theme.named(level.themeName)
        beginRun()
    }

    public func restart() {
        engine.restart()
        beginRun()
    }

    /// Starts the menu's self-playing board.
    public func startAttract() {
        engine.start()
        startLoop()
    }

    private func beginRun() {
        effects.reset()
        hasRecordedResult = false
        lastScore = 0
        scorePops.removeAll()
        bestBeforeRun = progress.bestScore(forLevel: engine.level.id)
        startLoop()
        if !isAttract { audio.startRun() }
    }

    /// The loop keeps running while paused, so the board goes on breathing
    /// to the music under the pause menu; only the simulation stops.
    public func pause() {
        engine.pause()
    }

    public func resume() {
        engine.resume()
    }

    public func leave() {
        stopLoop()
        engine.pause()
        if !isAttract { audio.setMood(.menu) }
    }

    // MARK: Input

    /// A tap on one half of the screen. The tapped side lights up at once,
    /// and the turn's sound plays in the same frame as the touch.
    public func tap(_ side: Effects.Side) {
        guard engine.phase == .playing else { return }
        effects.tap(side)
        engine.turn(by: side == .left ? 1 : -1)
        handle(events: engine.drainEvents())
    }

    public func turn(by steps: Int) {
        tap(steps > 0 ? .left : .right)
    }

    // MARK: Loop

    private func startLoop() {
        audio.prepare()
        haptics.prepare()
        #if canImport(UIKit)
        guard displayLink == nil else { return }
        let proxy = DisplayLinkProxy { [weak self] timestamp in
            self?.tick(timestamp: timestamp)
        }
        let link = CADisplayLink(target: proxy,
                                 selector: #selector(DisplayLinkProxy.handle(_:)))
        link.add(to: .main, forMode: .common)
        displayLinkProxy = proxy
        displayLink = link
        lastTimestamp = nil
        #endif
    }

    private func stopLoop() {
        #if canImport(UIKit)
        displayLink?.invalidate()
        displayLink = nil
        displayLinkProxy = nil
        #endif
        lastTimestamp = nil
    }

    /// Exposed for tests and for hosts without a display link.
    public func tick(timestamp: CFTimeInterval) {
        defer { lastTimestamp = timestamp }
        guard let previous = lastTimestamp else { return }
        let delta = timestamp - previous
        guard delta > 0 else { return }

        // The display link's timestamp is when this frame will be shown, so
        // reading the beat at it lines the picture up with what is heard.
        effects.beat = audio.beatPosition(at: timestamp)
        if isAttract { driveAttract() }

        frameTime = timestamp
        engine.advance(bySeconds: delta)
        handle(events: engine.drainEvents())
        if !isAttract { trackScore(at: timestamp) }
        effects.sync(with: engine)
        effects.advance(seconds: min(delta, 0.1))
        if !isAttract { updateMood() }
        renderTick &+= 1
        #if DEBUG
        if !isAttract { frameStats.record(delta) }
        #endif
    }

    /// Watches the score rather than the clear events, so every point the
    /// engine awards — whatever awarded it — gets thrown up the screen.
    private func trackScore(at now: CFTimeInterval) {
        if engine.score > lastScore {
            let gain = engine.score - lastScore
            lastScore = engine.score
            scorePops.append(ScorePop(amount: gain, chain: engine.chain, born: now))
            if scorePops.count > 7 { scorePops.removeFirst(scorePops.count - 7) }
            scoreKick &+= 1
        } else if engine.score < lastScore {
            lastScore = engine.score
        }
        scorePops.removeAll { now - $0.born > ScorePop.life }
    }

    /// On the menu, the comb turns once a bar, on the downbeat.
    private func driveAttract() {
        let bar = effects.beat.bar
        guard bar != lastAttractBar else { return }
        lastAttractBar = bar
        let pattern = [1, 1, -1, 1, -1, -1]
        engine.turn(by: pattern[attractStep % pattern.count])
        attractStep += 1
    }

    private func updateMood() {
        switch engine.phase {
        case .playing:
            let intensity = (engine.intensity * 20).rounded() / 20
            audio.setMood(.playing(intensity: intensity,
                                   chainActive: engine.chain > 1 && engine.chainProgress > 0,
                                   danger: effects.danger > 0.6))
        case .paused:
            audio.setMood(.paused)
        case .failed, .cleared:
            audio.setMood(.ended)
        case .ready:
            audio.setMood(.menu)
        }
    }

    // MARK: Events

    private func handle(events: [GameEvent]) {
        for event in events {
            effects.handle(event, engine: engine)
            guard !isAttract else { continue }
            switch event {
            case .cellLanded:
                audio.play(.land, volume: 0.7)
                haptics.cellLanded()
            case let .clusterCleared(count, chain, colour):
                audio.playClear(chain: chain, count: count, pan: pan(forClearOf: colour))
                haptics.cleared(chain: chain)
            case .turned(let steps):
                audio.playTurn(steps: steps)
                haptics.turned()
            case .chainLapsed:
                audio.play(.lapse, volume: 0.7)
            case .levelCleared:
                audio.endRun(cleared: true)
                haptics.levelCleared()
                record(cleared: true)
            case .runFailed:
                audio.endRun(cleared: false)
                haptics.overflowed()
                record(cleared: false)
            }
        }
    }

    /// Pans a clear towards where it happened on screen.
    private func pan(forClearOf colour: CellColor) -> Float {
        guard let label = engine.floatingTexts.last(where: { $0.color == colour }) else { return 0 }
        let reach = max(1, engine.balance.rimRadius)
        return Float(max(-1, min(1, label.x / reach)) * 0.6)
    }

    private func record(cleared: Bool) {
        guard !hasRecordedResult else { return }
        hasRecordedResult = true
        progress.record(score: engine.score,
                        forLevel: engine.level.id,
                        cleared: cleared,
                        seconds: engine.elapsed)
    }
}

#if DEBUG
/// Logs frame pacing every few seconds in debug builds, so a heavy effect
/// shows up as numbers rather than a feeling. Read it with
/// `log stream --predicate 'subsystem == "honeycomb"'`.
private struct FrameStats {
    private let log = Logger(subsystem: "honeycomb", category: "frames")
    private var count = 0
    private var total = 0.0
    private var worst = 0.0
    private var slow = 0

    mutating func record(_ delta: Double) {
        count += 1
        total += delta
        worst = max(worst, delta)
        if delta > 1.5 / 60 { slow += 1 }
        guard total >= 3 else { return }
        let fps = Double(count) / total
        let worstMs = worst * 1000
        let slowFrames = slow
        let frames = count
        log.info("fps \(fps, format: .fixed(precision: 1)) worst \(worstMs, format: .fixed(precision: 1))ms slow \(slowFrames)/\(frames)")
        count = 0; total = 0; worst = 0; slow = 0
    }
}
#endif

#if canImport(UIKit)
/// `CADisplayLink` needs an `NSObject` target; this keeps that out of the
/// controller.
private final class DisplayLinkProxy: NSObject {
    private let callback: (CFTimeInterval) -> Void

    init(callback: @escaping (CFTimeInterval) -> Void) {
        self.callback = callback
    }

    @objc func handle(_ link: CADisplayLink) {
        callback(link.targetTimestamp)
    }
}
#endif
