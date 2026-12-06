# Honeycomb · 蜂巢消消乐

A hexagon match game for iOS, written in Swift and SwiftUI with no third-party
dependencies. Cells arrive at a six-sided comb from every direction; you turn
the comb to line up three or more of the same colour before a stack grows past
the rim.

Built as a base to design levels, art and audio on top of —
see [docs/CONTENT.md](docs/CONTENT.md) for the full inventory of what is in
the game and what each piece costs to keep.

## Status

| | |
|---|---|
| Platform | iOS 17.0+, iPhone and iPad |
| Language | Swift 5, SwiftUI, no dependencies |
| Tests | 103 unit tests across the engine, comb, cluster finder, swarm, geometry, rhythm, sound design, effects and localization |
| Languages | English, 简体中文, 繁體中文, 日本語, 한국어 — follows the device, or pick one in Settings |
| Licence | MIT — see [PROVENANCE.md](PROVENANCE.md) for how that was arrived at |
| Bundle | `com.tonyzhang.honeycomb`, version 1.0.0 — privacy manifest included, no tracking, no network |
| Missing | Nothing blocking a release. All music and sound is synthesized in code. |

## Running it

```bash
open Honeycomb.xcodeproj
```

Pick the **Honeycomb** scheme and a simulator, then ⌘R. From the command line:

```bash
xcodebuild -project Honeycomb.xcodeproj -scheme Honeycomb -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

## How it is put together

One app target in four layers. The split is the point: the simulation has no
idea SwiftUI, AVFoundation or UIKit exist, so it can be tested on its own and
re-skinned without risk.

```
Honeycomb/
├── Core/        pure Swift simulation — no UI imports at all
│   ├── Balance.swift          every gameplay constant, in logical units
│   ├── CellColor.swift        cell identity (not a colour)
│   ├── Cell.swift             one travelling or lodged cell
│   ├── Comb.swift             the hub, its six stacks, turning, collisions
│   ├── ClusterFinder.swift    flood fill over touching same-coloured cells
│   ├── Swarm.swift            when and where cells arrive; seedable RNG
│   ├── LevelDefinition.swift  what makes one level differ from another
│   ├── LevelCatalog.swift     the built-in ladder, or Levels.json
│   ├── Localization.swift     the shipped languages and every string lookup
│   ├── FloatingText.swift     drifting score labels
│   └── GameEngine.swift       fixed 60 Hz loop, scoring, chains, win/loss
├── Rhythm/      music and sound, synthesized — no audio files
│   ├── BeatClock.swift        tempo → beat, bar and pulse at any instant
│   ├── MusicTheory.swift      key, the royal-road loop, chord ladders, the turn melody
│   ├── Synth.swift            wavetables, filters, plucked strings, reverb, stereo
│   └── SoundDesign.swift      the three stems, the grid, and every effect
├── Rendering/   engine state → pixels
│   ├── Theme.swift            every colour the game draws, one skin per stage
│   ├── CombGeometry.swift     logical units → view coordinates
│   ├── Effects.swift          flashes, rings, particles, beat-synced state
│   └── CombRenderer.swift     one frame, into a SwiftUI Canvas
├── Views/       SwiftUI screens and the platform glue
│   ├── GameController.swift   display-link loop, events → audio and haptics
│   ├── CombView.swift         the canvas plus tap and swipe input
│   ├── HUDView.swift          score, clock, chain, stage progress
│   ├── GameView.swift         one play session, and on to the next stage
│   ├── MainMenuView.swift     title screen
│   ├── LevelSelectView.swift  the stage list
│   ├── SettingsView.swift     language, sound, haptics, reset
│   ├── Style.swift            type, keycap buttons, tags and headers
│   └── Overlays.swift         pause and result screens
├── Services/
│   ├── AudioManager.swift     AVAudioEngine: stems, grid-timed effects, beat clock
│   ├── HapticsManager.swift   impact and notification feedback
│   ├── LanguageSettings.swift the player's language, applied without a relaunch
│   └── ProgressStore.swift    high scores and unlocked levels
└── Resources/   en, zh-Hans, zh-Hant, ja, ko: strings and home-screen names
```

### The loop

`GameController` drives `GameEngine.advance(bySeconds:)` from a `CADisplayLink`.
The engine banks that real time and runs a **fixed 1/60 s step**, so the game
behaves identically at 60 Hz and 120 Hz and a stall — backgrounding, a
breakpoint — cannot fast-forward it. One step, in order:

1. ease the hub and every cell towards its target heading
2. decay the landing nudge
3. ask the swarm director for new cells
4. move travelling cells inwards, lodging the ones that arrive
5. flood fill from each freshly lodged cell, dissolve clusters of three or more
6. drop the survivors into the gaps left behind
7. tick the chain window
8. check for overflow or a met objective

### Coordinates

Everything in `Core` is in **logical units** with the origin at the centre of
the comb. A cell is described by how far it is from the centre and which way
it points — never in pixels. `CombGeometry` derives one scale factor per frame
so the comb fills 88 % of the shorter screen edge, which is why no per-device
layout code exists. The numbers in `Balance` are chosen so `rows` cells stacked
on the hub land exactly flush inside the rim; there is a test for it.

### Events, not callbacks

The engine never plays a sound. It appends to `pendingEvents` —
`.cellLanded`, `.clusterCleared`, `.turned`, `.levelCleared`, `.runFailed` —
and `GameController` drains them each frame and decides what to play and
vibrate. A new reaction means one more case, not a change to the simulation.

### Scoring

```
points = 10 × cells × (1 + 0.5 × (cells − 3)) × (1 + 0.35 × (chain − 1))
```

Bigger clusters pay more per cell; each chain link adds a flat share. Both
curves are gentle enough that a steady player stays competitive with a lucky
one. The chain window starts at 200 frames and tightens 10 % per link, floored
at 90 — so long chains are possible but get harder to extend, rather than
being cut off arbitrarily.

### Wave shapes

The swarm director keeps a **shuffled deck** of the level's shapes and deals
from it without replacement, slipping a plain cell between each one. Over a run
you see every shape about equally often and never the same one three times
running, so the pacing is something you can read rather than something that
happens to you.

`drift` · `pair` · `fan` · `cascade` · `bloom` · `pulse` — described in
[docs/CONTENT.md](docs/CONTENT.md#3-出块形状最值得考虑砍的地方).

## Making it yours

### A new level

```swift
LevelDefinition(
    id: "L07",
    name: L10n.string("level.07.name"),
    objective: .scoreWithinTime(score: 3000, seconds: 120),
    palette: [.honey, .rose, .dusk],   // fewer colours is easier
    allowedShapes: [.drift, .pair, .cascade],
    speedScale: 1.2,
    creationScale: 1.1,
    rampSeconds: 200,
    openingIntensity: 0.15,            // start part-way up the ramp
    rows: 5,                           // tighter comb
    seededCells: [                     // start with something to dig out
        .init(face: 1, color: .honey),
        .init(face: 1, color: .rose),
    ],
    themeName: "night",
    seed: 20_261_206                   // fixed seed = same run every attempt
)
```

Prefer data to code? Drop a `Levels.json` into the bundle with an array of the
same shape and it replaces the built-in ladder — no rebuild to retune.

### A new look

Add a `Theme` to `Theme.all` and point a level's `themeName` at it. `CellColor`
is an identity rather than a colour, so a re-skin never reaches the rules or
the tests.

### A new language

Copy `Resources/en.lproj` to the new language's folder and translate both
files: `Localizable.strings` for the game, `InfoPlist.strings` for the name
under the icon. Add a case to `AppLanguage` (with its name in itself) and to
`AppLanguage.pinned` so it shows in Settings, and add the code to
`knownRegions` in the project. The localization tests then check that every
string is there and that each translation fills the same blanks.

Every string goes through `L10n.string` / `L10n.format` or SwiftUI's
`Text("key")`, which reads the locale the app root sets. Both follow the
language picked in Settings at once; "Device language" defers to the system,
including the per-app language in the Settings app.

### Sound

Every sound is synthesized when the app starts (`Rhythm/SoundDesign.swift`):
a 124 BPM, eight-bar loop on the royal-road progression (Fmaj7–G7–Em7–Am7),
in stereo, with swing, split into three stems — core, drive and sparkle — that
fade in and out with the game's intensity, chains and danger.

The player is part of the band. A tap plays a dry woodblock at once, for feel,
and a plucked note from the chord that is sounding on the next sixteenth of the
music; a clear plays its impact at once and a chord stab on the grid that
climbs with the chain. The score, result and interface sounds borrow the
grammar of a news bulletin's sound design — tuned pips, brass stabs,
timpani, glockenspiel runs and wide halls, all synthesized and original —
and play in stereo. Pausing muffles the band, a loss slows the tape to a
stop, and a win drops the band on the beat for the fanfare. The renderer reads
the same beat clock as the audio, so every pulse lands on the beat.

To listen without running the app:

```sh
tools/render-audio.sh        # writes WAVs to build/audio-preview/
```

`demo-run.wav` is a sketch of a run played the way the game plays it,
`demo-fail.wav` ends in the tape stop, `demo-results.wav` is the results
screen and `demo-buttons.wav` a few menu presses. To replace a sound with a recording,
put `tap`, `turn`, `land`, `clear`, `chain`, `stab`, `whoosh`, `lapse`,
`levelCleared`, `overflow`, `ui`, `enter`, `back`, `tick`, `stamp`, `best` or
`music` in a `Sounds` folder in the bundle (`.wav`, `.m4a`, `.mp3`, `.caf` or
`.aiff`); replacements play at once, off the grid. The session category is
`ambient`, so the game never interrupts the player's own music, and the
background music goes quiet while another app is playing.

### Game feel

`Balance` holds every constant — comb size, fall speed, chain window, ramp
length, turn cooldown. Levels may override `rows`; everything else is global.

## Tests

Swift Testing, in `HoneycombTests`:

- **Cluster finder** — cluster sizes, wrapping from face 5 to face 0, L shapes,
  and that corner-to-corner cells deliberately do *not* connect
- **Comb** — turn wrapping and cooldown, stack spacing, overflow, that turning
  carries the lodged cells, that the landing nudge decays away
- **Game engine** — the score formula, chains raising and lapsing, cells
  falling into gaps, every objective type, pause, the stall clamp, restart
- **Swarm** — seeded determinism, lane and palette validity, that the deck
  deals every shape, that intensity caps at 1 and clears push it along
- **Comb geometry** — centring, scaling, and that `rows` rows exactly fill the
  comb
- **Rhythm** — beat clock maths, the progression and its chord ladders, the
  swung grid, the turn melody
- **Sound design** — stereo loop lengths and seamless seams, peaks, silent
  tails, determinism, that every note the grid can ask for is preloaded, the
  stem mix and muffle for each mood
- **Effects and theme** — flashes, particle limits, danger easing, contrast,
  one distinct skin per stage
- **Localization** — every language has every string, translations fill the
  same format blanks, home-screen names, a pinned language winning over the
  device, device locales mapping to the right script

## Licence

MIT. Honeycomb is an original implementation and contains no code, artwork or
audio from any other game. [PROVENANCE.md](PROVENANCE.md) explains in detail
how it got there, what it shares with the genre and what it does not, and the
one caveat worth knowing before a commercial release.
