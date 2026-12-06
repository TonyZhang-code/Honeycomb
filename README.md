# Honeycomb · 蜂巢消消乐

A native iOS version of [Hextris](https://github.com/Hextris/hextris), written
from scratch in Swift and SwiftUI. Blocks fall towards a hexagon from six
directions; you spin the hexagon to line up three or more of the same colour
before the stacks grow past the boundary.

> Built as a base to design levels, art and audio on top of — see
> [Making it yours](#making-it-yours).

## Status

| | |
|---|---|
| Platform | iOS 17.0+, iPhone and iPad |
| Language | Swift 5, SwiftUI, no third-party dependencies |
| Tests | 33 unit tests covering the engine, board, matcher, wave generator and geometry |
| Licence | GNU GPL v3.0 — see [NOTICE.md](NOTICE.md) before shipping to the App Store |

## Running it

```bash
open Honeycomb.xcodeproj
```

Pick the **Honeycomb** scheme and an iOS simulator, then ⌘R. Or from the
command line:

```bash
xcodebuild -project Honeycomb.xcodeproj -scheme Honeycomb -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

## How it is put together

The project is one app target split into four layers. The split is the point:
the simulation has no idea that SwiftUI, AVFoundation or UIKit exist, so it can
be tested on its own and re-skinned without risk.

```
Honeycomb/
├── Core/        pure Swift simulation — no UI imports
│   ├── Tunables.swift        every gameplay constant, in logical units
│   ├── BlockColor.swift      logical colour identity (not RGB)
│   ├── Block.swift           one falling or settled block
│   ├── HexBoard.swift        the hexagon, its six stacks, rotation, collisions
│   ├── MatchResolver.swift   flood fill for touching same-coloured groups
│   ├── WaveGenerator.swift   when and where blocks appear; seedable RNG
│   ├── LevelDefinition.swift what makes one level differ from another
│   ├── LevelCatalog.swift    the built-in levels (or Levels.json)
│   ├── FloatingText.swift    drifting score labels
│   └── GameEngine.swift      fixed 60 Hz loop, scoring, combos, win/loss
├── Rendering/   turns engine state into pixels
│   ├── Theme.swift           every colour the game draws
│   ├── BoardGeometry.swift   logical units → view coordinates
│   └── BoardRenderer.swift   one frame, drawn into a SwiftUI Canvas
├── Views/       SwiftUI screens and the platform glue
│   ├── GameController.swift  CADisplayLink loop, engine events → audio/haptics
│   ├── GameBoardView.swift   the canvas plus tap and swipe input
│   ├── HUDView.swift         score, combo, objective
│   ├── GameView.swift        one play session
│   ├── MainMenuView.swift    title screen
│   ├── LevelSelectView.swift the level ladder
│   ├── SettingsView.swift    sound, haptics, reset
│   └── Overlays.swift        pause and result cards
├── Services/
│   ├── AudioManager.swift    sound effects and music, no-ops until you add files
│   ├── HapticsManager.swift  impact and notification feedback
│   └── ProgressStore.swift   high scores and unlocked levels
└── Resources/   en and zh-Hans localisations
```

### The simulation loop

`GameController` drives `GameEngine.advance(bySeconds:)` from a `CADisplayLink`.
The engine accumulates that real time and runs a **fixed 1/60 s step**, so the
game behaves identically at 60 Hz and 120 Hz, and a stall (backgrounding, a
breakpoint) cannot fast-forward it. One step does, in order:

1. ease the hexagon and every block towards its target angle
2. decay impact shakes
3. ask the wave generator for new blocks
4. move falling blocks inwards and attach the ones that arrive
5. flood fill from each freshly landed block and clear groups of three or more
6. drop survivors into the gaps left behind
7. tick the combo window
8. check for overflow or a completed objective

### Coordinates

Everything in `Core` is in **logical units** with the origin at the centre of
the board. A block is described by `distanceFromCentre` and `angle`, never by
pixels. `BoardGeometry` works out one scale factor per frame so the board fills
86 % of the shorter screen edge, which is why the layout is identical on every
device. The numbers in `Tunables` are chosen so that `rows` blocks stacked on
the hexagon land exactly flush with the outer boundary — there is a test for it.

### Events, not callbacks

The engine never plays a sound. It appends to `pendingEvents`
(`.blockLanded`, `.blocksCleared`, `.rotated`, `.levelCompleted`, `.gameOver`)
and `GameController` drains them each frame and decides what to play and
vibrate. Adding a new reaction means handling one more case, not editing the
simulation.

## Making it yours

### Designing a level

A level is a plain value. Append to `LevelCatalog.builtIn`:

```swift
LevelDefinition(
    id: "L07",
    name: NSLocalizedString("level.07.name", comment: ""),
    objective: .scoreWithinTime(score: 3000, seconds: 120),
    palette: [.amber, .crimson, .azure],   // fewer colours is easier
    allowedPatterns: [.random, .spiral, .circle],
    speedScale: 1.2,                       // × global fall speed
    creationScale: 1.1,                    // × spawn frequency
    rampSeconds: 200,                      // time to reach max difficulty
    rows: 6,                               // tighter board
    preplacedBlocks: [                     // start with a shape to dig out
        .init(side: 1, color: .amber),
        .init(side: 1, color: .crimson),
    ],
    themeName: "midnight",
    seed: 20_251_206                       // fixed seed = same waves every try
)
```

Objectives available today: `.endless`, `.reachScore`, `.clearBlocks`,
`.survive(seconds:)`, `.scoreWithinTime(score:seconds:)`. Add a case to
`LevelObjective` and handle it in `GameEngine.checkObjective()` to invent more.

Prefer data over code? Drop a `Levels.json` into the bundle with an array of
the same shape and it takes over from `builtIn` — no rebuild needed to retune.

### Changing how it looks

Add a `Theme` to `Theme.all` and point a level's `themeName` at it. Nothing
else needs to change; `BlockColor` is an identity, not a colour, so the
simulation and the tests are untouched.

### Adding sound

`AudioManager` looks for `land`, `clear`, `combo`, `rotate`, `levelComplete`,
`gameOver` and `music` in a `Sounds` folder in the bundle (`.wav`, `.m4a`,
`.mp3`, `.caf` or `.aiff`). Until a file exists the call is a no-op, so you can
drop audio in one file at a time. Effects use a four-deep player pool so rapid
clears do not cut each other off, and the session category is `ambient`, so the
game never stops the player's own music.

### Tuning game feel

`Tunables` holds every constant — board size, fall speed, combo window,
difficulty ceiling, rotation cooldown. A level can override a handful of them;
everything else is global.

## Tests

`HoneycombTests` uses Swift Testing. The suites are:

- **Match resolver** — group sizes, wrapping from side 5 to side 0, and that
  diagonals deliberately do *not* connect
- **Hex board** — rotation wrapping, the rotation cooldown, stack spacing,
  overflow detection
- **Game engine** — the `n² × combo` score formula, clearing, overflow, every
  objective type, pause, the stall clamp, event emission
- **Wave generator** — seeded determinism, lane and palette validity, the
  difficulty cap and the spawn-interval floor
- **Board geometry** — centring, scaling, and that `rows` rows exactly fill the
  board

## Credits and licence

Game design by the Hextris authors: Logan Engstrom, Garrett Finucane, Noah
Moroze and Michael Yang. This iOS implementation is released under the **GNU
General Public License v3.0**, the same licence as the original.

Read [NOTICE.md](NOTICE.md) before putting this on the App Store — GPL v3 and
the App Store terms are generally held to be incompatible.
