import SwiftUI

/// The level ladder. Levels unlock in order; endless mode is always open.
struct LevelSelectView: View {
    let levels: [LevelDefinition]
    let onSelect: (LevelDefinition) -> Void

    @EnvironmentObject private var progress: ProgressStore

    var body: some View {
        List {
            Section {
                ForEach(levels) { level in
                    let unlocked = progress.isUnlocked(level, in: levels)
                    Button { onSelect(level) } label: {
                        LevelRow(level: level,
                                 best: progress.bestScore(forLevel: level.id),
                                 completed: progress.isCompleted(level.id),
                                 unlocked: unlocked)
                    }
                    .disabled(!unlocked)
                    .buttonStyle(.plain)
                }
            } footer: {
                Text("levels.footer")
            }
        }
        .navigationTitle(Text("menu.levels"))
    }
}

struct LevelRow: View {
    let level: LevelDefinition
    let best: Int
    let completed: Bool
    let unlocked: Bool

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(completed ? Color.accentColor : Color.secondary.opacity(0.15))
                    .frame(width: 38, height: 38)
                if unlocked {
                    Image(systemName: completed ? "checkmark" : "play.fill")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(completed ? .white : .secondary)
                } else {
                    Image(systemName: "lock.fill")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(level.name).font(.headline)
                Text(level.objective.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if best > 0 {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("levels.best").font(.caption2).foregroundStyle(.secondary)
                    Text("\(best)").font(.subheadline.weight(.bold)).monospacedDigit()
                }
            }
        }
        .padding(.vertical, 6)
        .opacity(unlocked ? 1 : 0.5)
    }
}
