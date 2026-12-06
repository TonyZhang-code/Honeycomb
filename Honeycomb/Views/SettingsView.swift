import SwiftUI

/// Sound, haptics and progress, in the same plates and type as the rest of
/// the game rather than a system form.
struct SettingsView: View {
    var levelCount: Int = LevelCatalog.all().count

    @EnvironmentObject private var progress: ProgressStore
    @Environment(\.dismiss) private var dismiss
    @State private var soundEnabled = AudioManager.shared.isSoundEnabled
    @State private var musicEnabled = AudioManager.shared.isMusicEnabled
    @State private var hapticsEnabled = HapticsManager.shared.isEnabled
    @State private var showingResetConfirmation = false

    private let theme = Theme.hive

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(kicker: Text("menu.settings.detail"), title: Text("menu.settings"), theme: theme) {
                    dismiss()
                }

                section("settings.feedback") {
                    Toggle("settings.sound", isOn: $soundEnabled)
                    rule
                    Toggle("settings.music", isOn: $musicEnabled)
                    rule
                    Toggle("settings.haptics", isOn: $hapticsEnabled)
                }
                .toggleStyle(SlantToggleStyle(theme: theme))

                section("settings.progress") {
                    valueRow("settings.bestScore", "\(progress.bestScore)")
                    rule
                    valueRow("settings.levelsCleared", "\(progress.completedLevelIDs.count) / \(levelCount)")
                    GameButton(title: "settings.reset", icon: "arrow.counterclockwise", kind: .quiet,
                               sound: .ui, theme: theme) {
                        showingResetConfirmation = true
                    }
                    .padding(.top, 14)
                }

                section("settings.about") {
                    Text("settings.credits")
                        .font(.label(14, weight: .semibold))
                        .foregroundStyle(theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 6)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: soundEnabled) { _, value in AudioManager.shared.isSoundEnabled = value }
        .onChange(of: musicEnabled) { _, value in AudioManager.shared.isMusicEnabled = value }
        .onChange(of: hapticsEnabled) { _, value in HapticsManager.shared.isEnabled = value }
        .confirmationDialog("settings.resetConfirm",
                            isPresented: $showingResetConfirmation,
                            titleVisibility: .visible) {
            Button("settings.reset", role: .destructive) { progress.resetAll() }
            Button("common.cancel", role: .cancel) {}
        }
    }

    private func section<Content: View>(_ title: LocalizedStringKey,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Slant(lean: 3).fill(theme.accent.color).frame(width: 14, height: 5)
                Kicker(title, colour: theme.accent.color, size: 13)
            }
            .padding(.bottom, 6)
            content()
        }
        .padding(.top, 30)
    }

    private var rule: some View {
        Rectangle().fill(theme.line.opacity(0.6)).frame(height: 1)
    }

    private func valueRow(_ title: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 19, weight: .black))
                .foregroundStyle(theme.primaryText)
            Spacer()
            Text(verbatim: value)
                .font(.display(26))
                .foregroundStyle(theme.accent.color)
        }
        .padding(.vertical, 12)
    }
}

/// A switch drawn as two slanted plates: the knob slides along the track
/// and the track lights in the house colour when on.
private struct SlantToggleStyle: ToggleStyle {
    let theme: Theme

    func makeBody(configuration: Configuration) -> some View {
        Button {
            AudioManager.shared.play(.ui, volume: 0.8)
            configuration.isOn.toggle()
        } label: {
            HStack {
                configuration.label
                    .font(.system(size: 19, weight: .black))
                    .foregroundStyle(theme.primaryText)
                Spacer()
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Slant(lean: 7)
                        .fill(configuration.isOn ? theme.accent.color : theme.line.color)
                        .frame(width: 62, height: 30)
                    Slant(lean: 5)
                        .fill(configuration.isOn ? theme.ground.color : theme.ink.color)
                        .frame(width: 26, height: 22)
                        .padding(.horizontal, 5)
                }
                .animation(.snappy(duration: 0.14), value: configuration.isOn)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(configuration.isOn ? "common.on" : "common.off"))
    }
}
