import Testing
@testable import Honeycomb

@Suite("Match resolver")
struct MatchResolverTests {

    private func board(_ layout: [[BlockColor]]) -> HexBoard {
        let board = HexBoard(tunables: Tunables())
        for (side, colors) in layout.enumerated() {
            for color in colors {
                let block = Block(spawnLane: side,
                                  color: color,
                                  speed: 1,
                                  distanceFromCentre: 0,
                                  settled: true)
                board.placeDirectly(block, onSide: side)
            }
        }
        return board
    }

    @Test("two touching blocks are not a match")
    func twoIsNotEnough() {
        let board = board([[.amber, .amber], [], [], [], [], []])
        let resolver = MatchResolver(minimumMatch: 3)
        let group = resolver.group(containing: .init(side: 0, index: 0), on: board)
        #expect(group.isEmpty)
    }

    @Test("three in a vertical stack match")
    func threeInAStack() {
        let board = board([[.amber, .amber, .amber], [], [], [], [], []])
        let resolver = MatchResolver(minimumMatch: 3)
        let group = resolver.group(containing: .init(side: 0, index: 1), on: board)
        #expect(group.count == 3)
    }

    @Test("three across adjacent sides match at the same height")
    func threeAcrossSides() {
        let board = board([[.jade], [.jade], [.jade], [], [], []])
        let resolver = MatchResolver(minimumMatch: 3)
        let group = resolver.group(containing: .init(side: 1, index: 0), on: board)
        #expect(group.count == 3)
    }

    @Test("the group wraps around from side 5 to side 0")
    func wrapsAroundTheHexagon() {
        let board = board([[.azure], [], [], [], [.azure], [.azure]])
        let resolver = MatchResolver(minimumMatch: 3)
        let group = resolver.group(containing: .init(side: 5, index: 0), on: board)
        #expect(group.count == 3)
    }

    @Test("diagonals do not connect")
    func diagonalsDoNotConnect() {
        // Side 0 index 0, side 1 index 1, side 2 index 2: a staircase, which
        // touches only diagonally and so must not clear.
        let board = board([
            [.crimson],
            [.jade, .crimson],
            [.jade, .jade, .crimson],
            [], [], [],
        ])
        let resolver = MatchResolver(minimumMatch: 3)
        let group = resolver.group(containing: .init(side: 0, index: 0), on: board)
        #expect(group.isEmpty)
    }

    @Test("colours other than the seed are excluded")
    func otherColoursExcluded() {
        let board = board([[.amber, .amber, .amber, .azure], [], [], [], [], []])
        let resolver = MatchResolver(minimumMatch: 3)
        let group = resolver.group(containing: .init(side: 0, index: 0), on: board)
        #expect(group.count == 3)
        #expect(!group.contains(.init(side: 0, index: 3)))
    }
}
