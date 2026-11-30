import Foundation

public enum WeeklyWindowMode: String, CaseIterable, Codable, Equatable, Sendable {
    case calendarWeek = "calendar_week"
    case rollingDays = "rolling_days"

    public var title: String {
        switch self {
        case .calendarWeek: return "Calendar Week"
        case .rollingDays: return "Rolling Window"
        }
    }
}

public struct WeeklyWindowSpan: Equatable, Sendable {
    public let startDay: ISODate
    public let endDay: ISODate
    public let effectiveEndDay: ISODate
    public let priorStartDay: ISODate
    public let priorEndDay: ISODate
    public let cycleKey: String
    public let headerTitle: String
    public let windowLabel: String
}

/// Resolves weekly date spans for HR Zone targets, 80/20 intensity split, +5% progression cap,
/// 3.0 h/wk strength benchmark, and cycle-scoped banner dismissals.
public struct WeeklyWindowConfig: Codable, Equatable, Sendable {
    public var mode: WeeklyWindowMode
    /// ISO weekday: 1 = Monday ... 7 = Sunday.
    public var startWeekday: Int
    /// Rolling window length in days (`3...28`, default `7`).
    public var rollingDays: Int

    public static let weekdayShortNames = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    public init(
        mode: WeeklyWindowMode = .calendarWeek,
        startWeekday: Int = 1,
        rollingDays: Int = 7
    ) {
        self.mode = mode
        self.startWeekday = min(7, max(1, startWeekday))
        self.rollingDays = min(28, max(3, rollingDays))
    }

    public static func shortWeekdayName(_ isoWeekday: Int) -> String {
        let clamped = min(7, max(1, isoWeekday))
        return weekdayShortNames[clamped - 1]
    }

    public func resolve(asOf day: ISODate) -> WeeklyWindowSpan {
        switch mode {
        case .calendarWeek:
            let offsetFromStart = (day.weekday - startWeekday + 7) % 7
            let start = day.adding(days: -offsetFromStart)
            let end = start.adding(days: 6)
            let priorStart = start.adding(days: -7)
            let priorEnd = start.adding(days: -1)
            let startName = Self.shortWeekdayName(startWeekday)
            let endWeekday = ((startWeekday + 5) % 7) + 1
            let endName = Self.shortWeekdayName(endWeekday)
            let yearPrefix = String(start.string.prefix(4))
            return WeeklyWindowSpan(
                startDay: start,
                endDay: end,
                effectiveEndDay: min(day, end),
                priorStartDay: priorStart,
                priorEndDay: priorEnd,
                cycleKey: "\(yearPrefix)-CW-\(start.string)",
                headerTitle: "\(startName)–\(endName) HR Zone Targets",
                windowLabel: "\(start.string.suffix(5)) → \(end.string.suffix(5))"
            )

        case .rollingDays:
            let n = min(28, max(3, rollingDays))
            let start = day.adding(days: -(n - 1))
            let priorStart = start.adding(days: -n)
            let priorEnd = start.adding(days: -1)
            let bucketIndex = day.days(since: ISODate("2024-01-01")!) / n
            return WeeklyWindowSpan(
                startDay: start,
                endDay: day,
                effectiveEndDay: day,
                priorStartDay: priorStart,
                priorEndDay: priorEnd,
                cycleKey: "ROLL\(n)-\(bucketIndex)",
                headerTitle: "Rolling \(n)d HR Zone Targets",
                windowLabel: "\(start.string.suffix(5)) → \(day.string.suffix(5))"
            )
        }
    }
}
