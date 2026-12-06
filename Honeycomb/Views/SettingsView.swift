import SwiftUI

/// Sound, haptics and progress reset.
struct SettingsView: View {
    @EnvironmentObject private var progress: ProgressStore
    @State private var soundEnabled = AudioManager.shared.isSoundEnabled
    @State private var musicEnabled = AudioManager.shared.isMusicEnabled
    @State private var hapticsEnabled = HapticsManager.shared.isEnabled
    @State private var showingResetConfirmation = false

    var body: some View {
        Form {
            Section {
                Toggle("settings.sound", isOn: $soundEnabled)
                    .onChange(of: soundEnabled) { _, value in
                        AudioManager.shared.isSoundEnabled = value
                    }
                Toggle("settings.music", isOn: $musicEnabled)
                    .onChange(of: musicEnabled) { _, value in
                        AudioManager.shared.isMusicEnabled = value
                    }
                Toggle("settings.haptics", isOn: $hapticsEnabled)
                    .onChange(of: hapticsEnabled) { _, value in
                        HapticsManager.shared.isEnabled = value
                    }
            } header: {
                Text("settings.feedback")
            }

            Section {
                LabeledContent("settings.bestScore") {
                    Text("\(progress.bestScore)").monospacedDigit()
                }
                LabeledContent("settings.levelsCleared") {
                    Text("\(progress.completedLevelIDs.count)").monospacedDigit()
                }
                Button("settings.reset", role: .destructive) {
                    showingResetConfirmation = true
                }
            } header: {
                Text("settings.progress")
            }

            Section {
                Text("settings.credits")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("settings.about")
            }
        }
        .navigationTitle(Text("menu.settings"))
        .confirmationDialog("settings.resetConfirm",
                            isPresented: $showingResetConfirmation,
                            titleVisibility: .visible) {
            Button("settings.reset", role: .destructive) { progress.resetAll() }
            Button("common.cancel", role: .cancel) {}
        }
    }
}
