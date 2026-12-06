import Combine
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Owns the engine, drives it from the display refresh, and turns engine
/// events into sound and haptics.
///
/// This is the only type that knows about both the simulation and the
/// platform, which is what keeps `GameEngine` testable and the views
/// declarative.
@MainActor
public final class GameController: ObservableObject {

    public let engine: GameEngine
    @Published public private(set) var theme: Theme
    /// Bumped once per rendered frame so the canvas redraws.
    @Published public private(set) var renderTick: UInt64 = 0

    private let progress: ProgressStore
    private let audio: AudioManager
    private let haptics: HapticsManager

    #if canImport(UIKit)
    private var displayLink: CADisplayLink?
    private var displayLinkProxy: DisplayLinkProxy?
    #endif
    private var lastTimestamp: CFTimeInterval?
    private var hasRecordedResult = false

    public init(level: LevelDefinition = LevelCatalog.endless,
                progress: ProgressStore? = nil,
                audio: AudioManager? = nil,
                haptics: HapticsManager? = nil) {
        self.engine = GameEngine(level: level)
        self.theme = Theme.named(level.themeName)
        self.progress = progress ?? .shared
        self.audio = audio ?? .shared
        self.haptics = haptics ?? .shared
    }

    // MARK: Session control

    public func startNewRun(level: LevelDefinition) {
        engine.load(level: level)
        theme = Theme.named(level.themeName)
        hasRecordedResult = false
        startLoop()
    }

    public func restart() {
        engine.restart()
        hasRecordedResult = false
        startLoop()
    }

    public func pause() {
        engine.pause()
        stopLoop()
    }

    public func resume() {
        engine.resume()
        startLoop()
    }

    public func leave() {
        stopLoop()
        engine.pause()
    }

    // MARK: Input

    public func turn(by steps: Int) {
        engine.turn(by: steps)
    }

    // MARK: Loop

    private func startLoop() {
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
        audio.prepare()
        haptics.prepare()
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

        engine.advance(bySeconds: delta)
        handle(events: engine.drainEvents())
        renderTick &+= 1

        if engine.phase == .failed || engine.phase == .cleared {
            stopLoop()
        }
    }

    // MARK: Events

    private func handle(events: [GameEvent]) {
        for event in events {
            switch event {
            case .cellLanded:
                audio.play(.land, volume: 0.6)
                haptics.cellLanded()
            case .clusterCleared(_, let chain, _):
                audio.play(chain > 1 ? .chain : .clear)
                haptics.cleared(chain: chain)
            case .turned:
                audio.play(.turn, volume: 0.4)
                haptics.turned()
            case .chainLapsed:
                break
            case .levelCleared:
                audio.play(.levelCleared)
                haptics.levelCleared()
                record(cleared: true)
            case .runFailed:
                audio.play(.overflow)
                haptics.overflowed()
                record(cleared: false)
            }
        }
    }

    private func record(cleared: Bool) {
        guard !hasRecordedResult else { return }
        hasRecordedResult = true
        progress.record(score: engine.score,
                        forLevel: engine.level.id,
                        cleared: cleared)
    }
}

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
