import Foundation

/// Where a zone minute came from. Order here is the order of the tick boxes, the stacked bar and the legend.
public enum ZoneSourceCategory: String, CaseIterable, Equatable, Sendable {
    case strength, outsideWorkouts, postMealWalk, detectedCardio, cardio

    public static func of(_ session: WorkoutSessionRecord) -> ZoneSourceCategory {
        if session.kind == .lifting { return .strength }
        if session.sport == DetectedActivityKind.postMealWalk.sport { return .postMealWalk }
        // Sessions confirmed from a detected heart-rate rise are saved with an "auto-" id.
        return session.id.hasPrefix("auto-") ? .detectedCardio : .cardio
    }

    /// The types a sheet offers to tick. "Cardio / HIIT" shows only when there is other cardio, or to tick it back on.
    public static func offered(rows: [WeeklyZoneContribution], excluded: Set<ZoneSourceCategory>) -> [ZoneSourceCategory] {
        allCases.filter { category in
            category != .cardio || excluded.contains(.cardio) || rows.contains { $0.category == .cardio }
        }
    }

    public var title: String {
        switch self {
        case .strength: return "Strength"
        case .outsideWorkouts: return "Outside workouts"
        case .postMealWalk: return "Post-Meal Walk"
        case .detectedCardio: return "Detected cardio"
        case .cardio: return "Cardio / HIIT"
        }
    }

    /// Emerald, slate grey, bright blue, pink, violet.
    public var colorHex: UInt32 {
        switch self {
        case .strength: return 0x2EE887
        case .outsideWorkouts: return 0x64748B
        case .postMealWalk: return 0x4DA3FF
        case .detectedCardio: return 0xF472B6
        case .cardio: return 0xA78BFA
        }
    }
}

/// One card of Summarize by Category.
public struct ZoneCategorySummary: Identifiable, Equatable, Sendable {
    public var id: ZoneSourceCategory { category }
    public let category: ZoneSourceCategory
    public let entries: Int
    public let minutes: Int
    public let avgHr: Int?
    public let peakHr: Int?

    public var text: String {
        let avg = avgHr.map(String.init) ?? "—"
        let peak = peakHr.map(String.init) ?? "—"
        return "\(category.title) (\(entries) \(entries == 1 ? "entry" : "entries")) · \(minutes) min · Avg \(avg) · Peak \(peak)"
    }
}

/// A run of days the sheet shows. An end before the start is pulled back to the start.
public struct ZoneDateRange: Equatable, Sendable {
    public let start: ISODate
    public let end: ISODate

    public init(start: ISODate, end: ISODate) {
        self.start = start
        self.end = max(start, end)
    }

    /// The window that holds `today` under the configured weekly window.
    public static func current(window: WeeklyWindowConfig, today: ISODate) -> ZoneDateRange {
        let span = window.resolve(asOf: today)
        return ZoneDateRange(start: span.startDay, end: span.endDay)
    }

    public var dayCount: Int { end.days(since: start) + 1 }
    public var shortLabel: String { "\(start.string.suffix(5)) → \(end.string.suffix(5))" }
    public var fullLabel: String { "\(start.string) → \(end.string)" }

    public func previous() -> ZoneDateRange { shifted(by: -dayCount) }
    public func next() -> ZoneDateRange { shifted(by: dayCount) }

    /// Next is offered only for a range that is already over.
    public func canStepForward(today: ISODate) -> Bool { end < today }

    private func shifted(by days: Int) -> ZoneDateRange {
        ZoneDateRange(start: start.adding(days: days), end: end.adding(days: days))
    }
}

public struct ZoneLinePoint: Equatable, Sendable {
    public let day: ISODate
    public let runningTotal: Int
    /// True for the dot of a logged session; false for the start and end of the line.
    public let isSession: Bool
    /// Where the session came from (nil for the start and end of the line).
    public let category: ZoneSourceCategory?
}

public struct ZoneCategoryShare: Equatable, Sendable {
    public let category: ZoneSourceCategory
    public let minutes: Int
    /// Whole percent; the shares of one range add up to exactly 100.
    public let percent: Int

    public var legend: String { "\(category.title) \(percent)% (\(minutes)m)" }
}

/// Everything the weekly zone detail sheets draw, computed without any view.
public struct ZoneDetailModel: Equatable, Sendable {
    public let focus: ZoneSlot
    public let range: ZoneDateRange
    public let totalMinutes: Int
    public let targetMinutes: Int
    public let linePoints: [ZoneLinePoint]
    public let shares: [ZoneCategoryShare]
    public let countedRows: [WeeklyZoneContribution]
    public let excluded: Set<ZoneSourceCategory>

    /// One summary per ticked type that has minutes, with the average weighted by minutes.
    public var summaries: [ZoneCategorySummary] {
        ZoneSourceCategory.allCases.compactMap { category in
            let rows = countedRows.filter { $0.category == category && $0.minutes > 0 }
            guard !rows.isEmpty else { return nil }
            let withAvg = rows.compactMap { row in row.avgHr.map { (bpm: $0, minutes: row.minutes) } }
            let avgMinutes = withAvg.reduce(0) { $0 + $1.minutes }
            let avg = avgMinutes > 0
                ? Int((Double(withAvg.reduce(0) { $0 + $1.bpm * $1.minutes }) / Double(avgMinutes)).rounded())
                : nil
            return ZoneCategorySummary(category: category, entries: rows.count, minutes: rows.reduce(0) { $0 + $1.minutes },
                                       avgHr: avg, peakHr: rows.compactMap(\.peakHr).max())
        }
    }

    public var targetMet: Bool { totalMinutes >= targetMinutes }
    public var isEmpty: Bool { totalMinutes == 0 }
    public var header: String { "\(totalMinutes) of \(targetMinutes) min · \(range.shortLabel)" }
    public var legend: [String] { shares.map(\.legend) }
    public var emptyMessage: String {
        excluded.isEmpty ? "No \(focus.title) minutes logged in this range" : "No ticked activity has minutes in this range"
    }

    public static func build(focus: ZoneSlot, range: ZoneDateRange, rows: [WeeklyZoneContribution],
                             excluded: Set<ZoneSourceCategory> = []) -> ZoneDetailModel {
        let counted = rows.filter { !excluded.contains($0.category) }
        let sorted = counted.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        var running = 0
        var points = [ZoneLinePoint(day: range.start, runningTotal: 0, isSession: false, category: nil)]
        for row in sorted where row.minutes > 0 {
            running += row.minutes
            points.append(ZoneLinePoint(day: row.date, runningTotal: running, isSession: true, category: row.category))
        }
        if points.last?.day != range.end {
            points.append(ZoneLinePoint(day: range.end, runningTotal: running, isSession: false, category: nil))
        }
        let target = Int((Double(focus.weeklyTargetMinutes) * Double(range.dayCount) / 7).rounded())
        return ZoneDetailModel(focus: focus, range: range, totalMinutes: running, targetMinutes: target,
                               linePoints: points, shares: shares(of: sorted), countedRows: counted, excluded: excluded)
    }

    /// Largest-remainder rounding, ties to the earlier category, so the percentages add up to 100.
    static func shares(of rows: [WeeklyZoneContribution]) -> [ZoneCategoryShare] {
        let perCategory = ZoneSourceCategory.allCases.compactMap { category -> (ZoneSourceCategory, Int)? in
            let minutes = rows.filter { $0.category == category }.reduce(0) { $0 + $1.minutes }
            return minutes > 0 ? (category, minutes) : nil
        }
        let total = perCategory.reduce(0) { $0 + $1.1 }
        guard total > 0 else { return [] }
        var percents = perCategory.map { $0.1 * 100 / total }
        let byRemainder = perCategory.indices.sorted {
            let (l, r) = (perCategory[$0].1 * 100 % total, perCategory[$1].1 * 100 % total)
            return l != r ? l > r : $0 < $1
        }
        for index in byRemainder.prefix(100 - percents.reduce(0, +)) { percents[index] += 1 }
        return zip(perCategory, percents).map { ZoneCategoryShare(category: $0.0, minutes: $0.1, percent: $1) }
    }
}

/// Where Avg and Peak heart rate sit on a zone's bpm range; both positions are 0...1 and stay on the track.
public struct ZoneHrTrack: Equatable, Sendable {
    public let label: String
    public let avgPosition: Double
    public let peakPosition: Double
}

/// One session card: its row, the colour category, a fill scaled to the longest session, and the heart-rate track.
public struct ZoneSessionCard: Identifiable, Equatable, Sendable {
    public var id: String { row.id }
    public let row: WeeklyZoneContribution
    public var category: ZoneSourceCategory { row.category }
    public let fill: Double
    public let hrTrack: ZoneHrTrack?

    public static func cards(rows: [WeeklyZoneContribution], focus: ZoneSlot, zones: WhoopTrainingZones) -> [ZoneSessionCard] {
        let longest = max(1, rows.map(\.minutes).max() ?? 1)
        let bounds = focus.bpmRange(zones: zones)
        return rows.map { row in
            var track: ZoneHrTrack?
            if let avg = row.avgHr, let peak = row.peakHr {
                func position(_ bpm: Int) -> Double {
                    min(1, max(0, Double(bpm - bounds.lowerBound) / Double(bounds.upperBound - bounds.lowerBound)))
                }
                track = ZoneHrTrack(label: "\(bounds.lowerBound)–\(bounds.upperBound) bpm", avgPosition: position(avg), peakPosition: position(peak))
            }
            return ZoneSessionCard(row: row, fill: Double(row.minutes) / Double(longest), hrTrack: track)
        }
    }
}
