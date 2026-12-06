import Testing
@testable import Honeycomb

@Suite("Effects")
struct EffectsTests {

    /// A level where nothing ever falls, with a stack on face 0.
    private func quietEngine(stack: [CellColor] = [.honey, .rose]) -> GameEngine {
        let level = LevelDefinition(id: "fx", name: "fx",
                                    creationScale: 1e-9,
                                    seededCells: stack.map { .init(face: 0, color: $0) },
                                    seed: 7)
        let engine = GameEngine(level: level)
        engine.start()
        return engine
    }

    @Test func everyTapLightsItsSide() {
        let fx = Effects()
        fx.tap(.left)
        #expect(fx.leftFlash == 1)
        #expect(fx.rightFlash == 0)
        fx.advance(seconds: 1)
        #expect(fx.leftFlash < 0.01)
    }

    @Test func aTurnRipplesAndRemembersItsDirection() {
        let fx = Effects()
        let engine = quietEngine()
        fx.handle(.turned(steps: 1), engine: engine)
        #expect(fx.rings.count == 1)
        #expect(fx.lastTurn == 1)
        #expect(fx.hubFlash == 1)
        fx.handle(.turned(steps: -1), engine: engine)
        #expect(fx.lastTurn == -1)
        fx.advance(seconds: 1)
        #expect(fx.rings.isEmpty)
    }

    @Test func aDissolvingCellBurstsOnce() {
        let fx = Effects()
        let engine = quietEngine()
        engine.comb.stacks[0][0].phase = .dissolving
        fx.sync(with: engine)
        let first = fx.particles.count
        #expect(first > 0)
        fx.sync(with: engine)
        #expect(fx.particles.count == first)
    }

    @Test func particlesStayUnderTheLimit() {
        let fx = Effects()
        let engine = quietEngine()
        for _ in 0..<20 { fx.handle(.levelCleared, engine: engine) }
        #expect(fx.particles.count <= fx.particleLimit)
        fx.advance(seconds: 3)
        #expect(fx.particles.isEmpty)
    }

    @Test func aNearlyFullFaceRaisesTheAlarm() {
        let fx = Effects()
        let colours: [CellColor] = [.honey, .rose, .honey, .rose, .honey]
        let engine = quietEngine(stack: colours)    // 5 of 6 rows
        for _ in 0..<60 {
            fx.sync(with: engine)
            fx.advance(seconds: 1.0 / 30)
        }
        #expect(fx.danger > 0.8)

        let calm = Effects()
        let low = quietEngine()
        for _ in 0..<60 {
            calm.sync(with: low)
            calm.advance(seconds: 1.0 / 30)
        }
        #expect(calm.danger < 0.01)
    }

    @Test func theSpectrumRisesOnAClearAndStaysInRange() {
        let fx = Effects()
        let engine = quietEngine()
        #expect(fx.spectrum.count == Effects.spectrumBands)
        #expect(fx.spectrum.allSatisfy { $0 == 0 })

        fx.handle(.clusterCleared(count: 5, chain: 3, color: .rose), engine: engine)
        #expect(fx.spectrumTint == .rose)
        for _ in 0..<4 { fx.advance(seconds: 1.0 / 60) }
        #expect(fx.spectrum.contains { $0 > 0.2 })

        for _ in 0..<600 { fx.advance(seconds: 1.0 / 60) }
        #expect(fx.spectrum.allSatisfy { (0...1.0001).contains($0) })
    }

    @Test func theSpectrumFallsBackWhenNothingHappens() {
        let fx = Effects()
        let engine = quietEngine()
        fx.handle(.levelCleared, engine: engine)
        for _ in 0..<6 { fx.advance(seconds: 1.0 / 60) }
        let peak = fx.spectrum.max() ?? 0
        #expect(peak > 0.3)
        for _ in 0..<120 { fx.advance(seconds: 1.0 / 60) }
        #expect((fx.spectrum.max() ?? 0) < peak)
    }

    @Test func resetSilencesTheSpectrum() {
        let fx = Effects()
        let engine = quietEngine()
        fx.handle(.clusterCleared(count: 4, chain: 2, color: .honey), engine: engine)
        for _ in 0..<6 { fx.advance(seconds: 1.0 / 60) }
        fx.reset()
        #expect(fx.spectrum.allSatisfy { $0 == 0 })
        #expect(fx.spectrumTint == nil)
    }

    @Test func resetClearsTheStage() {
        let fx = Effects()
        let engine = quietEngine()
        fx.handle(.clusterCleared(count: 4, chain: 3, color: .rose), engine: engine)
        fx.reset()
        #expect(fx.rings.isEmpty)
        #expect(fx.screenFlash == 0)
        #expect(fx.punch == 0)
    }
}

@Suite("Themes")
struct ThemeTests {
    @Test func oldThemeNamesStillResolve() {
        #expect(Theme.named("comb") == .hive)
        #expect(Theme.named("neon") == .hive)
        #expect(Theme.named("dusk") == .night)
        #expect(Theme.named("midnight") == .night)
        #expect(Theme.named("no such theme") == .hive)
    }

    @Test func everyThemeKeepsItsTypeReadable() {
        for theme in Theme.all {
            func contrast(_ a: RGB, _ b: RGB) -> Double {
                let (hi, lo) = (max(a.luminance, b.luminance), min(a.luminance, b.luminance))
                return (hi + 0.05) / (lo + 0.05)
            }
            #expect(contrast(theme.ink, theme.ground) > 12, "\(theme.name) ink")
            #expect(contrast(theme.muted, theme.ground) > 4.5, "\(theme.name) muted")
            #expect(contrast(theme.accent, theme.ground) > 4.5, "\(theme.name) accent")
            // Empty chambers have to stay visible on the ground.
            #expect(contrast(theme.line, theme.ground) > 1.9, "\(theme.name) line")
        }
    }

    @Test func everyStageWearsItsOwnSkin() {
        let names = LevelCatalog.builtIn.map(\.themeName)
        #expect(Set(names).count == names.count, "two stages share a skin")
        for name in names {
            // Resolved by name, not by falling back to the house colours.
            #expect(Theme.all.contains { $0.name == name }, "\(name) is not a theme")
            #expect(Theme.named(name).name == name)
        }
    }

    @Test func stageAccentsSitApartOnTheColourWheel() {
        func hue(_ c: RGB) -> Double {
            let hi = max(c.r, c.g, c.b), lo = min(c.r, c.g, c.b), span = hi - lo
            guard span > 0 else { return 0 }
            let h: Double
            if hi == c.r { h = (c.g - c.b) / span }
            else if hi == c.g { h = 2 + (c.b - c.r) / span }
            else { h = 4 + (c.r - c.g) / span }
            return (h * 60 + 360).truncatingRemainder(dividingBy: 360)
        }
        let accents = LevelCatalog.builtIn.map { Theme.named($0.themeName).accent }
        for i in accents.indices {
            for j in accents.indices where j > i {
                let d = abs(hue(accents[i]) - hue(accents[j]))
                #expect(min(d, 360 - d) > 25, "stages \(i + 1) and \(j + 1) look alike")
            }
        }
    }

    @Test func cellsAreSpacedInLightness() {
        let theme = Theme.hive
        func lum(_ c: CellColor) -> Double { theme.cells[c]!.luminance }
        #expect(lum(.honey) > lum(.leaf))
        #expect(lum(.leaf) > lum(.rose))
        #expect(lum(.rose) > lum(.dusk))
        // The closest pair in hue must still differ in lightness.
        let ratio = (lum(.rose) + 0.05) / (lum(.dusk) + 0.05)
        #expect(ratio > 1.3)
    }

    @Test func showcaseNeverClears() {
        let engine = GameEngine(level: LevelCatalog.showcase)
        engine.start()
        for _ in 0..<600 { engine.advance(bySeconds: 1.0 / 60) }
        #expect(engine.score == 0)
        #expect(engine.travellingCells.isEmpty)
        #expect(engine.comb.lodgedCount == 14)
    }
}

@Suite("Score pops")
struct ScorePopTests {
    @MainActor
    @Test func aPopAgesOverItsLifeAndNoFurther() {
        let pop = GameController.ScorePop(amount: 120, chain: 2, born: 10)
        #expect(pop.progress(at: 10) == 0)
        #expect(abs(pop.progress(at: 10 + GameController.ScorePop.life / 2) - 0.5) < 1e-9)
        #expect(pop.progress(at: 10 + GameController.ScorePop.life) == 1)
        #expect(pop.progress(at: 99) == 1)
        #expect(pop.progress(at: 9) == 0)
    }
}
