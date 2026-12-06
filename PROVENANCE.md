# Provenance

## Short version

Honeycomb is an original implementation of a hexagon match game. It contains
no code, artwork, audio or text from any other game, and it is released under
the MIT licence.

It is **not** the product of a formal clean-room process. Read on if that
distinction matters to you — and it should, if you are planning a commercial
release.

## The long version

### What happened

This repository started as a deliberate port of
[Hextris](https://github.com/Hextris/hextris) (GPL-3.0). That first version
reimplemented Hextris's behaviour closely: the same board constants, the same
`n² × combo` scoring, the same six wave-generation routines, the same four
colours, the same visual composition. It was a derivative work and was
correctly licensed GPL-3.0.

That version was then discarded and the game was rebuilt around its own
design. The current code shares no constants, no formulas, no algorithms, no
palette and no layout with Hextris. Every file in `Honeycomb/` was rewritten.

### What is deliberately different

| | Hextris | Honeycomb |
|---|---|---|
| Board | 7 rows, hub 87, block 20, flush rings | 6 rows, hub 96, cell 26, cells drawn with a gap |
| Difficulty | unbounded value capped at 35, plus a separate interval decay | a single normalised 0–1 intensity that drives speed and pace together |
| Scoring | `n² × combo` | `10 × n × (1 + 0.5·(n−3)) × (1 + 0.35·(chain−1))` |
| Chain window | fixed, recalculated from the spawn interval | starts at 200 frames and tightens 10 % per link, floored at 90 |
| Wave shapes | random, double, crosswise, spiral, circle, halfCircle | drift, pair, fan, cascade (reverses halfway), bloom (authored layouts), pulse (same face twice) |
| Shape selection | weighted dice roll each time | a shuffled deck dealt without replacement, with a plain cell between shapes |
| Easing | constant angular acceleration | exponential settling |
| Landing feedback | per-lane shake list | one decaying nudge vector |
| Entry animation | block grows from a sliver | cell fades in, then travels |
| Chain indicator | segments draining round the outer hexagon | a ring sweeping around the hub |
| Palette | `#e74c3c #f1c40f #3498db #2ecc71` | amber, mint, coral, cobalt — see `Theme.swift` |
| Structure colours | cool grey and navy | deep violet backdrop, glowing rim and hub |
| Audio | recorded music and effects | none recorded: every note is synthesized in code (`Rhythm/`), beat-synced to the visuals |
| Levels, objectives, themes, progression | none | the whole `LevelDefinition` system |

### What is the same, and why that is fine

The mechanics: a hexagonal hub, six faces, cells arriving from six
directions, turning the hub to line them up, clearing three or more touching
same-coloured cells, losing when a stack grows past the rim.

Game mechanics and rules are ideas, and copyright protects expression rather
than ideas. The geometry is not a choice either — once cells tile the faces of
a hexagon, the trapezoid shape and the `2d/√3` width relationship are forced by
the maths, not by anyone's creativity. US courts have drawn this line in
*Tetris Holding v. Xio Interactive* (2012): the rules were not protected, but
the specific audiovisual expression was. Honeycomb keeps the former and
replaces the latter.

### The honest caveat

A formal clean-room rewrite requires that whoever writes the new code has
never seen the original. That is not what happened here: the same author read
Hextris's source before writing this. Removing the copied expression
substantially reduces the exposure, but it does not produce the clean paper
trail a clean-room process is designed to produce.

**None of this is legal advice.** If you intend to publish Honeycomb
commercially, have a lawyer look at it. If you want certainty rather than a
good-faith argument, the route is a genuine clean room: write a behavioural
specification, hand it to someone who has never seen Hextris, and keep records
of both halves.

### Credit where it is due

Hextris was made by Logan Engstrom, Garrett Finucane, Noah Moroze and Michael
Yang. Honeycomb exists because that game was good enough to want to learn
from. None of its code is here, and its authors have no involvement in or
responsibility for this project.
