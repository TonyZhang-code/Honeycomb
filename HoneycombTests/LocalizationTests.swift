import Foundation
import Testing
@testable import Honeycomb

/// The string tables, read from the built app the tests run inside.
@Suite("Localization", .serialized)
struct LocalizationTests {

    private static let shipped = ["en", "zh-Hans", "zh-Hant", "ja", "ko"]

    private func table(_ localization: String, _ name: String = "Localizable") -> [String: String] {
        guard let url = Bundle.main.url(forResource: name, withExtension: "strings",
                                        subdirectory: nil, localization: localization),
              let dictionary = NSDictionary(contentsOf: url) as? [String: String] else { return [:] }
        return dictionary
    }

    /// Format arguments by position and type, so "%2$d … %1$d" and
    /// "%d … %d" compare by what they fill rather than how they are written.
    private func arguments(_ format: String) -> [String] {
        let pattern = /%(?:(\d+)\$)?([d@])/
        var next = 1
        return format.matches(of: pattern).map { match in
            let position = match.1.flatMap { Int($0) } ?? next
            next = position + 1
            return "\(position)\(match.2)"
        }.sorted()
    }

    @Test func everyLanguageShips() {
        for code in Self.shipped {
            #expect(Bundle.main.localizations.contains(code), "\(code) is not in the app")
        }
        #expect(AppLanguage.pinned.map(\.rawValue) == Self.shipped)
    }

    @Test func everyLanguageHasEveryString() {
        let english = table("en")
        #expect(english.count > 60)
        for code in Self.shipped.dropFirst() {
            let other = table(code)
            let missing = Set(english.keys).subtracting(other.keys).sorted()
            let extra = Set(other.keys).subtracting(english.keys).sorted()
            #expect(missing.isEmpty, "\(code) is missing \(missing)")
            #expect(extra.isEmpty, "\(code) has unknown keys \(extra)")
        }
    }

    @Test func translationsFillTheSameBlanks() {
        let english = table("en")
        for code in Self.shipped.dropFirst() {
            for (key, value) in table(code) {
                guard let source = english[key] else { continue }
                #expect(arguments(value) == arguments(source), "\(code) \(key): \(value)")
            }
        }
    }

    @Test func everyLanguageNamesTheGameOnTheHomeScreen() {
        for code in Self.shipped {
            #expect(table(code, "InfoPlist")["CFBundleDisplayName"]?.isEmpty == false, "\(code)")
        }
    }

    @Test func aPinnedLanguageWinsOverTheDevice() {
        let before = L10n.language
        defer { L10n.language = before }

        let expected: [AppLanguage: String] = [
            .english: "SETTINGS", .simplifiedChinese: "设置", .traditionalChinese: "設定",
            .japanese: "設定", .korean: "설정",
        ]
        for (language, settings) in expected {
            L10n.language = language
            #expect(L10n.string("menu.settings") == settings, "\(language)")
            #expect(L10n.resolved == language)
        }

        // Stage names and goals follow at once, without a relaunch.
        L10n.language = .korean
        #expect(LevelCatalog.builtIn[0].name == "첫 번째 벌집")
        #expect(LevelCatalog.builtIn[0].objective.summary == "400점 달성")
        #expect(L10n.format("stage.label", 2, "두 가지 꽃가루") == "스테이지 2 · 두 가지 꽃가루")
        L10n.language = .japanese
        #expect(LevelCatalog.builtIn[4].objective.summary == "180秒以内に2600点を獲得")

        // A key no table has comes back as itself rather than as nothing.
        #expect(L10n.string("no.such.key") == "no.such.key")
    }

    @Test func deviceLocalizationsMapToTheRightScript() {
        #expect(AppLanguage(localization: "zh-Hans") == .simplifiedChinese)
        #expect(AppLanguage(localization: "zh-Hans-CN") == .simplifiedChinese)
        #expect(AppLanguage(localization: "zh") == .simplifiedChinese)
        #expect(AppLanguage(localization: "zh-Hant") == .traditionalChinese)
        #expect(AppLanguage(localization: "zh-TW") == .traditionalChinese)
        #expect(AppLanguage(localization: "zh-HK") == .traditionalChinese)
        #expect(AppLanguage(localization: "ja-JP") == .japanese)
        #expect(AppLanguage(localization: "ko") == .korean)
        #expect(AppLanguage(localization: "en-GB") == .english)
        #expect(AppLanguage(localization: "fr") == nil)
    }
}
