import Foundation

/// The hexagonal comb: a hub that turns, and the six stacks of cells clinging
/// to its faces.
public final class Comb {

    public let faces = 6

    /// `stacks[face]` runs from the hub outwards.
    public private(set) var stacks: [[Cell]]

    /// How many sixths of a turn the comb has been rotated, 0..<6.
    public private(set) var position = 0

    /// Where the hub points, and where it is heading, in degrees.
    public private(set) var angle: Double = 30
    public private(set) var targetAngle: Double = 30

    /// Elapsed game time in frames, where one frame is 1/60 s.
    public internal(set) var frameCount: Double = 0

    /// A decaying offset applied by the renderer when a cell lands.
    public private(set) var nudge: (dx: Double, dy: Double) = (0, 0)

    private var balance: Balance
    private var lastTurn: Double = -.infinity

    public init(balance: Balance) {
        self.balance = balance
        self.stacks = Array(repeating: [], count: 6)
    }

    public func apply(balance: Balance) {
        self.balance = balance
    }

    // MARK: Turning

    /// Turns the comb by `steps` sixths. Returns `false` if the turn arrived
    /// inside the cooldown and was dropped.
    @discardableResult
    public func turn(by steps: Int) -> Bool {
        guard steps != 0 else { return false }
        let cooldownFrames = balance.turnCooldown * 60
        guard frameCount - lastTurn >= cooldownFrames else { return false }
        lastTurn = frameCount

        position = ((position + steps) % faces + faces) % faces
        let delta = -Double(steps) * 60
        targetAngle += delta
        for stack in stacks {
            for cell in stack { cell.targetAngle += delta }
        }
        return true
    }

    func easeHeading(dt: Double) {
        guard angle != targetAngle else { return }
        let settle = 1 - exp(-balance.turnResponsiveness * dt)
        angle += (targetAngle - angle) * settle
        if abs(targetAngle - angle) < 0.01 { angle = targetAngle }
    }

    // MARK: Landing nudge

    /// A landing cell shoves the comb a little the way it came from.
    func addNudge(lane: Int) {
        let radians = (60 - 60 * Double(lane)) * .pi / 180
        nudge.dx += sin(radians) * balance.nudgeStrength
        nudge.dy -= cos(radians) * balance.nudgeStrength
    }

    func decayNudge(dt: Double) {
        let survival = pow(balance.nudgeDecay, dt)
        nudge.dx *= survival
        nudge.dy *= survival
        if abs(nudge.dx) < 0.01 { nudge.dx = 0 }
        if abs(nudge.dy) < 0.01 { nudge.dy = 0 }
    }

    // MARK: Lodging cells

    /// Which face a cell released down `lane` lands on, given the current turn.
    public func face(forEntryLane lane: Int) -> Int {
        var face = faces - lane + position
        face %= faces
        if face < 0 { face += faces }
        return face
    }

    /// Where the next cell on `face` comes to rest.
    private func restingDistance(onFace face: Int) -> Double {
        guard let top = stacks[face].last else { return balance.hubInradius }
        return top.distance + balance.cellDepth
    }

    /// Settles a travelling cell onto the comb.
    func lodge(_ cell: Cell) {
        let face = face(forEntryLane: cell.entryLane)
        cell.phase = .lodged
        cell.impact = 1
        cell.face = face
        cell.distance = restingDistance(onFace: face)
        cell.needsClusterCheck = true
        stacks[face].append(cell)
        addNudge(lane: cell.entryLane)
    }

    /// Puts a cell straight onto a face with no animation, for level setups.
    func seed(_ cell: Cell, onFace face: Int) {
        cell.phase = .lodged
        cell.face = face
        cell.distance = restingDistance(onFace: face)
        cell.entryProgress = 1
        stacks[face].append(cell)
    }

    // MARK: Travel

    /// Moves a travelling cell inwards, lodging it if it has arrived.
    func advanceTravel(_ cell: Cell, dt: Double) {
        guard cell.phase == .descending, cell.hasEntered else { return }
        let face = face(forEntryLane: cell.entryLane)
        let step = cell.speed * dt
        let floor = restingDistance(onFace: face)

        if cell.distance - step <= floor {
            lodge(cell)
        } else {
            cell.distance -= step
        }
    }

    /// Lets a lodged cell drop into the space a cleared cell left below it.
    func closeGap(face: Int, index: Int, dt: Double) {
        let cell = stacks[face][index]
        guard cell.phase == .lodged else { return }
        let floor = index == 0
            ? balance.hubInradius
            : stacks[face][index - 1].distance + balance.cellDepth
        guard cell.distance > floor else { return }

        let step = cell.speed * dt
        if cell.distance - step <= floor {
            cell.distance = floor
            cell.needsClusterCheck = true
        } else {
            cell.distance -= step
        }
    }

    // MARK: Queries

    @discardableResult
    func discardSpent() -> Int {
        var removed = 0
        for face in stacks.indices {
            let before = stacks[face].count
            stacks[face].removeAll { $0.phase == .spent }
            removed += before - stacks[face].count
        }
        return removed
    }

    /// True once any stack has grown past the rim.
    public var hasOverflowed: Bool {
        stacks.contains { stack in
            stack.filter { $0.phase == .lodged }.count > balance.rows
        }
    }

    public var lodgedCount: Int {
        stacks.reduce(0) { $0 + $1.filter { $0.phase == .lodged }.count }
    }

    public func clear() {
        stacks = Array(repeating: [], count: faces)
        position = 0
        angle = 30
        targetAngle = 30
        frameCount = 0
        lastTurn = -.infinity
        nudge = (0, 0)
    }
}
