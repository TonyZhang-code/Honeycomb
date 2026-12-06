import SwiftUI

/// The playfield: the comb, the cells, and the taps that turn it.
struct CombView: View {
    @ObservedObject var controller: GameController

    var body: some View {
        GeometryReader { proxy in
            // Any change the controller publishes — once per frame — re-runs
            // this body, which is what keeps the canvas in step with the loop.
            let _ = controller.renderTick
            Canvas(opaque: true, rendersAsynchronously: false) { context, size in
                var context = context
                let geometry = CombGeometry(size: size, balance: controller.engine.balance)
                let renderer = CombRenderer(theme: controller.theme,
                                            geometry: geometry,
                                            effects: controller.effects,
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
            turnTarget(.left, label: "control.turnLeft")
            turnTarget(.right, label: "control.turnRight")
        }
        .frame(width: size.width, height: size.height)
    }

    private func turnTarget(_ side: Effects.Side, label: String) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .accessibilityLabel(Text(LocalizedStringKey(label)))
            .accessibilityAddTraits(.isButton)
            .onTapGesture { controller.tap(side) }
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { value in
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        controller.tap(value.translation.width < 0 ? .left : .right)
                    }
            )
    }
}

/// The menu's backdrop: the real renderer drawing a board that turns itself
/// on every downbeat, so the first thing a player sees is the game keeping
/// time with the music.
struct AttractBoard: View {
    /// Where the comb's centre sits, as a fraction of the view.
    var centre = UnitPoint(x: 0.5, y: 0.46)
    /// The rim's radius as a fraction of the view's width. Past 0.5 the comb
    /// runs off the edge.
    var reach: CGFloat = 0.42

    @StateObject private var controller = GameController(level: LevelCatalog.showcase, attract: true)

    var body: some View {
        GeometryReader { _ in
            let _ = controller.renderTick
            Canvas(opaque: true, rendersAsynchronously: false) { context, size in
                var context = context
                // The geometry fits the rim inside `fill` of a square, so size
                // the square to give the rim the radius asked for.
                let side = size.width * reach * 2 / CombGeometry.fill
                let fit = CGRect(x: size.width * centre.x - side / 2,
                                 y: size.height * centre.y - side / 2,
                                 width: side, height: side)
                let geometry = CombGeometry(size: size, balance: controller.engine.balance, fitting: fit)
                CombRenderer(theme: controller.theme, geometry: geometry, effects: controller.effects)
                    .draw(controller.engine, into: &context)
            }
        }
        .onAppear { controller.startAttract() }
        .onDisappear { controller.leave() }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
