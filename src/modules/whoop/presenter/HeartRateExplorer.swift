import Foundation

public enum HeartRateRange: CaseIterable, Equatable, Sendable {
    case today, sevenDays, thirtyDays

    public var days: Int { self == .today ? 1 : (self == .sevenDays ? 7 : 30) }
    public var title: String { self == .today ? "Today" : (self == .sevenDays ? "7D" : "30D") }
}

public enum HeartRateBin: Int, CaseIterable, Equatable, Sendable {
    case oneMinute = 1, fiveMinutes = 5, fifteenMinutes = 15, thirtyMinutes = 30, oneHour = 60

    public var seconds: Int64 { Int64(rawValue * 60) }
    public var title: String { self == .oneHour ? "1h" : "\(rawValue)m" }
}

public struct HeartRateBinPoint: Identifiable, Equatable, Sendable {
    public let startSec: Int64
    public let avgBpm: Double
    public var id: Int64 { startSec }
}

public struct HeartRateExplorerSeries: Equatable, Sendable {
    public let bins: [HeartRateBinPoint]
    public let averageBpm: Double?
    /// "Today's Average", "7-Day Baseline", "30-Day Baseline" or "Day Average" when zoomed to one day.
    public let averageLabel: String
    /// The personal normal band; nil without enough history.
    public let normalLow: Double?
    public let normalHigh: Double?
}

/// Heart rate from the strap's 1 Hz stream, averaged into bins over today, the last 7 days or the last 30 days.
public enum HeartRateExplorer {
    /// 1m and 5m bins only make sense for one day.
    public static func allowedBins(range: HeartRateRange, zoomedToDay: Bool) -> [HeartRateBin] {
        range == .today || zoomedToDay ? HeartRateBin.allCases : [.fifteenMinutes, .thirtyMinutes, .oneHour]
    }

    public static func series(whoopDb: Database, range: HeartRateRange, bin: HeartRateBin, focusDay: ISODate?, today: ISODate,
                              nowSec: Int64, calendar: Calendar = .current) throws -> HeartRateExplorerSeries {
        let (from, to) = window(range: range, focusDay: focusDay, today: today, nowSec: nowSec, calendar: calendar)
        let offset = Int64(calendar.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(from))))
        let bins = try bins(whoopDb, from: from, to: to, bin: bin, offset: offset)
        let average = try whoopDb.query("SELECT AVG(hr) AS avg_hr FROM decoded_onehz WHERE rec_ts >= ? AND rec_ts < ? AND hr >= 25 AND hr <= 230",
                                        [.int(from), .int(to)]).first?.optionalDouble("avg_hr")

        let history = try self.bins(whoopDb, from: window(range: .thirtyDays, focusDay: nil, today: today, nowSec: nowSec, calendar: calendar).0,
                                    to: nowSec, bin: .fifteenMinutes, offset: offset).map(\.avgBpm)
        var low: Double?, high: Double?
        if history.count >= 2 {
            let mean = history.reduce(0, +) / Double(history.count)
            let deviation = (history.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(history.count)).squareRoot()
            low = mean - deviation
            high = mean + deviation
        }
        let label = focusDay != nil ? "Day Average" : (range == .today ? "Today's Average" : "\(range.days)-Day Baseline")
        return HeartRateExplorerSeries(bins: bins, averageBpm: average, averageLabel: label, normalLow: low, normalHigh: high)
    }

    private static func window(range: HeartRateRange, focusDay: ISODate?, today: ISODate, nowSec: Int64, calendar: Calendar) -> (Int64, Int64) {
        func start(of day: ISODate) -> Int64 { WhoopSubstrateGates.calendarDayBounds(for: day, calendar: calendar)?.dayStartSec ?? nowSec }
        if let focusDay { return (start(of: focusDay), min(nowSec, start(of: focusDay.adding(days: 1)))) }
        return (start(of: today.adding(days: -(range.days - 1))), nowSec)
    }

    /// `offset` is the time zone's distance from UTC, so hour bins start on the local hour even in zones like +5:30.
    private static func bins(_ db: Database, from: Int64, to: Int64, bin: HeartRateBin, offset: Int64) throws -> [HeartRateBinPoint] {
        // A bin needs a handful of samples, so a strap that was off does not draw a point from one stray reading.
        try db.query("""
            SELECT ((rec_ts + ?4) / ?1) AS bucket, AVG(hr) AS avg_hr FROM decoded_onehz
            WHERE rec_ts >= ?2 AND rec_ts < ?3 AND hr >= 25 AND hr <= 230
            GROUP BY ((rec_ts + ?4) / ?1) HAVING COUNT(*) >= 5 ORDER BY bucket
            """, [.int(bin.seconds), .int(from), .int(to), .int(offset)]).compactMap { row in
            row.optionalDouble("avg_hr").map { HeartRateBinPoint(startSec: Int64(row.int("bucket")) * bin.seconds - offset, avgBpm: $0) }
        }
    }
}
