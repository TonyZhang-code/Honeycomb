import Testing
@testable import Honeycomb

@Suite("Beat clock")
struct BeatClockTests {
    let clock = BeatClock(bpm: 120)

    @Test func startsOnTheDownbeat() {
        #expect(clock.position(at: 0) == .zero)
        #expect(clock.position(at: -3) == .zero)
    }

    @Test func countsBeatsAndPhase() {
        let p = clock.position(at: 0.75)          // half a second a beat
        #expect(p.beat == 1)
        #expect(abs(p.phase - 0.5) < 1e-9)
        #expect(p.beatInBar == 1)
        #expect(p.bar == 0)
    }

    @Test func rollsIntoTheNextBar() {
        let p = clock.position(at: 2.0)
        #expect(p.bar == 1)
        #expect(p.beatInBar == 0)
        #expect(abs(clock.position(at: 1.0).barPhase - 0.5) < 1e-9)
    }

    @Test func pulseIsStruckNotSmooth() {
        let onBeat = clock.position(at: 1.0)
        let late = clock.position(at: 1.4)
        #expect(onBeat.pulse == 1)
        #expect(late.pulse < 0.01)
        #expect(onBeat.downbeatPulse == 0)        // beat 2 of the bar
        #expect(clock.position(at: 2.0).downbeatPulse == 1)
    }
}

@Suite("Music theory")
struct MusicTheoryTests {
    @Test func concertPitch() {
        #expect(abs(MusicTheory.frequency(ofMIDINote: 69) - 440) < 1e-9)
        #expect(abs(MusicTheory.frequency(ofMIDINote: 81) - 880) < 1e-9)
    }

    @Test func pentatonicIsAMinor() {
        let scale = MusicTheory.pentatonic
        #expect(scale.count == 15)
        #expect(scale.first == 57)
        for note in scale {
            #expect([0, 3, 5, 7, 10].contains((note - 57) % 12))
        }
        #expect(scale == scale.sorted())
    }

    @Test func theLoopIsTheRoyalRoad() {
        // Fmaj7 – G7 – Em7 – Am7, roots F G E A.
        #expect(MusicTheory.progression.count == 4)
        #expect(MusicTheory.roots.map { $0 % 12 } == [5, 7, 4, 9])
        for (chord, root) in zip(MusicTheory.progression, MusicTheory.roots) {
            #expect(chord.contains { $0 % 12 == root % 12 })
        }
    }

    @Test func laddersClimbThroughTheChordOnly() {
        for chord in MusicTheory.progression.indices {
            let ladder = MusicTheory.ladder(chord: chord, from: 60, count: 9)
            #expect(ladder.count == 9)
            #expect(ladder == ladder.sorted())
            #expect(ladder.first! >= 60)
            let classes = Set(MusicTheory.progression[chord].map { $0 % 12 })
            #expect(ladder.allSatisfy { classes.contains($0 % 12) })
        }
        #expect(MusicTheory.ladder(chord: 4) == MusicTheory.ladder(chord: 0))
    }
}

@Suite("Turn melody")
struct TurnMelodyTests {
    @Test func climbsOneWayAndFallsTheOther() {
        var melody = TurnMelody(range: 5...12)
        let home = melody.home
        #expect(melody.next(steps: 1, at: 0) == home + 1)
        #expect(melody.next(steps: 1, at: 0.1) == home + 2)
        #expect(melody.next(steps: -1, at: 0.2) == home + 1)
    }

    @Test func bouncesOffTheTop() {
        var melody = TurnMelody(range: 5...12)
        var last = 0
        for i in 0..<10 { last = melody.next(steps: 1, at: Double(i) * 0.1) }
        #expect(last <= 12)
        #expect(melody.next(steps: 1, at: 1.1) == 11)
    }

    @Test func settlesHomeAfterSilence() {
        var melody = TurnMelody(range: 5...12)
        for i in 0..<3 { _ = melody.next(steps: 1, at: Double(i) * 0.1) }
        #expect(melody.next(steps: 1, at: 5) == melody.home + 1)
    }

    @Test func neverLeavesItsRange() {
        var melody = TurnMelody(range: 5...12)
        var seed: UInt64 = 42
        for i in 0..<500 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let index = melody.next(steps: (seed >> 33) % 2 == 0 ? 1 : -1, at: Double(i) * 0.05)
            #expect((5...12).contains(index))
        }
    }
}
