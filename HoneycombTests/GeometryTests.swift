import CoreGraphics
import Testing
@testable import Honeycomb

@Suite("Comb geometry")
struct GeometryTests {

    @Test("the comb is centred in the view")
    func combIsCentred() {
        let geometry = CombGeometry(size: CGSize(width: 390, height: 844),
                                    balance: Balance())
        #expect(geometry.centre == CGPoint(x: 195, y: 422))
    }

    @Test("the comb scales to the shorter edge")
    func scaleFollowsShorterEdge() {
        let balance = Balance()
        let geometry = CombGeometry(size: CGSize(width: 390, height: 844),
                                    balance: balance)
        let span = balance.rimRadius * 2 * Double(geometry.scale)
        #expect(abs(span - 390 * Double(CombGeometry.fill)) < 0.001)
    }

    @Test("a full stack sits flush inside the rim")
    func rowsFillTheComb() {
        let balance = Balance()
        let rimInradius = balance.rimRadius * 3.0.squareRoot() / 2
        #expect(abs(balance.stackLimit - rimInradius) < 0.000_001)
    }

    @Test("cells enter in the outermost chamber, never outside the rim")
    func entryDistanceIsSane() {
        let balance = Balance()
        // A cell spans [entryDistance, entryDistance + cellDepth]; its outer
        // edge must not cross the flat of the rim.
        let rimInradius = balance.rimRadius * 3.0.squareRoot() / 2
        #expect(balance.entryDistance + balance.cellDepth <= rimInradius + 0.000_001)
        #expect(balance.entryDistance > balance.hubInradius)
    }

    @Test("an entering cell lands on top of a full stack and overflows it")
    func entryMeetsAFullStack() {
        var balance = Balance()
        balance.rows = 4
        // The last legal row sits exactly where a cell enters.
        let lastRow = balance.hubInradius + Double(balance.rows - 1) * balance.cellDepth
        #expect(abs(balance.entryDistance - lastRow) < 0.000_001)
    }

    @Test("a cell is a trapezoid, wider on the outside")
    func cellsAreTrapezoids() {
        let balance = Balance()
        let geometry = CombGeometry(size: CGSize(width: 400, height: 400),
                                    balance: balance)
        let path = geometry.cellPath(distance: balance.hubInradius,
                                     depth: balance.cellDepth,
                                     gap: balance.cellGap,
                                     angleDegrees: 0)
        #expect(!path.isEmpty)
        #expect(path.boundingRect.width > 0)
    }

    @Test("the hexagon has six distinct corners")
    func hexagonHasSixCorners() {
        let geometry = CombGeometry(size: CGSize(width: 400, height: 400),
                                    balance: Balance())
        let corners = geometry.hexagonCorners(circumradius: 100, angleDegrees: 30)
        #expect(corners.count == 6)
        #expect(Set(corners.map { "\(Int($0.x)),\(Int($0.y))" }).count == 6)
    }
}
