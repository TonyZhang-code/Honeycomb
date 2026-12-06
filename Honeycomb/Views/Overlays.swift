import SwiftUI

/// Shown when the player taps pause.
struct PauseOverlay: View {
    let theme: Theme
    let stage: String
    let elapsed: Double
    let objective: String
    let onResume: () -> Void
    let onRestart: () -> Void
    let onExit: () -> Void

    var body: some View {
        OverlayScreen(theme: theme) {
            VStack(alignment: .leading, spacing: 0) {
                Kicker(verbatim: stage, colour: theme.accent.color, size: 14)
                Text(verbatim: "PAUSE")
                    .font(.display(96))
                    .foregroundStyle(theme.primaryText)
                    .padding(.top, -6)
                if !objective.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Kicker("pause.objective", colour: theme.secondaryText, size: 12)
                        Text(verbatim: objective)
                            .font(.system(size: 22, weight: .black))
                            .foregroundStyle(theme.primaryText)
                    }
                    .padding(.top, 18)
                }
                StatBlock(label: "hud.time", value: clockString(elapsed), theme: theme, size: 34)
                    .padding(.top, 14)
            }
        } actions: {
            GameButton(title: "pause.resume", icon: "play.fill", kind: .primary, sound: .ui,
                       theme: theme, action: onResume)
            GameButton(title: "pause.restart", icon: "arrow.counterclockwise", kind: .secondary,
                       sound: .enter, theme: theme, action: onRestart)
            GameButton(title: "pause.quit", icon: "house.fill", kind: .quiet, theme: theme, action: onExit)
        }
    }
}

/// Shown on win or loss, the way a rhythm game ends a song: the verdict
/// stamped across the screen, the score counted up, the record beside it,
/// and the next thing to do in the house colour.
struct ResultOverlay: View {
    enum Kind: Equatable { case cleared, failed(FailureReason) }

    let kind: Kind
    let stage: String
    let score: Int
    let elapsed: Double
    /// The best score before this run, so the screen can call a new one.
    let previousBest: Int
    let theme: Theme
    /// Present when there is a stage after this one to move on to.
    let onNext: (() -> Void)?
    let onRetry: () -> Void
    let onExit: () -> Void

    @State private var stamped = false
    @State private var shown = false
    @State private var counted = 0
    @State private var countDone = false

    private var isNewBest: Bool { score > previousBest && score > 0 }

    private var headline: LocalizedStringKey {
        switch kind {
        case .cleared:                return onNext == nil ? "result.finalStage" : "result.cleared"
        case .failed(.overflowed):    return "result.overflowed"
        case .failed(.outOfTime):     return "result.outOfTime"
        }
    }

    private var stamp: String {
        switch kind {
        case .cleared:  return onNext == nil ? "ALL CLEAR" : "CLEAR"
        case .failed:   return "FAILED"
        }
    }

    private var stampColour: Color {
        kind == .cleared ? theme.accent.color : theme.danger.color
    }

    var body: some View {
        OverlayScreen(theme: theme) {
            VStack(alignment: .leading, spacing: 0) {
                Kicker(verbatim: stage, colour: theme.secondaryText, size: 14)
                Text(verbatim: stamp)
                    .font(.display(stamp.count > 6 ? 76 : 100))
                    .foregroundStyle(stampColour)
                    .shadow(color: .black.opacity(0.9), radius: 0, x: 4, y: 4)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .rotationEffect(.degrees(-4), anchor: .leading)
                    .scaleEffect(stamped ? 1 : 1.9, anchor: .leading)
                    .opacity(stamped ? 1 : 0)
                    .padding(.top, -4)
                Text(headline)
                    .font(.system(size: 22, weight: .black))
                    .foregroundStyle(theme.primaryText)
                    .opacity(shown ? 1 : 0)

                VStack(alignment: .leading, spacing: 0) {
                    Kicker("result.score", colour: theme.secondaryText, size: 12)
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(verbatim: "\(counted)")
                            .font(.display(78))
                            .foregroundStyle(theme.primaryText)
                            .contentTransition(.numericText(value: Double(counted)))
                        if isNewBest && countDone {
                            Tag(verbatim: "NEW BEST", fill: theme.accent.color, ink: theme.ground.color)
                                .transition(.scale(scale: 2, anchor: .leading).combined(with: .opacity))
                        }
                    }
                }
                .padding(.top, 22)

                HStack(spacing: 34) {
                    StatBlock(label: "hud.time", value: clockString(elapsed), theme: theme)
                    StatBlock(label: "levels.best", value: "\(max(previousBest, score))", theme: theme)
                }
                .padding(.top, 10)
            }
            .opacity(shown || stamped ? 1 : 0)
        } actions: {
            Group {
                if let onNext {
                    GameButton(title: "result.next", icon: "forward.fill", kind: .primary,
                               sound: .enter, theme: theme, action: onNext)
                    GameButton(title: "result.retry", icon: "arrow.counterclockwise", kind: .secondary,
                               sound: .enter, theme: theme, action: onRetry)
                } else {
                    GameButton(title: "result.retry", icon: "arrow.counterclockwise", kind: .primary,
                               sound: .enter, theme: theme, action: onRetry)
                }
                GameButton(title: "result.menu", icon: "house.fill", kind: .quiet, theme: theme, action: onExit)
            }
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 24)
        }
        .task { await present() }
    }

    /// Lets the board's own flash land, slams the verdict in, then counts the
    /// score up with a tick per step — the beat of a results screen.
    private func present() async {
        // The stamp's swell runs ahead of its hit, so it starts early and the
        // hit lands on the frame the verdict slams in.
        let lead = Int(SoundDesign.stampLead * 1000)
        try? await Task.sleep(for: .milliseconds(380 - lead))
        AudioManager.shared.play(.stamp(cleared: kind == .cleared))
        try? await Task.sleep(for: .milliseconds(lead))
        withAnimation(.spring(response: 0.22, dampingFraction: 0.62)) { stamped = true }
        try? await Task.sleep(for: .milliseconds(220))
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { shown = true }

        let steps = score > 0 ? min(24, max(6, score / 20)) : 0
        for step in 0..<steps {
            try? await Task.sleep(for: .milliseconds(34))
            let value = Int((Double(score) * pow(Double(step + 1) / Double(steps), 0.7)).rounded())
            withAnimation(.snappy(duration: 0.08)) { counted = value }
            let rung = step * SoundDesign.tickRungs / max(1, steps)
            AudioManager.shared.play(.tick(rung: rung), volume: 0.6 + 0.4 * Float(step) / Float(max(1, steps)))
        }
        counted = score
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { countDone = true }
        if isNewBest { AudioManager.shared.play(.best) }
    }
}

/// Shared chrome for the pause and result screens: the board stays visible
/// under a flat dim, a slanted band of the house colour cuts across behind
/// the type, and the actions sit at the bottom where the thumb is.
struct OverlayScreen<Content: View, Actions: View>: View {
    let theme: Theme
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    var body: some View {
        ZStack(alignment: .topLeading) {
            theme.background.opacity(0.9)
                .ignoresSafeArea()
            GeometryReader { proxy in
                Slant(lean: 60)
                    .fill(theme.panel.color)
                    .frame(width: proxy.size.width * 1.3, height: 250)
                    .rotationEffect(.degrees(-8))
                    .offset(x: -proxy.size.width * 0.15, y: proxy.size.height * 0.16)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 40)
                content
                Spacer(minLength: 28)
                VStack(spacing: 14) {
                    actions
                }
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 24)
            .frame(maxWidth: 520)
        }
        .transition(.opacity)
    }
}
