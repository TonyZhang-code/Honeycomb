import Foundation

/// Finds runs of touching same-coloured cells.
///
/// Two cells touch when they sit on top of one another in a stack, or side by
/// side at the same height on neighbouring faces. Corner-to-corner does not
/// count — that restriction is what makes turning the comb worth thinking
/// about rather than automatic.
public struct ClusterFinder {

    public struct Slot: Hashable {
        public var face: Int
        public var index: Int

        public init(face: Int, index: Int) {
            self.face = face
            self.index = index
        }
    }

    public let minimumCluster: Int

    public init(minimumCluster: Int) {
        self.minimumCluster = minimumCluster
    }

    /// Every slot in the run containing `origin`, or nothing if the run is too
    /// short to clear.
    public func cluster(containing origin: Slot, on comb: Comb) -> Set<Slot> {
        let stacks = comb.stacks
        guard let seed = cell(at: origin, in: stacks), seed.phase == .lodged else { return [] }
        let colour = seed.color

        var found: Set<Slot> = [origin]
        var frontier: [Slot] = [origin]

        while let current = frontier.popLast() {
            for neighbour in touching(current, faces: comb.faces) {
                guard !found.contains(neighbour) else { continue }
                guard let candidate = cell(at: neighbour, in: stacks) else { continue }
                guard candidate.phase == .lodged, candidate.color == colour else { continue }
                found.insert(neighbour)
                frontier.append(neighbour)
            }
        }

        return found.count >= minimumCluster ? found : []
    }

    private func touching(_ slot: Slot, faces: Int) -> [Slot] {
        [
            Slot(face: slot.face, index: slot.index - 1),
            Slot(face: slot.face, index: slot.index + 1),
            Slot(face: (slot.face - 1 + faces) % faces, index: slot.index),
            Slot(face: (slot.face + 1) % faces, index: slot.index),
        ]
    }

    private func cell(at slot: Slot, in stacks: [[Cell]]) -> Cell? {
        guard stacks.indices.contains(slot.face) else { return nil }
        let stack = stacks[slot.face]
        guard stack.indices.contains(slot.index) else { return nil }
        return stack[slot.index]
    }
}
