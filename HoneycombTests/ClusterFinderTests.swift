import Testing
@testable import Honeycomb

@Suite("Cluster finder")
struct ClusterFinderTests {

    private func comb(_ layout: [[CellColor]]) -> Comb {
        let comb = Comb(balance: Balance())
        for (face, colours) in layout.enumerated() {
            for colour in colours {
                let cell = Cell(entryLane: (6 - face) % 6,
                                color: colour,
                                speed: 1,
                                distance: 0,
                                lodged: true)
                comb.seed(cell, onFace: face)
            }
        }
        return comb
    }

    private let finder = ClusterFinder(minimumCluster: 3)

    @Test("two touching cells are not a cluster")
    func twoIsNotEnough() {
        let comb = comb([[.honey, .honey], [], [], [], [], []])
        #expect(finder.cluster(containing: .init(face: 0, index: 0), on: comb).isEmpty)
    }

    @Test("three stacked on one face clear")
    func threeInAStack() {
        let comb = comb([[.honey, .honey, .honey], [], [], [], [], []])
        #expect(finder.cluster(containing: .init(face: 0, index: 1), on: comb).count == 3)
    }

    @Test("three side by side at the same height clear")
    func threeAcrossFaces() {
        let comb = comb([[.leaf], [.leaf], [.leaf], [], [], []])
        #expect(finder.cluster(containing: .init(face: 1, index: 0), on: comb).count == 3)
    }

    @Test("a cluster wraps from face 5 round to face 0")
    func wrapsAroundTheComb() {
        let comb = comb([[.dusk], [], [], [], [.dusk], [.dusk]])
        #expect(finder.cluster(containing: .init(face: 5, index: 0), on: comb).count == 3)
    }

    @Test("corner-to-corner cells do not connect")
    func diagonalsDoNotConnect() {
        // A staircase: each cell only touches the next at a corner.
        let comb = comb([
            [.rose],
            [.leaf, .rose],
            [.leaf, .leaf, .rose],
            [], [], [],
        ])
        #expect(finder.cluster(containing: .init(face: 0, index: 0), on: comb).isEmpty)
    }

    @Test("a cluster stops at a different colour")
    func otherColoursExcluded() {
        let comb = comb([[.honey, .honey, .honey, .dusk], [], [], [], [], []])
        let cluster = finder.cluster(containing: .init(face: 0, index: 0), on: comb)
        #expect(cluster.count == 3)
        #expect(!cluster.contains(.init(face: 0, index: 3)))
    }

    @Test("an L-shaped cluster is found whole")
    func lShapeIsConnected() {
        let comb = comb([[.leaf, .leaf], [.leaf], [], [], [], []])
        #expect(finder.cluster(containing: .init(face: 1, index: 0), on: comb).count == 3)
    }
}
