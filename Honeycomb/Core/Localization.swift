import Foundation

/// The languages the game ships in.
///
/// `system` follows the device: the language set for the game in the
/// system Settings app, or the device language if there is none. The rest
/// pin the game to one language whatever the device is set to.
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case english = "en"
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"
    case japanese = "ja"
    case korean = "ko"

    public var id: String { rawValue }

    /// The languages a player can pin the game to, in the order the
    /// settings screen lists them.
    public static let pinned: [AppLanguage] = [.english, .simplifiedChinese, .traditionalChinese, .japanese, .korean]

    /// Each language's name written in itself, so a player can find their
    /// own whatever language the screen is in. Nil for `system`, whose name
    /// is a localized string.
    public var endonym: String? {
        switch self {
        case .system:             return nil
        case .english:            return "English"
        case .simplifiedChinese:  return "简体中文"
        case .traditionalChinese: return "繁體中文"
        case .japanese:           return "日本語"
        case .korean:             return "한국어"
        }
    }

    /// The language a localization folder name stands for, if the game
    /// ships it.
    public init?(localization: String) {
        let code = localization.lowercased()
        if code.hasPrefix("zh") {
            // zh-Hant, zh-TW, zh-HK and zh-MO read Traditional; the rest Simplified.
            let traditional = ["hant", "tw", "hk", "mo"].contains { code.contains($0) }
            self = traditional ? .traditionalChinese : .simplifiedChinese
            return
        }
        if code.hasPrefix("en") { self = .english; return }
        if code.hasPrefix("ja") { self = .japanese; return }
        if code.hasPrefix("ko") { self = .korean; return }
        return nil
    }
}

/// Every string the player reads goes through here, so switching language
/// in the settings screen takes effect at once rather than after a relaunch.
public enum L10n {
    /// Where the player's pick is kept.
    public static let storageKey = "honeycomb.language"

    /// The language the player picked. Read from storage on first use, so
    /// it is right from the first string drawn; `LanguageSettings` changes
    /// and saves it.
    public static var language: AppLanguage {
        get { lock.withLock { pick } }
        set { lock.withLock { pick = newValue; cachedBundle = nil } }
    }

    /// The bundle every lookup starts from.
    public static var source: Bundle { .main }

    // Strings are read from the render loop and the main thread alike, so
    // the pick and the bundle it resolves to sit behind a lock.
    private static let lock = NSLock()
    private static var pick: AppLanguage = AppLanguage(
        rawValue: UserDefaults.standard.string(forKey: storageKey) ?? ""
    ) ?? .system
    private static var cachedBundle: Bundle?

    /// The language actually on screen: the pinned one, or the one the
    /// device resolves to among those the game ships.
    public static var resolved: AppLanguage {
        if language != .system { return language }
        return systemLanguage
    }

    /// What `system` resolves to right now.
    public static var systemLanguage: AppLanguage {
        let first = source.preferredLocalizations.first ?? "en"
        return AppLanguage(localization: first) ?? .english
    }

    /// The language to set type in, so Han characters take Japanese,
    /// Traditional or Simplified forms to match the text around them.
    public static var typesetting: Locale.Language {
        Locale.Language(identifier: resolved.rawValue)
    }

    /// The locale matching the language on screen.
    public static var locale: Locale {
        language == .system ? .current : Locale(identifier: language.rawValue)
    }

    /// The localized string for `key`, falling back to English, then to
    /// the key itself.
    public static func string(_ key: String) -> String {
        let english = englishBundle?.localizedString(forKey: key, value: nil, table: nil)
        return bundle.localizedString(forKey: key, value: english ?? key, table: nil)
    }

    /// `string(key)` used as a format, filled with `arguments`.
    public static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: string(key), locale: locale, arguments: arguments)
    }

    private static var bundle: Bundle {
        lock.withLock {
            if let cachedBundle { return cachedBundle }
            let found = pick == .system ? source : (lproj(pick.rawValue) ?? source)
            cachedBundle = found
            return found
        }
    }

    private static let englishBundle: Bundle? = lproj("en")

    private static func lproj(_ name: String) -> Bundle? {
        source.path(forResource: name, ofType: "lproj").flatMap(Bundle.init(path:))
    }
}
