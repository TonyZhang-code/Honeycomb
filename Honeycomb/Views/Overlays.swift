import SwiftUI

/// Shown when the player taps pause.
struct PauseOverlay: View {
    let theme: Theme
    let onResume: () -> Void
    let onRestart: () -> Void
    let onExit: () -> Void

    var body: some View {
        OverlayCard(theme: theme) {
            Text("pause.title")
                .font(.largeTitle.weight(.heavy))
            VStack(spacing: 12) {
                OverlayButton(titleKey: "pause.resume", theme: theme, prominent: true, action: onResume)
                OverlayButton(titleKey: "pause.restart", theme: theme, action: onRestart)
                OverlayButton(titleKey: "pause.quit", theme: theme, action: onExit)
            }
        }
    }
}

/// Shown on win or loss.
struct ResultOverlay: View {
    enum Kind: Equatable { case cleared, failed(FailureReason) }

    let kind: Kind
    let score: Int
    let theme: Theme
    let onRetry: () -> Void
    let onExit: () -> Void

    private var headline: LocalizedStringKey {
        switch kind {
        case .cleared:                return "result.cleared"
        case .failed(.overflowed):    return "result.overflowed"
        case .failed(.outOfTime):     return "result.outOfTime"
        }
    }

    var body: some View {
        OverlayCard(theme: theme) {
            Text(headline)
                .font(.largeTitle.weight(.heavy))
                .multilineTextAlignment(.center)
            VStack(spacing: 4) {
                Text("result.score")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.secondaryText)
                Text("\(score)")
                    .font(.system(size: 52, weight: .heavy, design: .rounded))
                    .monospacedDigit()
            }
            VStack(spacing: 12) {
                OverlayButton(titleKey: "result.retry", theme: theme, prominent: true, action: onRetry)
                OverlayButton(titleKey: "result.menu", theme: theme, action: onExit)
            }
        }
    }
}

/// Shared chrome so every overlay looks the same.
struct OverlayCard<Content: View>: View {
    let theme: Theme
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            theme.background.opacity(0.92).ignoresSafeArea()
            VStack(spacing: 24) {
                content
            }
            .padding(32)
            .frame(maxWidth: 380)
            .foregroundStyle(theme.primaryText)
        }
        .transition(.opacity)
    }
}

struct OverlayButton: View {
    let titleKey: LocalizedStringKey
    let theme: Theme
    var prominent: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(titleKey)
                .font(.headline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(prominent ? theme.hub : theme.hub.opacity(0.12))
                )
                .foregroundStyle(prominent ? theme.background : theme.primaryText)
        }
        .buttonStyle(.plain)
    }
}
