import SwiftUI

/// Score, run clock, chain and stage progress, drawn over the board.
///
/// The score is the loudest thing on the screen: every award snaps the
/// digits up and flashes them in the house colour for a few frames, and the
/// points themselves are thrown up the page as their own hit number. The
/// clock runs from the first frame of the run so a stage can be compared
/// against itself. Stage progress runs along the top like a song's progress
/// bar.
struct HUDView: View {
    @ObservedObject var controller: GameController
    let onPause: () -> Void

    private var engine: GameEngine { controller.engine }
    private var theme: Theme { controller.theme }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                scoreBlock
                Spacer(minLength: 0)
                clockBlock
                IconButton(symbol: "pause.fill", label: "control.pause", theme: theme, size: 42, action: onPause)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)

            if let progress = engine.objectiveProgress {
                SegmentBar(value: progress, segments: 30,
                           colour: theme.accent.color,
                           empty: theme.line.opacity(0.55),
                           height: 6)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
            }
            Spacer()
        }
    }

    // MARK: Score

    private var scoreBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Kicker("hud.score", colour: theme.secondaryText, size: 12)
            ZStack(alignment: .bottomLeading) {
                digits
                ForEach(controller.scorePops) { pop in
                    popLabel(pop)
                }
            }
            if engine.chain > 1 {
                chainBadge
                    .padding(.top, 2)
                    .transition(.scale(scale: 1.7, anchor: .leading).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.22, dampingFraction: 0.55), value: engine.chain > 1)
    }

    private var digits: some View {
        Text(verbatim: "\(engine.score)")
            .font(.display(58))
            .contentTransition(.numericText(value: Double(engine.score)))
            // A hit marker: the digits jump, flash in the house colour for a
            // few frames, then settle.
            .keyframeAnimator(initialValue: ScoreKick(), trigger: controller.scoreKick) {
                [accent = theme.accent.color, ink = theme.primaryText] content, kick in
                content
                    .foregroundStyle(kick.flash > 0.5 ? accent : ink)
                    .scaleEffect(kick.scale, anchor: .bottomLeading)
                    .offset(y: kick.lift)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    CubicKeyframe(1.24, duration: 0.05)
                    SpringKeyframe(1.0, duration: 0.36, spring: .bouncy)
                }
                KeyframeTrack(\.flash) {
                    LinearKeyframe(1, duration: 0.01)
                    LinearKeyframe(1, duration: 0.11)
                    LinearKeyframe(0, duration: 0.01)
                }
                KeyframeTrack(\.lift) {
                    CubicKeyframe(-7, duration: 0.05)
                    SpringKeyframe(0, duration: 0.3, spring: .snappy)
                }
            }
    }

    private struct ScoreKick {
        var scale = 1.0
        var flash = 0.0
        var lift = 0.0
    }

    /// One award, thrown up and fading. Age comes from the render clock
    /// rather than from a SwiftUI animation, so it moves with the board.
    private func popLabel(_ pop: GameController.ScorePop) -> some View {
        let t = pop.progress(at: controller.frameTime)
        let rise = 58 * (1 - pow(1 - t, 2.4))
        let big = pop.chain > 1 || pop.amount >= 150
        let colour = pop.chain > 1
            ? theme.look(for: engine.lastClearedColor).highlight.color
            : theme.accent.color
        return Text(verbatim: "+\(pop.amount)")
            .font(.display(big ? 34 : 26))
            .foregroundStyle(colour)
            .shadow(color: .black.opacity(0.85), radius: 0, x: 2, y: 2)
            .scaleEffect(1 + 0.45 * pow(1 - t, 6), anchor: .bottomLeading)
            .offset(x: 8 + 14 * t, y: -rise)
            .opacity(t < 0.72 ? 1 : (1 - t) / 0.28)
            .allowsHitTesting(false)
    }

    private var chainBadge: some View {
        let colour = theme.color(for: engine.lastClearedColor)
        return Text(verbatim: String(format: NSLocalizedString("hud.chain", comment: ""), engine.chain))
            .font(.system(size: 17, weight: .black))
            .foregroundStyle(theme.ground.color)
            .padding(.horizontal, 12)
            .padding(.vertical, 3)
            .background(Slant(lean: 7).fill(colour))
            .background(Slant(lean: 7).fill(Color.black.opacity(0.7)).offset(x: 2, y: 3))
    }

    // MARK: Clock

    private var clockBlock: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Kicker("hud.time", colour: theme.secondaryText, size: 12)
            Text(verbatim: clockString(engine.elapsed))
                .font(.figure(30, weight: .heavy))
                .foregroundStyle(theme.primaryText)
            if let remaining = engine.timeRemaining {
                Tag(verbatim: clockString(remaining),
                    fill: remaining < 10 ? theme.danger.color : theme.line.color,
                    ink: remaining < 10 ? theme.ground.color : theme.primaryText)
                    .padding(.top, 2)
            }
        }
    }
}
