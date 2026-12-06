import SwiftUI

/// The playfield: the comb, the cells, and the taps that turn it.
struct CombView: View {
    @ObservedObject var controller: GameController

    var body: some View {
        GeometryReader { proxy in
            let geometry = CombGeometry(size: proxy.size,
                                        balance: controller.engine.balance)
            // Any change the controller publishes — once per frame — re-runs
            // this body, which is what keeps the canvas in step with the loop.
            let _ = controller.renderTick
            Canvas(opaque: false, rendersAsynchronously: false) { context, _ in
                var context = context
                let renderer = CombRenderer(theme: controller.theme,
                                            geometry: geometry,
                                            muted: controller.engine.phase == .ready)
                renderer.draw(controller.engine, into: &context)
            }
            .contentShape(Rectangle())
            .overlay(turnControls(size: proxy.size))
        }
        .background(controller.theme.background)
    }

    /// Two invisible halves: tap or swipe on either side to turn the comb.
    private func turnControls(size: CGSize) -> some View {
        HStack(spacing: 0) {
            turnTarget(steps: 1, label: "control.turnLeft")
            turnTarget(steps: -1, label: "control.turnRight")
        }
        .frame(width: size.width, height: size.height)
    }

    private func turnTarget(steps: Int, label: String) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .accessibilityLabel(Text(LocalizedStringKey(label)))
            .accessibilityAddTraits(.isButton)
            .onTapGesture { controller.turn(by: steps) }
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { value in
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        controller.turn(by: value.translation.width < 0 ? 1 : -1)
                    }
            )
    }
}
