import Foundation

/// The short-lived things drawn on top of the game: shockwaves, shards and
/// flashes, the spectrum meter, plus the beat they pulse to.
///
/// Effects watch the engine but never change it, so they can be as loud as
/// you like without touching how the game plays. Positions are in the
/// engine's logical units (origin at the hub); times are in seconds.
public final class Effects {

    public enum Side: Sendable { case left, right }

    /// What a screen flash is tinted with.
    public enum Tint: Equatable, Sendable {
        case cell(CellColor)
        case white
        case danger
    }

    public struct Particle {
        public var x: Double, y: Double
        public var vx: Double, vy: Double
        public var life: Double, maxLife: Double
        public var size: Double
        /// `nil` draws white.
        public var color: CellColor?
        public var fraction: Double { max(0, life / maxLife) }
    }

    /// A hexagonal ring travelling outward from the hub.
    public struct Ring {
        public var radius: Double
        public var speed: Double
        public var life: Double, maxLife: Double
        public var width: Double
        /// `nil` uses the theme's accent.
        public var color: CellColor?
        /// Multiplies the ring's opacity.
        public var strength: Double
        /// Seconds before it appears, for staggered rings.
        public var delay: Double = 0
        public var fraction: Double { max(0, life / maxLife) }
    }

    /// A small expanding ring where a cell lands.
    public struct Spark {
        public var x: Double, y: Double
        public var life: Double, maxLife: Double
        public var color: CellColor
        public var fraction: Double { max(0, life / maxLife) }
    }

    // MARK: State

    /// Bars of a mock spectrum analyser, 0...1, low frequencies first. They
    /// are not a real FFT of the output — the music is known in advance, so
    /// the bars are driven by the beat, by how hard the run is pushing, and
    /// by what the player just did, which reads as *more* musical than an
    /// analyser would.
    public private(set) var spectrum: [Double]
    /// The colour the bars lean towards: whatever cleared last.
    public private(set) var spectrumTint: CellColor?

    public private(set) var particles: [Particle] = []
    public private(set) var rings: [Ring] = []
    public private(set) var sparks: [Spark] = []

    public private(set) var leftFlash = 0.0
    public private(set) var rightFlash = 0.0
    public private(set) var hubFlash = 0.0
    public private(set) var screenFlash = 0.0
    public private(set) var tint: Tint = .white
    /// Kicks the whole comb a little larger for an instant.
    public private(set) var punch = 0.0
    /// Brightens the glow behind the comb after a clear.
    public private(set) var bloom = 0.0
    /// 0...1, eased: how close the fullest face is to overflowing.
    public private(set) var danger = 0.0
    /// 0...1, eased in after a loss: drains the colour from the board.
    public private(set) var failure = 0.0
    /// The direction of the last turn: +1 anticlockwise, -1 clockwise.
    public private(set) var lastTurn = 0
    /// Where the music is. Set every frame by the controller.
    public var beat: BeatPosition = .zero

    public let particleLimit = 420

    public static let spectrumBands = 26

    /// Energy the player put in, spread across the bars and decaying.
    private var impulse = 0.0
    /// How hard the run is pushing, eased. Read from the engine each frame.
    private var drive = 0.0
    private var driveTarget = 0.0
    /// Seconds since the effects were made, for the bars' slow wander.
    private var clock = 0.0
    /// Fixed per-band weights, so each bar has a character of its own.
    private let bandPhase: [Double]
    private let bandWeight: [Double]

    private var burst: Set<UUID> = []
    private var dangerTarget = 0.0
    private var failureTarget = 0.0
    private var rng: UInt64

    public init(seed: UInt64 = 0x5EED_F00D) {
        rng = seed == 0 ? 1 : seed
        spectrum = [Double](repeating: 0, count: Self.spectrumBands)
        let tables = Self.bandTables(seed: seed)
        bandPhase = tables.phases
        bandWeight = tables.weights
    }

    // MARK: Input

    /// The tapped side lights up whether or not the turn was accepted, so
    /// every touch is answered.
    public func tap(_ side: Side) {
        switch side {
        case .left:  leftFlash = 1
        case .right: rightFlash = 1
        }
        impulse = max(impulse, 0.3)
    }

    public func handle(_ event: GameEvent, engine: GameEngine) {
        let balance = engine.balance
        switch event {
        case .turned(let steps):
            hubFlash = 1
            impulse = max(impulse, 0.34)
            punch = max(punch, 0.35)
            rings.append(Ring(radius: balance.hubRadius, speed: 560, life: 0.32, maxLife: 0.32,
                              width: 2, color: nil, strength: 0.55))
            lastTurn = steps > 0 ? 1 : -1

        case .cellLanded(let lane):
            let face = engine.comb.face(forEntryLane: lane)
            guard engine.comb.stacks.indices.contains(face),
                  let cell = engine.comb.stacks[face].max(by: { $0.impact < $1.impact }) else { return }
            let reach = cell.distance + balance.cellDepth
            let (x, y) = Self.point(angle: cell.angle, reach: reach)
            impulse = max(impulse, 0.28)
            sparks.append(Spark(x: x, y: y, life: 0.32, maxLife: 0.32, color: cell.color))
            emit(count: 5, around: (x, y), heading: cell.angle, spread: 80,
                 speed: 30...90, life: 0.25...0.45, size: 1.2...2.4, color: cell.color)

        case let .clusterCleared(count, chain, color):
            let strength = min(1, 0.55 + 0.12 * Double(chain) + 0.04 * Double(count))
            rings.append(Ring(radius: balance.hubRadius, speed: 640, life: 0.6, maxLife: 0.6,
                              width: 3 + Double(min(chain, 5)), color: color, strength: strength))
            if chain > 1 {
                rings.append(Ring(radius: balance.hubRadius, speed: 520, life: 0.55, maxLife: 0.55,
                                  width: 2, color: nil, strength: 0.7, delay: 0.09))
            }
            tint = .cell(color)
            spectrumTint = color
            impulse = min(1.4, max(impulse, 0.6 + 0.12 * Double(chain) + 0.03 * Double(count)))
            screenFlash = max(screenFlash, min(0.32, 0.09 + 0.05 * Double(chain)))
            bloom = 1
            hubFlash = 1
            punch = max(punch, min(1, 0.55 + 0.12 * Double(chain)))

        case .chainLapsed:
            break

        case .levelCleared:
            tint = .white
            spectrumTint = nil
            impulse = 1.4
            screenFlash = 0.55
            bloom = 1
            punch = 1
            for i in 0..<3 {
                rings.append(Ring(radius: balance.hubRadius, speed: 700, life: 0.8, maxLife: 0.8,
                                  width: 4, color: nil, strength: 1, delay: Double(i) * 0.14))
            }
            for (i, color) in CellColor.allCases.enumerated() {
                emit(count: 40, around: (0, 0), heading: Double(i) * 90, spread: 360,
                     speed: 160...520, life: 0.8...1.6, size: 1.6...3.6, color: color)
            }

        case .runFailed:
            tint = .danger
            impulse = 1.2
            screenFlash = 0.45
            punch = 0.8
            rings.append(Ring(radius: balance.hubRadius, speed: 480, life: 0.7, maxLife: 0.7,
                              width: 5, color: .rose, strength: 1))
        }
    }

    // MARK: Per frame

    /// Reads the engine for things events do not carry: which cells just
    /// started dissolving, how full the fullest face is.
    public func sync(with engine: GameEngine) {
        let balance = engine.balance
        var dissolving: Set<UUID> = []
        let chain = min(engine.chain, 5)
        for stack in engine.comb.stacks {
            for cell in stack where cell.phase == .dissolving {
                dissolving.insert(cell.id)
                guard !burst.contains(cell.id) else { continue }
                let reach = cell.distance + balance.cellDepth / 2
                let centre = Self.point(angle: cell.angle, reach: reach)
                emit(count: 9 + 3 * chain, around: centre, heading: cell.angle, spread: 110,
                     speed: 70...(220 + 30 * Double(chain)), life: 0.45...0.9,
                     size: 1.6...(3.4 + 0.3 * Double(chain)), color: cell.color)
                emit(count: 2 + chain, around: centre, heading: cell.angle, spread: 60,
                     speed: 120...260, life: 0.2...0.4, size: 1...2, color: nil)
            }
        }
        burst = dissolving

        driveTarget = min(1, engine.phase == .playing ? 0.25 + 0.75 * engine.intensity : 0)

        let fullest = engine.comb.stacks.map(\.count).max() ?? 0
        if engine.phase == .failed {
            dangerTarget = 1
        } else if fullest >= balance.rows - 1 {
            dangerTarget = 1
        } else if fullest >= balance.rows - 2 {
            dangerTarget = 0.35
        } else {
            dangerTarget = 0
        }
        failureTarget = engine.phase == .failed ? 1 : 0
    }

    public func advance(seconds dt: Double) {
        guard dt > 0 else { return }

        for i in particles.indices {
            particles[i].x += particles[i].vx * dt
            particles[i].y += particles[i].vy * dt
            let drag = exp(-3.2 * dt)
            particles[i].vx *= drag
            particles[i].vy *= drag
            particles[i].life -= dt
        }
        particles.removeAll { $0.life <= 0 }

        for i in rings.indices {
            if rings[i].delay > 0 {
                rings[i].delay -= dt
                continue
            }
            rings[i].radius += rings[i].speed * dt
            rings[i].speed *= exp(-1.6 * dt)
            rings[i].life -= dt
        }
        rings.removeAll { $0.life <= 0 }

        for i in sparks.indices { sparks[i].life -= dt }
        sparks.removeAll { $0.life <= 0 }

        advanceSpectrum(dt: dt)

        leftFlash *= exp(-7 * dt)
        rightFlash *= exp(-7 * dt)
        hubFlash *= exp(-6 * dt)
        screenFlash *= exp(-5 * dt)
        punch *= exp(-9 * dt)
        bloom *= exp(-2.5 * dt)
        danger += (dangerTarget - danger) * (1 - exp(-3 * dt))
        failure += (failureTarget - failure) * (1 - exp(-2 * dt))
    }

    /// Drops everything transient, for a fresh run.
    public func reset() {
        particles.removeAll()
        rings.removeAll()
        sparks.removeAll()
        burst.removeAll()
        leftFlash = 0; rightFlash = 0; hubFlash = 0
        screenFlash = 0; punch = 0; bloom = 0
        impulse = 0; drive = 0; driveTarget = 0
        spectrumTint = nil
        for i in spectrum.indices { spectrum[i] = 0 }
        danger = 0; failure = 0
        dangerTarget = 0; failureTarget = 0
    }

    /// Drives the bars. Lows follow the kick, highs follow the off-beat hats,
    /// and whatever the player just did pushes the whole band up at once —
    /// fast to rise, slow to fall, the way a real meter behaves.
    private func advanceSpectrum(dt: Double) {
        clock += dt
        drive += (driveTarget - drive) * (1 - exp(-1.6 * dt))
        impulse *= exp(-5.5 * dt)

        let bands = spectrum.count
        guard bands > 0 else { return }
        let kick = beat.pulse
        let eighth = (beat.phase * 2).truncatingRemainder(dividingBy: 1)
        let hat = exp(-eighth * 9)
        let floorLevel = 0.05 + 0.1 * drive

        for b in 0..<bands {
            let f = bands > 1 ? Double(b) / Double(bands - 1) : 0
            let low = pow(1 - f, 1.7)
            let high = pow(f, 1.2)
            let mid = 1 - abs(f - 0.45) * 1.8
            var target = floorLevel
            target += (0.45 + 0.35 * drive) * low * kick
            target += (0.12 + 0.4 * drive) * high * hat
            target += 0.18 * max(0, mid) * (0.5 + 0.5 * sin(clock * 2.3 + bandPhase[b]))
            target += impulse * (0.45 + 0.55 * bandWeight[b]) * (0.55 + 0.45 * (1 - abs(f - 0.5) * 2))
            target += 0.25 * danger * low
            target = min(1.35, max(0, target))
            let rate = target > spectrum[b] ? 30.0 : 7.5
            spectrum[b] += (target - spectrum[b]) * (1 - exp(-rate * dt))
        }
    }

    // MARK: Helpers

    /// Engine angles point clockwise from straight up.
    static func point(angle degrees: Double, reach: Double) -> (Double, Double) {
        let radians = degrees * .pi / 180
        return (sin(radians) * reach, -cos(radians) * reach)
    }

    private func emit(count: Int,
                      around centre: (Double, Double),
                      heading: Double,
                      spread: Double,
                      speed: ClosedRange<Double>,
                      life: ClosedRange<Double>,
                      size: ClosedRange<Double>,
                      color: CellColor?) {
        let room = particleLimit - particles.count
        guard room > 0 else { return }
        for _ in 0..<min(count, room) {
            let angle = heading + (random() - 0.5) * spread
            let (dx, dy) = Self.point(angle: angle, reach: 1)
            let v = lerp(speed, random())
            let span = lerp(life, random())
            particles.append(Particle(x: centre.0 + (random() - 0.5) * 8,
                                      y: centre.1 + (random() - 0.5) * 8,
                                      vx: dx * v, vy: dy * v,
                                      life: span, maxLife: span,
                                      size: lerp(size, random()),
                                      color: color))
        }
    }

    private func lerp(_ range: ClosedRange<Double>, _ t: Double) -> Double {
        range.lowerBound + (range.upperBound - range.lowerBound) * t
    }

    /// The bars' fixed character, drawn once from the same seed so a given
    /// `Effects` always looks the same.
    private static func bandTables(seed: UInt64) -> (phases: [Double], weights: [Double]) {
        var state = seed == 0 ? 1 : seed
        func next() -> Double {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return Double(state >> 11) / Double(1 << 53)
        }
        var phases: [Double] = []
        var weights: [Double] = []
        for _ in 0..<spectrumBands {
            phases.append(next() * 2 * .pi)
            weights.append(next())
        }
        return (phases, weights)
    }

    /// xorshift: cheap, and seeded so tests see the same bursts every time.
    private func random() -> Double {
        rng ^= rng << 13
        rng ^= rng >> 7
        rng ^= rng << 17
        return Double(rng >> 11) / Double(1 << 53)
    }
}
