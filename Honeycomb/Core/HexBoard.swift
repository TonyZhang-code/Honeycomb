import Foundation

/// The rotating hexagon at the centre of the board, plus the six stacks of
/// blocks attached to it.
///
/// `sides` is fixed at 6 but kept as a property so the geometry below reads as
/// maths rather than magic numbers.
public final class HexBoard {

    public let sides = 6

    /// `stacks[side]` is ordered from the hexagon outwards.
    public private(set) var stacks: [[Block]]

    /// How many 60° steps the hexagon has been rotated, 0..<6.
    public private(set) var position = 0

    /// Current and target orientation of the hexagon itself, in degrees.
    public private(set) var angle: Double = 30
    public private(set) var targetAngle: Double = 30
    private var angularVelocity: Double = 0

    /// Elapsed game time in frames (1 frame == 1/60 s of game time).
    public internal(set) var frameCount: Double = 0

    private var tunables: Tunables
    private var lastRotation: Double = -.infinity

    /// Screen shake impulses, consumed by the renderer.
    public private(set) var shakes: [Shake] = []

    public struct Shake {
        public var lane: Int
        public var magnitude: Double
    }

    public init(tunables: Tunables) {
        self.tunables = tunables
        self.stacks = Array(repeating: [], count: 6)
    }

    public func apply(tunables: Tunables) {
        self.tunables = tunables
    }

    // MARK: Rotation

    /// Rotates the hexagon by `steps` sixths of a turn. Positive is one way,
    /// negative the other; the renderer and input layer agree on which.
    /// Returns `false` if the rotation was swallowed by the cooldown.
    @discardableResult
    public func rotate(by steps: Int) -> Bool {
        guard steps != 0 else { return false }
        let now = frameCount
        let cooldownFrames = tunables.rotationCooldown * 60
        guard now - lastRotation >= cooldownFrames else { return false }
        lastRotation = now

        position = ((position + steps) % sides + sides) % sides
        let delta = -Double(steps) * 60
        targetAngle += delta
        for stack in stacks {
            for block in stack { block.targetAngle += delta }
        }
        return true
    }

    func advanceRotation(dt: Double) {
        let acceleration = tunables.angularAcceleration
        if angle > targetAngle {
            angularVelocity -= acceleration * dt
        } else if angle < targetAngle {
            angularVelocity += acceleration * dt
        }
        if abs(angle - targetAngle + angularVelocity) <= abs(angularVelocity) {
            angle = targetAngle
            angularVelocity = 0
        } else {
            angle += angularVelocity
        }
    }

    // MARK: Shakes

    func addShake(lane: Int, magnitude: Double) {
        shakes.append(Shake(lane: lane, magnitude: magnitude))
    }

    /// Decays every shake and returns the combined offset for this frame.
    func consumeShakeOffset(dt: Double) -> (dx: Double, dy: Double) {
        var dx = 0.0
        var dy = 0.0
        for index in shakes.indices {
            let radians = (30 + Double(shakes[index].lane) * 60) * .pi / 180
            dx -= cos(radians) * shakes[index].magnitude
            dy += sin(radians) * shakes[index].magnitude
            shakes[index].magnitude /= 2 * (dt + 0.5)
        }
        shakes.removeAll { $0.magnitude < 1 }
        return (dx, dy)
    }

    // MARK: Attaching blocks

    /// The side a block fired down `lane` lands on, given the current rotation.
    public func landingSide(forSpawnLane lane: Int) -> Int {
        var side = sides - lane + position
        side %= sides
        if side < 0 { side += sides }
        return side
    }

    /// Settles a falling block onto the hexagon.
    func attach(_ block: Block) {
        let side = landingSide(forSpawnLane: block.spawnLane)
        block.phase = .settled
        block.flash = 0.6
        block.attachedSide = side
        block.distanceFromCentre = tunables.hexInnerRadius
            + tunables.blockHeight * Double(stacks[side].count)
        block.needsMatchCheck = true
        stacks[side].append(block)
        addShake(lane: block.spawnLane, magnitude: 4.5)
    }

    /// Drops a block straight onto a side without any animation. Used for
    /// level setups that start with blocks already on the board.
    func placeDirectly(_ block: Block, onSide side: Int) {
        block.phase = .settled
        block.attachedSide = side
        block.distanceFromCentre = tunables.hexInnerRadius
            + tunables.blockHeight * Double(stacks[side].count)
        stacks[side].append(block)
    }

    // MARK: Collision

    /// Moves a falling block inwards and attaches it if it has arrived.
    func resolveFalling(_ block: Block, dt: Double) {
        guard block.phase == .falling else { return }
        let side = landingSide(forSpawnLane: block.spawnLane)
        let step = block.speed * dt
        let restingDistance: Double
        if let top = stacks[side].last {
            restingDistance = top.distanceFromCentre + tunables.blockHeight
        } else {
            restingDistance = tunables.hexInnerRadius
        }

        if block.distanceFromCentre - step <= restingDistance {
            block.distanceFromCentre = restingDistance
            attach(block)
        } else {
            block.distanceFromCentre -= step
        }
    }

    /// Lets a settled block fall into a gap left by a cleared block below it.
    func settleGap(side: Int, index: Int, dt: Double) {
        let block = stacks[side][index]
        guard block.phase == .settled else { return }
        let floor: Double
        if index == 0 {
            floor = tunables.hexInnerRadius
        } else {
            floor = stacks[side][index - 1].distanceFromCentre + tunables.blockHeight
        }
        let step = block.speed * dt
        if block.distanceFromCentre - step <= floor {
            if block.distanceFromCentre > floor {
                block.needsMatchCheck = true
            }
            block.distanceFromCentre = floor
        } else {
            block.distanceFromCentre -= step
        }
    }

    // MARK: Queries

    /// Blocks that have finished fading, to be removed.
    func pruneCleared() -> Int {
        var removed = 0
        for side in stacks.indices {
            let before = stacks[side].count
            stacks[side].removeAll { $0.phase == .gone }
            removed += before - stacks[side].count
        }
        return removed
    }

    /// True when any stack has grown past the outer hexagon.
    public var isOverflowing: Bool {
        for stack in stacks {
            let live = stack.filter { $0.phase == .settled }.count
            if live > tunables.rows { return true }
        }
        return false
    }

    public var settledBlockCount: Int {
        stacks.reduce(0) { $0 + $1.filter { $0.phase == .settled }.count }
    }

    public func reset() {
        stacks = Array(repeating: [], count: sides)
        position = 0
        angle = 30
        targetAngle = 30
        angularVelocity = 0
        frameCount = 0
        lastRotation = -.infinity
        shakes.removeAll()
    }
}
