import Foundation

/// The logical identity of a block. Actual RGB values live in `Theme`, so a
/// re-skin never touches gameplay code.
public enum BlockColor: Int, CaseIterable, Codable, Sendable, Hashable {
    case amber
    case crimson
    case azure
    case jade

    /// A stable key usable in asset catalogues and sound file names.
    public var name: String {
        switch self {
        case .amber: return "amber"
        case .crimson: return "crimson"
        case .azure: return "azure"
        case .jade: return "jade"
        }
    }
}
