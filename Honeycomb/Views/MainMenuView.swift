import SwiftUI

/// The first screen: a slowly idling board behind the title and the menu.
struct MainMenuView: View {
    @EnvironmentObject private var progress: ProgressStore
    @State private var path: [Route] = []

    private let theme = Theme.comb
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
                    .opacity(0.9)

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
                .foregroundStyle(theme.secondaryText)
        }
        .foregroundStyle(theme.primaryText)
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
            .foregroundStyle(theme.secondaryText)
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
                    .fill(prominent ? theme.hub : theme.hub.opacity(0.1))
            )
            .foregroundStyle(prominent ? theme.background : theme.primaryText)
    }
}

/// A still comb behind the menu, in muted colours.
struct HexagonBackdrop: View {
    let theme: Theme

    var body: some View {
        GeometryReader { proxy in
            let balance = Balance()
            let geometry = CombGeometry(size: proxy.size, balance: balance)
            Canvas { context, _ in
                context.fill(geometry.hexagonPath(circumradius: balance.rimRadius,
                                                  angleDegrees: 30),
                             with: .color(theme.rim.opacity(0.55)))

                let palette = CellColor.allCases
                for face in 0..<6 {
                    for row in 0..<2 {
                        let distance = balance.hubInradius + balance.cellDepth * Double(row)
                        let path = geometry.cellPath(distance: distance,
                                                     depth: balance.cellDepth,
                                                     gap: balance.cellGap,
                                                     angleDegrees: 30 + 60 * Double(face))
                        let colour = palette[(face + row) % palette.count]
                        context.fill(path, with: .color(theme.muted(for: colour)))
                    }
                }

                context.fill(geometry.hexagonPath(circumradius: balance.hubRadius,
                                                  angleDegrees: 30),
                             with: .color(theme.hub))
                context.fill(geometry.hexagonPath(circumradius: balance.hubRadius * 0.62,
                                                  angleDegrees: 30),
                             with: .color(theme.hubInlay))
            }
        }
    }
}
