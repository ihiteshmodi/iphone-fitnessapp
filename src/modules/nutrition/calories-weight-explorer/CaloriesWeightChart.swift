import Foundation

/// What one day's calories were made of: the plan (or default) and the extras added on top.
public struct CalorieBreakdown: Equatable, Sendable {
    public let total: Double?
    public let planned: Double?
    public let extra: Double?
    public let extraCount: Int

    public init(total: Double?, planned: Double?, extra: Double?, extraCount: Int) {
        self.total = total
        self.planned = planned
        self.extra = extra
        self.extraCount = extraCount
    }
}

/// Which weigh-in goes with a day: the same day's, or the next morning's (food eaten on Tuesday shows up on Wednesday's scale).
public enum WeightAlignment: Equatable, Sendable { case sameDay, nextDay }

public enum CaloriesWeightMode: Equatable, Sendable {
    /// Total, planned and extra calories, all on one calorie scale.
    case totalPlannedExtra
    /// Only the extra calories, scaled on their own, with a dot on each day extra food was logged.
    case extraOnly
}

public enum CaloriesWeightLine: Equatable, Sendable { case total, planned, extra, weight }

public struct CaloriesWeightPoint: Identifiable, Equatable, Sendable {
    public let date: ISODate
    public let breakdown: CalorieBreakdown
    public let weightKg: Double?
    public var id: String { date.string }
    public var hasExtras: Bool { breakdown.extraCount > 0 }
}

/// The draggable calories-and-weight chart as numbers: each line is stretched between its own lowest and highest value (0...1),
/// except the three calorie lines, which share one scale so that Extra stays small next to Total.
public struct CaloriesWeightChart: Equatable, Sendable {
    public let points: [CaloriesWeightPoint]
    public let mode: CaloriesWeightMode

    public init(days: [(ISODate, CalorieBreakdown)], weights: [ISODate: Double], alignment: WeightAlignment, mode: CaloriesWeightMode) {
        self.mode = mode
        points = days.map { date, breakdown in
            let weightDay = alignment == .sameDay ? date : date.adding(days: 1)
            return CaloriesWeightPoint(date: date, breakdown: breakdown, weightKg: weights[weightDay])
        }
    }

    public var visibleLines: [CaloriesWeightLine] {
        mode == .totalPlannedExtra ? [.total, .planned, .extra, .weight] : [.extra, .weight]
    }

    /// One value per day, 0...1; nil where the day has no number.
    public func line(_ line: CaloriesWeightLine) -> [Double?] {
        let raw = points.map { value(of: line, in: $0) }
        let basis: [Double]
        switch line {
        case .weight: basis = raw.compactMap { $0 }
        case .total, .planned, .extra:
            let lines: [CaloriesWeightLine] = mode == .totalPlannedExtra ? [.total, .planned, .extra] : [.extra]
            basis = lines.flatMap { kind in points.compactMap { value(of: kind, in: $0) } }
        }
        guard let low = basis.min(), let high = basis.max() else { return raw.map { _ in nil } }
        return raw.map { value in
            guard let value else { return nil }
            return high > low ? (value - low) / (high - low) : 0.5
        }
    }

    private func value(of line: CaloriesWeightLine, in point: CaloriesWeightPoint) -> Double? {
        switch line {
        case .total: return point.breakdown.total
        case .planned: return point.breakdown.planned
        case .extra: return point.breakdown.extra
        case .weight: return point.weightKg
        }
    }
}
