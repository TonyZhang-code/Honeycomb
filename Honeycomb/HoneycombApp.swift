import SwiftUI

@main
struct HoneycombApp: App {
    @StateObject private var progress = ProgressStore.shared
    @StateObject private var language = LanguageSettings.shared

    var body: some Scene {
        WindowGroup {
            MainMenuView()
                .environmentObject(progress)
                .environmentObject(language)
                // SwiftUI looks up `Text("key")` in this locale, so a pinned
                // language reaches every label without a relaunch.
                .environment(\.locale, language.locale)
                .typesettingLanguage(language.typesetting)
                .preferredColorScheme(.dark)
                .tint(Theme.hive.accent.color)
                // Render the music at launch, so the menu already has a beat.
                .task { AudioManager.shared.prepare() }
        }
    }
}
