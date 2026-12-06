import Testing
@testable import Honeycomb

@Suite("Comb")
struct CombTests {

    @Test("turning wraps the position into 0..<6")
    func turningWraps() {
        let comb = Comb(balance: Balance())
        comb.frameCount = 100
        comb.turn(by: -1)
        #expect(comb.position == 5)
    }

    @Test("a turn inside the cooldown is dropped")
    func cooldownDropsRapidTurns() {
        var balance = Balance()
        balance.turnCooldown = 0.5
        let comb = Comb(balance: balance)
        comb.frameCount = 1000
        #expect(comb.turn(by: 1) == true)
        #expect(comb.turn(by: 1) == false)
        comb.frameCount += 60
        #expect(comb.turn(by: 1) == true)
    }

    @Test("the landing face follows the turn")
    func landingFaceFollowsTurn() {
        let comb = Comb(balance: Balance())
        #expect(comb.face(forEntryLane: 0) == 0)
        #expect(comb.face(forEntryLane: 1) == 5)
        comb.frameCount = 1000
        comb.turn(by: 1)
        #expect(comb.face(forEntryLane: 0) == 1)
    }

    @Test("stacks grow outwards one cell depth at a time")
    func stacksGrowOutwards() {
        let balance = Balance()
        let comb = Comb(balance: balance)
        for _ in 0..<3 {
            comb.lodge(Cell(entryLane: 0, color: .honey, speed: 1, distance: 0))
        }
        #expect(comb.stacks[0].map(\.distance) == [
            balance.hubInradius,
            balance.hubInradius + balance.cellDepth,
            balance.hubInradius + balance.cellDepth * 2,
        ])
    }

    @Test("the comb overflows once a stack passes the row limit")
    func overflowDetection() {
        var balance = Balance()
        balance.rows = 3
        let comb = Comb(balance: balance)
        for _ in 0..<3 {
            comb.lodge(Cell(entryLane: 0, color: .honey, speed: 1, distance: 0))
        }
        #expect(comb.hasOverflowed == false)
        comb.lodge(Cell(entryLane: 0, color: .honey, speed: 1, distance: 0))
        #expect(comb.hasOverflowed == true)
    }

    @Test("turning carries the lodged cells with it")
    func turningCarriesCells() {
        let comb = Comb(balance: Balance())
        comb.frameCount = 1000
        comb.lodge(Cell(entryLane: 0, color: .honey, speed: 1, distance: 0))
        let before = comb.stacks[0][0].targetAngle
        comb.turn(by: 1)
        #expect(comb.stacks[0][0].targetAngle == before - 60)
    }

    @Test("the landing nudge decays back to nothing")
    func nudgeDecays() {
        let comb = Comb(balance: Balance())
        comb.lodge(Cell(entryLane: 1, color: .honey, speed: 1, distance: 0))
        #expect(comb.nudge.dx != 0 || comb.nudge.dy != 0)
        for _ in 0..<200 { comb.decayNudge(dt: 1) }
        #expect(comb.nudge.dx == 0)
        #expect(comb.nudge.dy == 0)
    }
}
