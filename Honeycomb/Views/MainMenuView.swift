import SwiftUI

/// The first screen: a slowly idling board behind the title and the menu.
struct MainMenuView: View {
    @EnvironmentObject private var progress: ProgressStore
    @State private var path: [Route] = []

    private let theme = Theme.classic
    private let levels = LevelCatalog.all()

    enum Route: Hashable {
        case levels
        case settings
        case play(String)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                theme.background.ignoresSafeArea()
                HexagonBackdrop(theme: theme)
                    .ignoresSafeArea()
                    .opacity(0.35)

                VStack(spacing: 28) {
                    Spacer()
                    titleBlock
                    Spacer()
                    menuButtons
                    bestScoreLabel
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 32)
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .levels:
                    LevelSelectView(levels: levels) { level in
                        path.append(.play(level.id))
                    }
                case .settings:
                    SettingsView()
                case .play(let id):
                    GameView(level: level(withID: id))
                }
            }
        }
    }

    private var titleBlock: some View {
        VStack(spacing: 6) {
            Text("app.name")
                .font(.system(size: 46, weight: .black, design: .rounded))
            Text("app.tagline")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.hintText)
        }
        .foregroundStyle(theme.scoreText)
    }

    private var menuButtons: some View {
        VStack(spacing: 14) {
            Button { path.append(.play(LevelCatalog.endless.id)) } label: {
                MenuLabel(titleKey: "menu.endless", theme: theme, prominent: true)
            }
            Button { path.append(.levels) } label: {
                MenuLabel(titleKey: "menu.levels", theme: theme)
            }
            Button { path.append(.settings) } label: {
                MenuLabel(titleKey: "menu.settings", theme: theme)
            }
        }
        .buttonStyle(.plain)
    }

    private var bestScoreLabel: some View {
        Text(String(format: NSLocalizedString("menu.best", comment: ""), progress.bestScore))
            .font(.footnote.weight(.semibold))
            .foregroundStyle(theme.hintText)
    }

    private func level(withID id: String) -> LevelDefinition {
        if id == LevelCatalog.endless.id { return LevelCatalog.endless }
        return levels.first { $0.id == id } ?? LevelCatalog.endless
    }
}

struct MenuLabel: View {
    let titleKey: LocalizedStringKey
    let theme: Theme
    var prominent: Bool = false

    var body: some View {
        Text(titleKey)
            .font(.headline.weight(.bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(prominent ? theme.hexFill : theme.hexFill.opacity(0.1))
            )
            .foregroundStyle(prominent ? theme.background : theme.scoreText)
    }
}

/// A static decorative hexagon ring behind the menu.
struct HexagonBackdrop: View {
    let theme: Theme

    var body: some View {
        GeometryReader { proxy in
            let tunables = Tunables()
            let geometry = BoardGeometry(size: proxy.size, tunables: tunables)
            Canvas { context, _ in
                context.fill(geometry.hexagonPath(circumradius: tunables.boardRadius,
                                                  angleDegrees: 30),
                             with: .color(theme.boardOutline.opacity(0.5)))
                let palette = BlockColor.allCases
                for lane in 0..<6 {
                    for row in 0..<2 {
                        let distance = tunables.hexInnerRadius
                            + tunables.blockHeight * Double(row)
                        let path = geometry.blockPath(distanceFromCentre: distance,
                                                      height: tunables.blockHeight,
                                                      angleDegrees: 60 - 60 * Double(lane),
                                                      growth: 1)
                        let colour = palette[(lane + row) % palette.count]
                        context.fill(path, with: .color(theme.tint(for: colour)))
                    }
                }
                context.fill(geometry.hexagonPath(circumradius: tunables.hexSideLength,
                                                  angleDegrees: 30),
                             with: .color(theme.hexFill))
            }
        }
    }
}
