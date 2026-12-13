import Foundation

/// Where a value sits relative to the lab's range and the vault's optimal range.
/// Only the two clinical cases mean "outside the lab's range"; suboptimal drift stays inside it.
public enum MarkerStatus: String, Codable, Equatable, CaseIterable {
    case clinicallyLow
    case suboptimalLow
    case optimal
    case suboptimalHigh
    case clinicallyHigh

    public var isClinical: Bool { self == .clinicallyLow || self == .clinicallyHigh }
    public var isSuboptimal: Bool { self == .suboptimalLow || self == .suboptimalHigh }
    public var isLow: Bool { self == .clinicallyLow || self == .suboptimalLow }
    public var isHigh: Bool { self == .clinicallyHigh || self == .suboptimalHigh }

    public var title: String {
        switch self {
        case .clinicallyLow: return "Low · below lab range"
        case .suboptimalLow: return "Suboptimal low"
        case .optimal: return "Optimal"
        case .suboptimalHigh: return "Suboptimal high"
        case .clinicallyHigh: return "High · above lab range"
        }
    }
}
