import Foundation

/// What kind of cell this is. Deliberately an identity rather than a colour —
/// the actual pigment lives in `Theme`, so a re-skin never reaches the rules.
public enum CellColor: Int, CaseIterable, Codable, Sendable, Hashable {
    case honey
    case rose
    case dusk
    case leaf

    /// A stable key for asset catalogues and sound file names.
    public var name: String {
        switch self {
        case .honey: return "honey"
        case .rose:  return "rose"
        case .dusk:  return "dusk"
        case .leaf:  return "leaf"
        }
    }
}
