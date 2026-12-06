import SwiftUI

/// The playfield: the hexagon, the blocks, and the taps that rotate them.
struct GameBoardView: View {
    @ObservedObject var controller: GameController

    var body: some View {
        GeometryReader { proxy in
            let geometry = BoardGeometry(size: proxy.size,
                                         tunables: controller.engine.tunables)
            // Any change the controller publishes — once per frame — re-runs
            // this body, which is what keeps the canvas in step with the loop.
            let _ = controller.renderTick
            Canvas(opaque: false, rendersAsynchronously: false) { context, _ in
                var context = context
                let renderer = BoardRenderer(theme: controller.theme,
                                             geometry: geometry,
                                             dimmed: controller.engine.phase == .ready)
                renderer.draw(controller.engine, into: &context)
            }
            .contentShape(Rectangle())
            .overlay(rotationControls(size: proxy.size))
        }
        .background(controller.theme.background)
    }

    /// Two invisible halves: tap or swipe on either side to spin the hexagon.
    private func rotationControls(size: CGSize) -> some View {
        HStack(spacing: 0) {
            rotationTarget(steps: 1, label: "control.rotateLeft")
            rotationTarget(steps: -1, label: "control.rotateRight")
        }
        .frame(width: size.width, height: size.height)
    }

    private func rotationTarget(steps: Int, label: String) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .accessibilityLabel(Text(LocalizedStringKey(label)))
            .accessibilityAddTraits(.isButton)
            .onTapGesture { controller.rotate(by: steps) }
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { value in
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        controller.rotate(by: value.translation.width < 0 ? 1 : -1)
                    }
            )
    }
}
