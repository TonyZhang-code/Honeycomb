import Testing
@testable import Honeycomb

@Suite("Hex board")
struct HexBoardTests {

    @Test("rotation wraps the position into 0..<6")
    func rotationWraps() {
        let board = HexBoard(tunables: Tunables())
        board.frameCount = 100
        board.rotate(by: -1)
        #expect(board.position == 5)
    }

    @Test("a rotation inside the cooldown is ignored")
    func cooldownBlocksRapidRotation() {
        var tunables = Tunables()
        tunables.rotationCooldown = 0.5
        let board = HexBoard(tunables: tunables)
        board.frameCount = 1000
        #expect(board.rotate(by: 1) == true)
        #expect(board.rotate(by: 1) == false)
        board.frameCount += 60
        #expect(board.rotate(by: 1) == true)
    }

    @Test("the landing side follows the hexagon's rotation")
    func landingSideFollowsRotation() {
        let board = HexBoard(tunables: Tunables())
        #expect(board.landingSide(forSpawnLane: 0) == 0)
        #expect(board.landingSide(forSpawnLane: 1) == 5)
        board.frameCount = 1000
        board.rotate(by: 1)
        #expect(board.landingSide(forSpawnLane: 0) == 1)
    }

    @Test("stacks grow outwards by exactly one block height")
    func stacksGrowOutwards() {
        let tunables = Tunables()
        let board = HexBoard(tunables: tunables)
        for _ in 0..<3 {
            let block = Block(spawnLane: 0, color: .amber, speed: 1, distanceFromCentre: 0)
            board.attach(block)
        }
        let distances = board.stacks[0].map(\.distanceFromCentre)
        #expect(distances == [
            tunables.hexInnerRadius,
            tunables.hexInnerRadius + tunables.blockHeight,
            tunables.hexInnerRadius + tunables.blockHeight * 2,
        ])
    }

    @Test("the board overflows once a stack passes the row limit")
    func overflowDetection() {
        var tunables = Tunables()
        tunables.rows = 3
        let board = HexBoard(tunables: tunables)
        for _ in 0..<3 {
            board.attach(Block(spawnLane: 0, color: .amber, speed: 1, distanceFromCentre: 0))
        }
        #expect(board.isOverflowing == false)
        board.attach(Block(spawnLane: 0, color: .amber, speed: 1, distanceFromCentre: 0))
        #expect(board.isOverflowing == true)
    }
}
