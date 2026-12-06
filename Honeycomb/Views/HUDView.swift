import SwiftUI

/// Score, combo and objective readout drawn over the board.
struct HUDView: View {
    @ObservedObject var controller: GameController
    let onPause: () -> Void

    private var engine: GameEngine { controller.engine }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                scoreBlock
                Spacer()
                Button(action: onPause) {
                    Image(systemName: "pause.fill")
                        .font(.title3.weight(.bold))
                        .padding(10)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel(Text("control.pause"))
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            Spacer()

            objectiveBlock
                .padding(.bottom, 18)
        }
        .foregroundStyle(controller.theme.scoreText)
    }

    private var scoreBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(engine.score)")
                .font(.system(size: 44, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
            if engine.comboMultiplier > 1 {
                Text(String(format: NSLocalizedString("hud.combo", comment: ""),
                            engine.comboMultiplier))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(controller.theme.color(for: engine.lastClearedColor))
            }
        }
    }

    @ViewBuilder
    private var objectiveBlock: some View {
        VStack(spacing: 6) {
            if engine.level.objective != .endless {
                Text(engine.level.objective.summary)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(controller.theme.hintText)
            }
            if let remaining = engine.timeRemaining {
                Text(timeString(remaining))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
            }
            if let progress = engine.objectiveProgress {
                ProgressView(value: progress)
                    .tint(controller.theme.color(for: engine.lastClearedColor))
                    .frame(maxWidth: 220)
            }
        }
    }

    private func timeString(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
