import SwiftUI

/// The first screen: the wordmark, the game itself turning to the beat
/// behind it, and two keys. The board is the hero — it bleeds off the right
/// edge at full size rather than sitting dimmed behind a wash — because the
/// best thing a rhythm game's title screen can show is the game keeping time.
///
/// It is silent. The first music a player hears is the music that starts
/// under their own run.
struct MainMenuView: View {
    @EnvironmentObject private var progress: ProgressStore
    // Observed so the stage names and lines below redraw on a language change.
    @EnvironmentObject private var language: LanguageSettings
    @State private var path: [Route] = []
    @State private var appeared = false

    private let theme = Theme.hive
    private var levels: [LevelDefinition] { LevelCatalog.all() }

    enum Route: Hashable {
        case levels
        case settings
        case play(String)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .topLeading) {
                theme.background.ignoresSafeArea()
                AttractBoard(centre: UnitPoint(x: 0.66, y: 0.53), reach: 0.5)
                    .ignoresSafeArea()

                VStack(alignment: .leading, spacing: 0) {
                    topBar
                    wordmark
                        .padding(.top, 14)
                        .offset(x: appeared ? 0 : -24)
                        .opacity(appeared ? 1 : 0)
                    Spacer(minLength: 24)
                    actions
                        .offset(y: appeared ? 0 : 30)
                        .opacity(appeared ? 1 : 0)
                }
                .padding(.horizontal, 24)
                .padding(.top, 6)
                .padding(.bottom, 20)
            }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                AudioManager.shared.setMood(.menu)
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { appeared = true }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .levels:
                    LevelSelectView(levels: levels) { level in
                        path.append(.play(level.id))
                    }
                case .settings:
                    SettingsView(levelCount: levels.count)
                case .play(let id):
                    GameView(level: level(withID: id), campaign: levels)
                }
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            HexMark(theme: theme, size: 30)
            Spacer()
            IconButton(symbol: "gearshape.fill", label: "menu.settings", theme: theme) {
                path.append(.settings)
            }
        }
    }

    /// Two words stacked tight, the second in the house colour, with the
    /// Chinese name set under them like a subtitle on a record sleeve.
    private var wordmark: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: -22) {
                Text(verbatim: "HONEY")
                    .foregroundStyle(theme.primaryText)
                Text(verbatim: "COMB")
                    .foregroundStyle(theme.accent.color)
            }
            .font(.display(92))
            .lineLimit(1)
            .minimumScaleFactor(0.6)

            HStack(spacing: 10) {
                Slant(lean: 4).fill(theme.accent.color).frame(width: 26, height: 6)
                if !localName.isEmpty {
                    Text(verbatim: localName)
                        .font(.system(size: 18, weight: .black))
                        .tracking(5)
                        .foregroundStyle(theme.primaryText)
                }
            }
            .padding(.top, 4)

            Text("app.tagline")
                .font(.label(14, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(theme.secondaryText)
                .padding(.top, 8)
        }
    }

    private var actions: some View {
        VStack(spacing: 16) {
            GameButton(title: "menu.levels", detail: Text(verbatim: nextStageLine),
                       icon: "flag.fill", kind: .primary, large: true, sound: .enter, theme: theme) {
                path.append(.levels)
            }
            GameButton(title: "menu.endless", detail: Text(verbatim: endlessLine),
                       icon: "infinity", kind: .secondary, large: true, sound: .enter, theme: theme) {
                path.append(.play(LevelCatalog.endless.id))
            }
        }
    }

    /// The game's local name, where it has one (蜂巢消消乐, 蜂巢消消樂,
    /// ハニカム, 허니콤), and nothing in English, where the wordmark already
    /// says it.
    private var localName: String {
        L10n.string("app.localName")
    }

    /// Where the campaign picks up: the first stage not yet cleared.
    private var nextStageLine: String {
        guard let index = levels.firstIndex(where: { !progress.isCompleted($0.id) }) else {
            return L10n.string("menu.levels.done")
        }
        return L10n.format("stage.label", index + 1, levels[index].name)
    }

    private var endlessLine: String {
        let best = progress.bestScore(forLevel: LevelCatalog.endless.id)
        guard best > 0 else { return L10n.string("objective.endless") }
        return L10n.format("menu.endless.best", best)
    }

    private func level(withID id: String) -> LevelDefinition {
        if id == LevelCatalog.endless.id { return LevelCatalog.endless }
        return levels.first { $0.id == id } ?? LevelCatalog.endless
    }
}
