import SwiftUI

/// The player's language choice, published so the whole interface redraws
/// in the new language the moment it changes, without a relaunch.
@MainActor
final class LanguageSettings: ObservableObject {

    static let shared = LanguageSettings()

    @Published var language: AppLanguage {
        didSet {
            guard language != oldValue else { return }
            L10n.language = language
            defaults.set(language.rawValue, forKey: L10n.storageKey)
        }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.language = L10n.language
    }

    /// For SwiftUI's own lookups (`Text("key")`, buttons, dialogs).
    var locale: Locale { L10n.locale }

    /// For glyph forms and line breaking.
    var typesetting: Locale.Language { L10n.typesetting }
}
