import Testing
@testable import Honeycomb

/// Rendered at a low sample rate so the suite stays quick; the recipes do not
/// depend on the rate.
@Suite("Sound design")
struct SoundDesignTests {
    let design = SoundDesign(sampleRate: 8_000)

    private func check(_ samples: [Float], maxPeak: Float, label: String) {
        #expect(!samples.isEmpty, "\(label) is empty")
        #expect(samples.allSatisfy { $0.isFinite }, "\(label) has NaN or infinity")
        let peak = samples.reduce(0) { max($0, abs($1)) }
        #expect(peak <= maxPeak, "\(label) peaks at \(peak)")
        #expect(peak > 0.05, "\(label) is nearly silent")
    }

    @Test func stemsAreExactlyOneLoopLongInStereo() {
        let expected = Int((SoundDesign.loopSeconds * 8_000).rounded())
        for layer in SoundDesign.Layer.allCases {
            let stem = design.render(layer)
            #expect(stem.left.count == expected)
            #expect(stem.right.count == expected)
        }
        // Eight bars at 124 bpm.
        #expect(abs(SoundDesign.loopSeconds - 8 * 4 * 60 / 124) < 1e-9)
    }

    @Test func stemsAreCleanAndLeaveHeadroom() {
        for layer in SoundDesign.Layer.allCases {
            let stem = design.render(layer)
            check(stem.left, maxPeak: 0.85, label: "\(layer) left")
            check(stem.right, maxPeak: 0.85, label: "\(layer) right")
        }
    }

    @Test func stemsAreReallyStereo() {
        for layer in SoundDesign.Layer.allCases {
            let stem = design.render(layer)
            #expect(stem.left != stem.right, "\(layer) is mono")
        }
    }

    @Test func stemsLoopWithoutAJump() {
        for layer in SoundDesign.Layer.allCases {
            let stem = design.render(layer)
            for samples in [stem.left, stem.right] {
                let seam = abs(samples[samples.count - 1] - samples[0])
                #expect(seam < 0.3, "\(layer) jumps by \(seam) at the loop point")
            }
        }
    }

    @Test func effectsAreCleanAndEndInSilence() {
        for effect in SoundDesign.allEffects {
            for samples in design.render(effect) {
                check(samples, maxPeak: 0.9, label: "\(effect)")
                #expect(abs(samples[samples.count - 1]) < 0.01, "\(effect) ends on a click")
            }
        }
    }

    @Test func wideSoundsAreStereoAndBoardSoundsArePannable() {
        for effect in SoundDesign.allEffects {
            let channels = design.render(effect)
            if effect.isWide {
                #expect(channels.count == 2, "\(effect) should be stereo")
                #expect(channels[0].count == channels[1].count)
                #expect(channels[0] != channels[1], "\(effect) is mono in two channels")
            } else {
                #expect(channels.count == 1, "\(effect) should be mono so it can be panned")
            }
        }
        #expect(SoundDesign.Effect.ui.isWide)
        #expect(SoundDesign.Effect.stab(chain: 1, chord: 0).isWide)
        #expect(!SoundDesign.Effect.clear(chain: 1).isWide)
    }

    @Test func theStampHitsAfterItsSwell() {
        let stamp = design.render(.stamp(cleared: true))[0]
        let hit = Int(SoundDesign.stampLead * 8_000)
        func loudest(_ range: Range<Int>) -> Float { stamp[range].reduce(0) { max($0, abs($1)) } }
        // Quiet at the very start, rising into the hit, loudest just after it.
        #expect(loudest(0..<hit / 4) < loudest(hit - hit / 4..<hit))
        #expect(loudest(hit..<hit + 2_000) > loudest(0..<hit))
    }

    @Test func renderingIsDeterministic() {
        #expect(design.render(.clear(chain: 3)) == design.render(.clear(chain: 3)))
        #expect(design.render(.stab(chain: 2, chord: 1)) == design.render(.stab(chain: 2, chord: 1)))
        #expect(design.render(.drive).left == design.render(.drive).left)
    }

    @Test func chainsBeyondTheTopShareItsVoicing() {
        let top = SoundDesign.maxChainVoicing
        #expect(design.render(.clear(chain: 40)) == design.render(.clear(chain: top)))
        #expect(design.render(.stab(chain: 40, chord: 2)) == design.render(.stab(chain: top, chord: 2)))
    }

    @Test func everySoundTheGridCanAskForIsPreloaded() {
        let effects = Set(SoundDesign.allEffects)
        for chord in MusicTheory.progression.indices {
            for rung in SoundDesign.turnSteps {
                let note = SoundDesign.turnNote(chord: chord, rung: rung)
                #expect(effects.contains(.turn(note: note)), "turn \(note) is missing")
            }
            for chain in 1...SoundDesign.maxChainVoicing {
                #expect(effects.contains(.stab(chain: chain, chord: chord)))
            }
        }
        for chain in 1...SoundDesign.maxChainVoicing {
            #expect(effects.contains(.clear(chain: chain)))
        }
        for rung in 0..<SoundDesign.tickRungs {
            #expect(effects.contains(.tick(rung: rung)))
        }
        #expect(effects.contains(.stamp(cleared: true)))
        #expect(effects.contains(.stamp(cleared: false)))
        #expect(effects.count == SoundDesign.allEffects.count, "an effect is listed twice")
    }

    @Test func theFirstTouchNeedsNothingSecondary() {
        let essential = Set(SoundDesign.essentialEffects)
        #expect(essential.contains(.tap))
        #expect(essential.contains(.enter))
        #expect(essential.isDisjoint(with: Set(SoundDesign.secondaryEffects)))
    }

    @Test func moodsShapeTheStems() {
        let calm = AudioManager.layerTargets(for: .playing(intensity: 0, chainActive: false, danger: false))
        let hot = AudioManager.layerTargets(for: .playing(intensity: 1, chainActive: false, danger: false))
        let chain = AudioManager.layerTargets(for: .playing(intensity: 0, chainActive: true, danger: false))
        #expect(calm[0] == 1)                 // the floor is always there in play
        #expect(calm[2] == 0)                 // no sparkle at the start
        #expect(hot[1] > calm[1])             // drums build with the run
        #expect(chain[2] > 0.5)               // a chain brings the sparkle in
        #expect(AudioManager.layerTargets(for: .menu) == [0, 0, 0])
        #expect(AudioManager.layerTargets(for: .paused)[1] == 0)
        #expect(AudioManager.musicCutoff(for: .paused) < 1_000)
        #expect(AudioManager.musicCutoff(for: .menu) > 10_000)
    }

    @Test func everyEffectHasAReplacementName() {
        let names = Set(AudioManager.overrideNames)
        for effect in SoundDesign.allEffects {
            #expect(names.contains(AudioManager.overrideName(for: effect)), "\(effect) cannot be replaced")
        }
    }
}

@Suite("Music grid")
struct MusicGridTests {
    @Test func offSixteenthsSwingLate() {
        let s = SoundDesign.stepSeconds
        #expect(SoundDesign.time(ofStep: 0) == 0)
        #expect(abs(SoundDesign.time(ofStep: 2) - 2 * s) < 1e-12)
        #expect(SoundDesign.time(ofStep: 1) > s)
        #expect(SoundDesign.time(ofStep: 1) < 2 * s)
    }

    @Test func oneChordPerBarRoundTheProgression() {
        let perBar = SoundDesign.stepsPerBar
        #expect(SoundDesign.chord(atStep: 0) == 0)
        #expect(SoundDesign.chord(atStep: perBar - 1) == 0)
        #expect(SoundDesign.chord(atStep: perBar) == 1)
        #expect(SoundDesign.chord(atStep: 4 * perBar) == 0)
        #expect(SoundDesign.chord(atStep: 7 * perBar + 3) == 3)
    }

    @Test func turnNotesAreAlwaysInTheChord() {
        for (index, chord) in MusicTheory.progression.enumerated() {
            let classes = Set(chord.map { $0 % 12 })
            var previous = Int.min
            for rung in SoundDesign.turnSteps {
                let note = SoundDesign.turnNote(chord: index, rung: rung)
                #expect(classes.contains(note % 12))
                #expect(note > previous)       // the ladder climbs
                previous = note
            }
        }
        // Out-of-range rungs clamp to the ends instead of trapping.
        #expect(SoundDesign.turnNote(chord: 0, rung: -3) == SoundDesign.turnNote(chord: 0, rung: 0))
        #expect(SoundDesign.turnNote(chord: 0, rung: 99) == SoundDesign.turnNote(chord: 0, rung: 8))
    }

    @Test func theHookStaysInTheLoopAndTheScale() {
        let scale = Set(MusicTheory.pentatonic.map { $0 % 12 })
        for note in SoundDesign.hook {
            #expect((0..<SoundDesign.bars).contains(note.bar))
            #expect(note.step + note.length <= SoundDesign.stepsPerBar + 2)
            #expect(scale.contains(note.note % 12))
        }
    }
}
