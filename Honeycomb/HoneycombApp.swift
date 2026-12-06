import SwiftUI

@main
struct HoneycombApp: App {
    @StateObject private var progress = ProgressStore.shared

    var body: some Scene {
        WindowGroup {
            MainMenuView()
                .environmentObject(progress)
                .preferredColorScheme(.dark)
                .tint(Theme.hive.accent.color)
                // Render the music at launch, so the menu already has a beat.
                .task { AudioManager.shared.prepare() }
        }
    }
}
