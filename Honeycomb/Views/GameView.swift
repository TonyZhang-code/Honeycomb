import SwiftUI

/// A single play session: board, HUD and the screens that sit on top of
/// them. Clearing a stage can move straight on to the next one without
/// leaving the board.
struct GameView: View {
    /// The stages in order, so a cleared one knows what comes after it.
    let campaign: [LevelDefinition]

    @State private var level: LevelDefinition
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller: GameController
    @State private var showingPauseMenu = false

    init(level: LevelDefinition, campaign: [LevelDefinition] = LevelCatalog.all()) {
        self.campaign = campaign
        _level = State(initialValue: level)
        _controller = StateObject(wrappedValue: GameController(level: level))
    }

    var body: some View {
        ZStack {
            controller.theme.background.ignoresSafeArea()
            CombView(controller: controller)
                .ignoresSafeArea()
            HUDView(controller: controller) {
                controller.pause()
                showingPauseMenu = true
            }
            // The overlays carry their own score and clock; the HUD steps
            // out of the way rather than peeking out from under them.
            .opacity(hudVisible ? 1 : 0)
            .animation(.easeOut(duration: 0.15), value: hudVisible)
            .allowsHitTesting(hudVisible)

            switch controller.engine.phase {
            case .failed:
                ResultOverlay(kind: .failed(controller.engine.failureReason ?? .overflowed),
                              stage: stageLabel,
                              score: controller.engine.score,
                              elapsed: controller.engine.elapsed,
                              previousBest: controller.bestBeforeRun,
                              theme: controller.theme,
                              onNext: nil,
                              onRetry: { controller.restart() },
                              onExit: { leave() })
            case .cleared:
                ResultOverlay(kind: .cleared,
                              stage: stageLabel,
                              score: controller.engine.score,
                              elapsed: controller.engine.elapsed,
                              previousBest: controller.bestBeforeRun,
                              theme: controller.theme,
                              onNext: nextLevel.map { next in { advance(to: next) } },
                              onRetry: { controller.restart() },
                              onExit: { leave() })
            default:
                if showingPauseMenu {
                    PauseOverlay(theme: controller.theme,
                                 stage: stageLabel,
                                 elapsed: controller.engine.elapsed,
                                 objective: level.objective == .endless ? "" : level.objective.summary,
                                 onResume: {
                                     showingPauseMenu = false
                                     controller.resume()
                                 },
                                 onRestart: {
                                     showingPauseMenu = false
                                     controller.restart()
                                 },
                                 onExit: { leave() })
                }
            }
        }
        .statusBarHidden()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { controller.startNewRun(level: level) }
        .onDisappear { controller.leave() }
        .navigationBarBackButtonHidden(true)
    }

    private var hudVisible: Bool {
        switch controller.engine.phase {
        case .failed, .cleared: return false
        default:                return !showingPauseMenu
        }
    }

    private var stageIndex: Int? {
        campaign.firstIndex { $0.id == level.id }
    }

    /// The stage after this one, if this is a campaign stage with a next.
    private var nextLevel: LevelDefinition? {
        guard let index = stageIndex, index + 1 < campaign.count else { return nil }
        return campaign[index + 1]
    }

    /// "第 2 关 · 双色花粉" for a stage, the mode's name for endless.
    private var stageLabel: String {
        guard let index = stageIndex else { return level.name }
        return String(format: NSLocalizedString("stage.label", comment: ""), index + 1, level.name)
    }

    private func advance(to next: LevelDefinition) {
        showingPauseMenu = false
        level = next
        controller.startNewRun(level: next)
    }

    private func leave() {
        controller.leave()
        dismiss()
    }
}
