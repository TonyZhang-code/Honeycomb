import Foundation

/// Finds groups of touching same-coloured blocks.
///
/// Two blocks touch when they are neighbours in a stack (same side, adjacent
/// index) or side by side at the same height on adjacent sides. Diagonals do
/// not count, which is what makes the hexagon's rotation interesting.
public struct MatchResolver {

    public struct Coordinate: Hashable {
        public var side: Int
        public var index: Int
    }

    public let minimumMatch: Int

    public init(minimumMatch: Int) {
        self.minimumMatch = minimumMatch
    }

    /// Returns every coordinate in the group containing `origin`, or an empty
    /// set if the group is too small to clear.
    public func group(containing origin: Coordinate, on board: HexBoard) -> Set<Coordinate> {
        let stacks = board.stacks
        guard let seed = block(at: origin, in: stacks), seed.phase == .settled else { return [] }
        let color = seed.color

        var found: Set<Coordinate> = [origin]
        var queue: [Coordinate] = [origin]

        while let current = queue.popLast() {
            for neighbour in neighbours(of: current, sides: board.sides) {
                guard !found.contains(neighbour) else { continue }
                guard let candidate = block(at: neighbour, in: stacks) else { continue }
                guard candidate.phase == .settled, candidate.color == color else { continue }
                found.insert(neighbour)
                queue.append(neighbour)
            }
        }

        return found.count >= minimumMatch ? found : []
    }

    private func neighbours(of coordinate: Coordinate, sides: Int) -> [Coordinate] {
        [
            Coordinate(side: coordinate.side, index: coordinate.index - 1),
            Coordinate(side: coordinate.side, index: coordinate.index + 1),
            Coordinate(side: (coordinate.side - 1 + sides) % sides, index: coordinate.index),
            Coordinate(side: (coordinate.side + 1) % sides, index: coordinate.index),
        ]
    }

    private func block(at coordinate: Coordinate, in stacks: [[Block]]) -> Block? {
        guard stacks.indices.contains(coordinate.side) else { return nil }
        let stack = stacks[coordinate.side]
        guard stack.indices.contains(coordinate.index) else { return nil }
        return stack[coordinate.index]
    }
}
