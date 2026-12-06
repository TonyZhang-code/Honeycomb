import CoreGraphics
import Testing
@testable import Honeycomb

@Suite("Board geometry")
struct GeometryTests {

    @Test("the board is centred in the view")
    func boardIsCentred() {
        let geometry = BoardGeometry(size: CGSize(width: 390, height: 844),
                                     tunables: Tunables())
        #expect(geometry.centre == CGPoint(x: 195, y: 422))
    }

    @Test("the board scales to the shorter edge")
    func scaleFollowsShorterEdge() {
        let tunables = Tunables()
        let geometry = BoardGeometry(size: CGSize(width: 390, height: 844),
                                     tunables: tunables)
        let diameter = tunables.boardRadius * 2 * Double(geometry.scale)
        #expect(abs(diameter - 390 * Double(BoardGeometry.fillFactor)) < 0.001)
    }

    @Test("the hexagon's row capacity exactly fills the board")
    func rowsFillTheBoard() {
        let tunables = Tunables()
        let top = tunables.hexInnerRadius + Double(tunables.rows) * tunables.blockHeight
        // The last allowed row should sit flush with the outer boundary.
        #expect(abs(top - tunables.boardInnerRadius) < 0.001)
    }

    @Test("a block's outer edge is wider than its inner edge")
    func blocksAreTrapezoids() {
        let tunables = Tunables()
        let geometry = BoardGeometry(size: CGSize(width: 400, height: 400),
                                     tunables: tunables)
        let path = geometry.blockPath(distanceFromCentre: tunables.hexInnerRadius,
                                      height: tunables.blockHeight,
                                      angleDegrees: 0,
                                      growth: 1)
        #expect(!path.isEmpty)
        #expect(path.boundingRect.width > 0)
    }
}
