import SwiftUI

/// The campaign: one card per stage, the number set huge the way a rhythm
/// game sets a song's level. Every card wears its own stage's colours, so
/// the list reads as six songs rather than six rows. The stage to play next
/// is lit solid; cleared stages carry their record; locked ones sit back in
/// a dimmed version of the colour waiting for them.
struct LevelSelectView: View {
    let levels: [LevelDefinition]
    let onSelect: (LevelDefinition) -> Void

    @EnvironmentObject private var progress: ProgressStore
    @Environment(\.dismiss) private var dismiss
    private let theme = Theme.hive

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(kicker: Text("menu.levels.kicker"), title: Text("menu.levels"), theme: theme) {
                    dismiss()
                }
                tally
                    .padding(.top, 16)

                VStack(spacing: 16) {
                    ForEach(Array(levels.enumerated()), id: \.element.id) { index, level in
                        StageCard(number: index + 1,
                                  level: level,
                                  state: state(of: level),
                                  best: progress.bestScore(forLevel: level.id),
                                  bestTime: progress.bestTime(forLevel: level.id),
                                  theme: Theme.named(level.themeName)) { onSelect(level) }
                    }
                }
                .padding(.top, 26)

                Text("levels.footer")
                    .font(.label(13, weight: .bold))
                    .foregroundStyle(theme.secondaryText)
                    .padding(.top, 24)
            }
            .padding(.horizontal, 22)
            .padding(.top, 6)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var cleared: Int {
        levels.filter { progress.isCompleted($0.id) }.count
    }

    private var tally: some View {
        HStack(spacing: 14) {
            Text(verbatim: String(format: NSLocalizedString("menu.levels.detail", comment: ""),
                                  cleared, levels.count))
                .font(.label(14, weight: .black))
                .foregroundStyle(theme.primaryText)
                .fixedSize()
            SegmentBar(value: Double(cleared) / Double(max(1, levels.count)),
                       segments: levels.count * 3,
                       colour: theme.accent.color,
                       empty: theme.line.opacity(0.6),
                       height: 8)
        }
    }

    private func state(of level: LevelDefinition) -> StageCard.State {
        if progress.isCompleted(level.id) { return .cleared }
        guard progress.isUnlocked(level, in: levels) else { return .locked }
        return .current
    }
}

private struct StageCard: View {
    enum State { case current, cleared, locked }

    let number: Int
    let level: LevelDefinition
    let state: State
    let best: Int
    let bestTime: Double?
    let theme: Theme
    let action: () -> Void

    var body: some View {
        Button {
            AudioManager.shared.play(.enter)
            action()
        } label: {
            HStack(alignment: .center, spacing: 16) {
                Text(verbatim: String(format: "%02d", number))
                    .font(.display(54))
                    .foregroundStyle(numberColour)
                    .frame(width: 62, alignment: .leading)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(verbatim: level.name)
                            .font(.system(size: 21, weight: .black))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if state == .cleared {
                            Tag(verbatim: "CLEAR", fill: theme.accent.color, ink: theme.ground.color)
                        }
                    }
                    Text(verbatim: level.objective.summary)
                        .font(.label(14, weight: .bold))
                        .opacity(0.78)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let record {
                        Text(verbatim: record)
                            .font(.figure(14, weight: .bold))
                            .opacity(0.7)
                    }
                }
                Spacer(minLength: 6)
                Image(systemName: state == .locked ? "lock.fill" : "arrow.right")
                    .font(.system(size: 17, weight: .black))
            }
            .foregroundStyle(foreground)
            .padding(.leading, 22)
            .padding(.trailing, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(style)
        .disabled(state == .locked)
    }

    /// Best score and best time, for a stage that has been played.
    private var record: String? {
        guard best > 0 else { return nil }
        let score = String(format: NSLocalizedString("menu.endless.best", comment: ""), best)
        guard let bestTime else { return score }
        return "\(score) · \(clockString(bestTime))"
    }

    private var numberColour: Color {
        switch state {
        case .current: return theme.ground.color
        case .cleared: return theme.accent.color
        case .locked:  return theme.accent.mixed(with: theme.ground, 0.62).color
        }
    }

    private var foreground: Color {
        switch state {
        case .current: return theme.ground.color
        case .cleared: return theme.primaryText
        case .locked:  return theme.secondaryText
        }
    }

    private var style: KeycapStyle {
        switch state {
        case .current:
            return KeycapStyle(face: theme.accent.color, shadow: theme.accent.deeper(0.6).color, lean: 14)
        case .cleared:
            return KeycapStyle(face: theme.wedgeLight.color, edge: theme.accent.opacity(0.7),
                               shadow: .black.opacity(0.6), lean: 14)
        case .locked:
            return KeycapStyle(face: theme.ground.color, edge: theme.line.opacity(0.8), lean: 14)
        }
    }
}
