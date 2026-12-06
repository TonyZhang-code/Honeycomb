import SwiftUI

/// A single play session: board, HUD and the overlays that sit on top of them.
struct GameView: View {
    let level: LevelDefinition
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller: GameController
    @State private var showingPauseMenu = false

    init(level: LevelDefinition) {
        self.level = level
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

            if controller.engine.phase == .failed {
                ResultOverlay(kind: .failed(controller.engine.failureReason ?? .overflowed),
                              score: controller.engine.score,
                              theme: controller.theme,
                              onRetry: { controller.restart() },
                              onExit: { leave() })
            } else if controller.engine.phase == .cleared {
                ResultOverlay(kind: .cleared,
                              score: controller.engine.score,
                              theme: controller.theme,
                              onRetry: { controller.restart() },
                              onExit: { leave() })
            } else if showingPauseMenu {
                PauseOverlay(theme: controller.theme,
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
        .statusBarHidden()
        .onAppear { controller.startNewRun(level: level) }
        .onDisappear { controller.leave() }
        .hidesNavigationBackButton()
    }

    private func leave() {
        controller.leave()
        dismiss()
    }
}

private extension View {
    /// Hides the back button without tripping over platform differences.
    func hidesNavigationBackButton() -> some View {
        #if os(iOS)
        return self.navigationBarBackButtonHidden(true)
        #else
        return self
        #endif
    }
}
