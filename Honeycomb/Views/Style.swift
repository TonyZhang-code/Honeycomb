import SwiftUI

/// The game's interface kit.
///
/// The screens around the board borrow from the arcade rather than from a
/// page: type that is black, compressed and leaning forward; slanted plates
/// instead of rounded pills; hard offset shadows instead of glows; and
/// buttons that physically drop into their shadow when pressed, like a key.
/// One brand colour does the shouting. Nothing in this file knows the rules
/// of the game.

// MARK: Type

extension Font {
    /// Headlines and big figures: black, compressed, leaning into the read.
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black).width(.compressed).italic()
    }

    /// Figures that tick: the score, the clock.
    static func figure(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.compressed).monospacedDigit()
    }

    /// Labels and small print: heavy and condensed, so they sit tight.
    static func label(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.condensed)
    }
}

/// The small upper-case label over a figure or a heading.
struct Kicker: View {
    let text: Text
    var colour: Color
    var size: CGFloat

    init(_ key: LocalizedStringKey, colour: Color = Theme.hive.secondaryText, size: CGFloat = 12) {
        self.text = Text(key)
        self.colour = colour
        self.size = size
    }

    init(verbatim string: String, colour: Color = Theme.hive.secondaryText, size: CGFloat = 12) {
        self.text = Text(verbatim: string)
        self.colour = colour
        self.size = size
    }

    var body: some View {
        text
            .font(.label(size))
            .tracking(1.4)
            .textCase(.uppercase)
            .lineLimit(1)
            .foregroundStyle(colour)
    }
}

// MARK: Shapes

/// A parallelogram leaning forward: the top edge sits `lean` points right
/// of the bottom one. Every plate in the game is one of these.
struct Slant: InsettableShape {
    var lean: CGFloat = 12
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> Slant {
        Slant(lean: lean, insetAmount: insetAmount + amount)
    }

    func path(in bounds: CGRect) -> Path {
        let rect = bounds.insetBy(dx: insetAmount, dy: insetAmount)
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let l = min(lean, rect.width / 3)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + l, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - l, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// The house mark: three cells of a comb.
struct HexMark: View {
    var theme: Theme = .hive
    var size: CGFloat = 30

    var body: some View {
        Canvas { context, canvas in
            let r = canvas.width * 0.27
            let cx = canvas.width / 2
            let cy = canvas.height / 2
            let dx = r * 3.0.squareRoot() / 2
            let cells: [(CGPoint, Color)] = [
                (CGPoint(x: cx, y: cy - r * 0.75), theme.accent.color),
                (CGPoint(x: cx - dx, y: cy + r * 0.75), theme.ink.color),
                (CGPoint(x: cx + dx, y: cy + r * 0.75), theme.accent.opacity(0.45)),
            ]
            for (centre, colour) in cells {
                var path = Path()
                for k in 0..<6 {
                    let a = Double(k) * .pi / 3 - .pi / 2
                    let p = CGPoint(x: centre.x + CGFloat(cos(a)) * r * 0.9,
                                    y: centre.y + CGFloat(sin(a)) * r * 0.9)
                    if k == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                path.closeSubpath()
                context.fill(path, with: .color(colour))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: Buttons

/// A key: a slanted plate over a hard shadow of itself. Pressing drops the
/// plate into the shadow, so the press is felt as travel rather than seen as
/// a highlight.
struct KeycapStyle: ButtonStyle {
    var face: Color
    var edge: Color? = nil
    var shadow: Color? = nil
    var lean: CGFloat = 12
    var depth: CGFloat = 5

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = Slant(lean: lean)
        let drop = shadow == nil ? 0 : depth
        return configuration.label
            .background(shape.fill(face))
            .overlay {
                if let edge { shape.strokeBorder(edge, lineWidth: 2) }
            }
            .contentShape(shape)
            .offset(x: pressed ? drop * 0.6 : 0, y: pressed ? drop : 0)
            .background {
                if let shadow { shape.fill(shadow).offset(x: drop * 0.6, y: drop) }
            }
            .animation(.easeOut(duration: 0.05), value: pressed)
    }
}

/// The one button the game uses for decisions: menus, pause, results.
///
/// The sound is part of the button, so committing to a run always draws the
/// blade and backing out always sheathes it.
struct GameButton: View {
    enum Kind {
        /// The one thing the screen wants you to do.
        case primary
        /// The other way forward.
        case secondary
        /// Leaving.
        case quiet
    }

    let title: LocalizedStringKey
    var detail: Text? = nil
    var icon: String? = nil
    var kind: Kind = .secondary
    var large = false
    var sound: SoundDesign.Effect? = nil
    var theme: Theme = .hive
    let action: () -> Void

    var body: some View {
        Button {
            AudioManager.shared.play(sound ?? defaultSound, volume: kind == .primary ? 1 : 0.85)
            action()
        } label: {
            HStack(spacing: 12) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: large ? 18 : 15, weight: .black))
                        .frame(width: 22)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: large ? 26 : 19, weight: .black))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let detail {
                        detail
                            .font(.label(large ? 13 : 12, weight: .bold))
                            .tracking(0.6)
                            .lineLimit(1)
                            .opacity(0.75)
                    }
                }
                Spacer(minLength: 8)
                if kind == .primary {
                    Image(systemName: "arrow.right")
                        .font(.system(size: large ? 20 : 16, weight: .black))
                }
            }
            .foregroundStyle(foreground)
            .padding(.leading, large ? 26 : 22)
            .padding(.trailing, large ? 24 : 20)
            .padding(.vertical, large ? 16 : 12)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(style)
    }

    private var defaultSound: SoundDesign.Effect {
        switch kind {
        case .primary:   return .enter
        case .secondary: return .ui
        case .quiet:     return .back
        }
    }

    private var foreground: Color {
        switch kind {
        case .primary:   return theme.ground.color
        case .secondary: return theme.primaryText
        case .quiet:     return theme.secondaryText
        }
    }

    private var style: KeycapStyle {
        let lean: CGFloat = large ? 16 : 12
        switch kind {
        case .primary:
            return KeycapStyle(face: theme.accent.color, shadow: theme.accent.deeper(0.6).color, lean: lean)
        case .secondary:
            return KeycapStyle(face: theme.panel.color, edge: theme.ink.opacity(0.9),
                               shadow: .black.opacity(0.6), lean: lean)
        case .quiet:
            return KeycapStyle(face: .clear, edge: theme.line.color, lean: lean)
        }
    }
}

/// A small square key with a glyph: back, settings, pause.
struct IconButton: View {
    let symbol: String
    let label: LocalizedStringKey
    var sound: SoundDesign.Effect = .ui
    var theme: Theme = .hive
    var size: CGFloat = 44
    let action: () -> Void

    var body: some View {
        Button {
            AudioManager.shared.play(sound, volume: 0.85)
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size * 0.36, weight: .black))
                .foregroundStyle(theme.primaryText)
                .frame(width: size + 6, height: size)
        }
        .buttonStyle(KeycapStyle(face: theme.panel.color, edge: theme.ink.opacity(0.9),
                                 shadow: .black.opacity(0.6), lean: 8, depth: 4))
        .accessibilityLabel(Text(label))
    }
}

// MARK: Pieces

/// A slanted chip: CLEAR, NEW BEST, a countdown.
struct Tag: View {
    let text: Text
    var fill: Color
    var ink: Color

    init(_ key: LocalizedStringKey, fill: Color, ink: Color) {
        self.text = Text(key)
        self.fill = fill
        self.ink = ink
    }

    init(verbatim string: String, fill: Color, ink: Color) {
        self.text = Text(verbatim: string)
        self.fill = fill
        self.ink = ink
    }

    var body: some View {
        text
            .font(.label(12, weight: .black))
            .tracking(0.8)
            .textCase(.uppercase)
            .lineLimit(1)
            .foregroundStyle(ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(Slant(lean: 5).fill(fill))
    }
}

/// The naming block at the head of a screen: a kicker over a big title.
struct ScreenTitle: View {
    let kicker: Text
    let title: Text
    var theme: Theme = .hive

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            kicker
                .font(.label(13))
                .tracking(1.4)
                .textCase(.uppercase)
                .foregroundStyle(theme.accent.color)
            title
                .font(.system(size: 44, weight: .black))
                .foregroundStyle(theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A screen whose body scrolls under a back key fixed to the top.
///
/// The key used to ride inside the scroll view along with the title, so it
/// slid away with everything else: part-way down the settings list or the
/// stage list, the way out was off the screen. It is a `safeAreaInset`
/// now, which pins it *and* shortens the scrolling area by its height, so
/// the content passes under it without ever colliding with it.
struct ScrollingScreen<Content: View>: View {
    let kicker: Text
    let title: Text
    var theme: Theme = .hive
    let onBack: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle(kicker: kicker, title: title, theme: theme)
                content()
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            // The key carries its own strip of the background, so a card
            // scrolling past does not show through it.
            HStack(spacing: 0) {
                IconButton(symbol: "chevron.left", label: "common.back",
                           sound: .back, theme: theme, action: onBack)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 22)
            .padding(.top, 6)
            .padding(.bottom, 18)
            // Run the strip up under the status bar and Dynamic Island too,
            // or cards show through the gap above the key as they scroll.
            .background(theme.background.ignoresSafeArea(edges: .top))
        }
        .background(theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// A figure with its label above it.
struct StatBlock: View {
    let label: LocalizedStringKey
    let value: String
    var theme: Theme = .hive
    var size: CGFloat = 32

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Kicker(label, colour: theme.secondaryText, size: 12)
            Text(verbatim: value)
                .font(.display(size))
                .foregroundStyle(theme.primaryText)
                .lineLimit(1)
        }
    }
}

/// Progress as a row of slanted segments, like a stage meter.
struct SegmentBar: View {
    let value: Double
    var segments = 24
    var colour: Color
    var empty: Color
    var height: CGFloat = 8

    var body: some View {
        let lit = Int((min(1, max(0, value)) * Double(segments)).rounded(.down))
        GeometryReader { proxy in
            let gap: CGFloat = 3
            let width = max(1, (proxy.size.width - gap * CGFloat(segments - 1)) / CGFloat(segments))
            HStack(spacing: gap) {
                ForEach(0..<segments, id: \.self) { index in
                    Slant(lean: 3)
                        .fill(index < lit ? colour : empty)
                        .frame(width: width)
                }
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.12), value: lit)
    }
}

/// Seconds as `m:ss`, the only clock format the game shows.
func clockString(_ seconds: Double) -> String {
    let total = Int(max(0, seconds).rounded(.down))
    return String(format: "%d:%02d", total / 60, total % 60)
}
