import SwiftUI

@main
struct HoneycombApp: App {
    @StateObject private var progress = ProgressStore.shared

    var body: some Scene {
        WindowGroup {
            MainMenuView()
                .environmentObject(progress)
                .preferredColorScheme(.light)
        }
    }
}
