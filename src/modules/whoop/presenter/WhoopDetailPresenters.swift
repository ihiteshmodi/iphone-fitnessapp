import Foundation

// MARK: - Recovery 31-Day Rated Bars, Strain Intraday & Zones, OpenStrap-Style Sleep Hypnogram / Ranges / Overnight Signals, and Hourly Steps

public struct WhoopRecoveryDayBar: Identifiable, Equatable, Sendable {
    public var id: String { date }
    public let date: String
    public let shortLabel: String
    public let score: Int
    public let rating: String   // "Good to go" | "Steady" | "Take it easy"
    public let tone: WhoopHoopTone
}

public struct WhoopRecoveryDetailModel: Equatable, Sendable {
    public let bars31d: [WhoopRecoveryDayBar]
    public let usualLow: Int
    public let usualHigh: Int
}

public struct WhoopIntradayPoint: Identifiable, Equatable, Sendable {
    public let id: Int
    public let label: String
    public let value: Double
    public let detail: String
}

public struct WhoopZoneDurationRow: Identifiable, Equatable, Sendable {
    public let id: Int          // 0..5
    public let title: String
    public let bpmRangeText: String
    public let minutes: Int
    public let pctOfTracked: Int
}

public struct WhoopStrainDetailModel: Equatable, Sendable {
    public let date: ISODate
    public let finalStrain: Double
    public let cumulativeCurve: [WhoopIntradayPoint]
    public let zoneRows: [WhoopZoneDurationRow]
    public let totalTrackedWakeMinutes: Int
}

public struct WhoopHypnogramBlock: Identifiable, Equatable, Sendable {
    public let id: Int
    public let startSec: Int64
    public let endSec: Int64
    public let stage: WhoopSleepStage4
    public let timeLabel: String
}

public struct WhoopStageConfidenceRange: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let pointMinutes: Int
    public let lowMinutes: Int
    public let highMinutes: Int
    public let pctText: String
}

public struct WhoopUsualComparisonRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let tonightText: String
    public let usualRangeText: String
    public let deltaBadge: String
    public let pinPosition: Double      // 0..1 across full bar
    public let usualStartFrac: Double   // 0..1
    public let usualEndFrac: Double     // 0..1
    public let inUsualBand: Bool
}

public struct WhoopSignalBaselineBand: Equatable, Sendable {
    public let median: Double
    public let low: Double
    public let high: Double

    public init(median: Double, low: Double, high: Double) {
        self.median = median
        self.low = low
        self.high = high
    }
}

public struct WhoopSleepDetailModel: Equatable, Sendable {
    public let dayId: String
    public let onsetSec: Int64?
    public let offsetSec: Int64?
    public let inBedMinutes: Int
    public let asleepMinutes: Int
    public let efficiencyPct: Int
    public let hypnogramBlocks: [WhoopHypnogramBlock]
    public let stageRanges: [WhoopStageConfidenceRange]
    public let usualComparisons: [WhoopUsualComparisonRow]
    public let hrSignal: [WhoopIntradayPoint]
    public let hrSummary: String
    public let hrvSignal: [WhoopIntradayPoint]
    public let hrvSummary: String
    public let respSignal: [WhoopIntradayPoint]
    public let respSummary: String
    public let tempSignal: [WhoopIntradayPoint]
    public let tempSummary: String
    public var hrBaselineBand: WhoopSignalBaselineBand? = nil
    public var hrvBaselineBand: WhoopSignalBaselineBand? = nil
    public var respBaselineBand: WhoopSignalBaselineBand? = nil
    public var tempBaselineBand: WhoopSignalBaselineBand? = nil
}

public enum WhoopStepsResolution: String, CaseIterable, Equatable, Sendable {
    case h1 = "1h"
    case m30 = "30m"
    case m15 = "15m"
    case m5 = "5m"
    case m1 = "1m"

    public var bucketMinutes: Int {
        switch self {
        case .h1: return 60
        case .m30: return 30
        case .m15: return 15
        case .m5: return 5
        case .m1: return 1
        }
    }

    public var usesOneHourFocusWindow: Bool {
        self == .m5 || self == .m1
    }
}

public enum WhoopStepsComparisonMode: String, CaseIterable, Equatable, Sendable {
    case selectedVsAll = "selected_vs_all"
    case selectedBreakdown = "selected_breakdown"

    public var title: String {
        switch self {
        case .selectedVsAll: return "Selected vs. All"
        case .selectedBreakdown: return "Selected Zones Breakdown"
        }
    }
}

public struct WhoopStepsTimelineBucket: Identifiable, Equatable, Sendable {
    public let id: Int
    public let startMinuteOfDay: Int
    public let endMinuteOfDay: Int
    public let shortLabel: String
    public let rangeLabel: String
    public let zoneSteps: [Int] // [z0..z5]
    public let walkSteps: Int
    public let runSteps: Int

    public func steps(selectedZones: Set<Int>) -> Int {
        selectedZones.reduce(0) { acc, z in
            guard z >= 0 && z < zoneSteps.count else { return acc }
            return acc + zoneSteps[z]
        }
    }

    public static func groupedInt(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        formatter.locale = Locale(identifier: "en_US")
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    public func readoutText(mode: WhoopStepsComparisonMode, selectedZones: Set<Int>) -> String {
        switch mode {
        case .selectedVsAll:
            let sel = steps(selectedZones: selectedZones)
            let all = steps(selectedZones: Set(0...5))
            return "\(Self.groupedInt(sel)) counted (\(Self.groupedInt(all)) all zones)"
        case .selectedBreakdown:
            let ordered = selectedZones.filter { $0 >= 0 && $0 < zoneSteps.count }.sorted()
            guard !ordered.isEmpty else { return "No zones checked" }
            let totalSel = ordered.reduce(0) { $0 + zoneSteps[$1] }
            let parts: [String] = ordered.map { z in
                let cnt = zoneSteps[z]
                let pct = totalSel > 0 ? Int((Double(cnt) / Double(totalSel) * 100.0).rounded()) : 0
                return "Z\(z): \(Self.groupedInt(cnt)) steps (\(pct)%)"
            }
            return parts.joined(separator: " · ")
        }
    }
}

public struct WhoopHourlyStepsSlot: Identifiable, Equatable, Sendable {
    public var id: Int { hour }
    public let hour: Int
    public let label: String
    public let zoneSteps: [Int] // [z0, z1, z2, z3, z4, z5]
    public let walkSteps: Int
    public let runSteps: Int
    public let rejectedClass0Ticks: Int

    public func steps(selectedZones: Set<Int>) -> Int {
        selectedZones.reduce(0) { acc, z in
            guard z >= 0 && z < zoneSteps.count else { return acc }
            return acc + zoneSteps[z]
        }
    }
}

public struct WhoopStepsDetailModel: Equatable, Sendable {
    public let date: ISODate
    public let hourlySlots: [WhoopHourlyStepsSlot]
    public let zoneTotals: [Int] // [z0..z5]
    public let walkSteps: Int
    public let runSteps: Int
    public let rejectedNonGaitTicks: Int
    public let divisorUsed: Double
    public var minuteZoneTicks: [[Int]] = []
    public var minuteWalkTicks: [Int] = []
    public var minuteRunTicks: [Int] = []

    public func peakActiveHour(selectedZones: Set<Int>) -> Int {
        if let bestSel = hourlySlots.max(by: { $0.steps(selectedZones: selectedZones) < $1.steps(selectedZones: selectedZones) }),
           bestSel.steps(selectedZones: selectedZones) > 0 {
            return bestSel.hour
        }
        if let bestAll = hourlySlots.max(by: { $0.steps(selectedZones: Set(0...5)) < $1.steps(selectedZones: Set(0...5)) }),
           bestAll.steps(selectedZones: Set(0...5)) > 0 {
            return bestAll.hour
        }
        return 8
    }

    public func activeHours(selectedZones: Set<Int>) -> [Int] {
        let matching = hourlySlots.filter { $0.steps(selectedZones: Set(0...5)) > 0 }.map(\.hour)
        return matching.isEmpty ? [peakActiveHour(selectedZones: selectedZones)] : matching
    }

    public func timelineBuckets(resolution: WhoopStepsResolution, focusedHour: Int) -> [WhoopStepsTimelineBucket] {
        let clampedHour = max(0, min(23, focusedHour))
        let windowStartMin = resolution.usesOneHourFocusWindow ? (clampedHour * 60) : 0
        let windowEndMin = resolution.usesOneHourFocusWindow ? (clampedHour * 60 + 60) : 1440
        let stepMin = resolution.bucketMinutes
        let div = max(0.5, divisorUsed)
        func scale(_ ticks: Int) -> Int { Int((Double(ticks) / div).rounded()) }
        func hm(_ minOfDay: Int) -> String {
            String(format: "%02d:%02d", (minOfDay / 60) % 24, minOfDay % 60)
        }

        let hasMinuteGrid = (minuteZoneTicks.count == 1440)
        var out: [WhoopStepsTimelineBucket] = []
        var bucketIdx = 0
        var m = windowStartMin
        while m < windowEndMin {
            let mEnd = min(windowEndMin - 1, m + stepMin - 1)
            var zAcc = [0, 0, 0, 0, 0, 0]
            var wAcc = 0
            var rAcc = 0
            if hasMinuteGrid {
                for curM in m...mEnd {
                    for z in 0..<6 { zAcc[z] += minuteZoneTicks[curM][z] }
                    wAcc += minuteWalkTicks[curM]
                    rAcc += minuteRunTicks[curM]
                }
            } else if resolution == .h1, (m / 60) < hourlySlots.count {
                let slot = hourlySlots[m / 60]
                _ = slot
                return hourlySlots.map { s in
                    WhoopStepsTimelineBucket(
                        id: s.hour,
                        startMinuteOfDay: s.hour * 60,
                        endMinuteOfDay: s.hour * 60 + 59,
                        shortLabel: "\(s.label)",
                        rangeLabel: String(format: "%02d:00–%02d:59", s.hour, s.hour),
                        zoneSteps: s.zoneSteps,
                        walkSteps: s.walkSteps,
                        runSteps: s.runSteps
                    )
                }
            }
            let zScaled = zAcc.map(scale)
            let shortLbl = hm(m)
            let rangeLbl = stepMin == 1 ? hm(m) : "\(hm(m))–\(hm(mEnd))"
            out.append(WhoopStepsTimelineBucket(
                id: bucketIdx,
                startMinuteOfDay: m,
                endMinuteOfDay: mEnd,
                shortLabel: shortLbl,
                rangeLabel: rangeLbl,
                zoneSteps: zScaled,
                walkSteps: scale(wAcc),
                runSteps: scale(rAcc)
            ))
            bucketIdx += 1
            m += stepMin
        }
        return out
    }
}

/// One line of a zone slot's breakdown: a workout (or the time outside workouts on one day) and its minutes in the zones.
public struct WeeklyZoneContribution: Identifiable, Equatable, Sendable {
    public let id: String
    public let date: ISODate
    public let name: String
    public let category: ZoneSourceCategory
    public let avgHr: Int?
    public let peakHr: Int?
    public let minutes: Int
}

public enum WhoopDetailPresenters {
    // MARK: - True Weekly Heart-Rate Zone Minutes (`decoded_onehz` + non-overlapping `workout_sessions`)

    public static func trueWeeklyZoneMinutes(
        whoopDb: Database?,
        fitnessDb: Database?,
        endingOn day: ISODate,
        zones: WhoopTrainingZones,
        slots: ZoneSlots = .builtIn,
        window: WeeklyWindowConfig = WeeklyWindowConfig(),
        calendar: Calendar = .current
    ) throws -> (first: Int, second: Int, windowLabel: String) {
        let breakdown = try weeklyZoneBreakdown(whoopDb: whoopDb, fitnessDb: fitnessDb, endingOn: day, zones: zones, slots: slots,
                                                window: window, calendar: calendar)
        return (breakdown.first.reduce(0) { $0 + $1.minutes }, breakdown.second.reduce(0) { $0 + $1.minutes }, breakdown.windowLabel)
    }

    /// Where each slot's weekly minutes came from: one row per workout (or per day of time outside workouts).
    /// The rows add up to exactly the numbers on the weekly cards.
    public static func weeklyZoneBreakdown(
        whoopDb: Database?,
        fitnessDb: Database?,
        endingOn day: ISODate,
        zones: WhoopTrainingZones,
        slots: ZoneSlots = .builtIn,
        window: WeeklyWindowConfig = WeeklyWindowConfig(),
        calendar: Calendar = .current
    ) throws -> (first: [WeeklyZoneContribution], second: [WeeklyZoneContribution], windowLabel: String) {
        let span = window.resolve(asOf: day)
        let result = try zoneBreakdown(whoopDb: whoopDb, fitnessDb: fitnessDb, from: span.startDay, to: span.effectiveEndDay,
                                       zones: zones, slots: slots, calendar: calendar)
        return (result.first, result.second, span.windowLabel)
    }

    /// The same rows for any run of days (used by the detail sheets to look back or pick a custom range).
    public static func zoneBreakdown(
        whoopDb: Database?,
        fitnessDb: Database?,
        from startDay: ISODate,
        to endQueryDay: ISODate,
        zones: WhoopTrainingZones,
        slots: ZoneSlots = .builtIn,
        calendar: Calendar = .current
    ) throws -> (first: [WeeklyZoneContribution], second: [WeeklyZoneContribution]) {
        let rows = try zoneRows(whoopDb: whoopDb, fitnessDb: fitnessDb, from: startDay, to: endQueryDay, zones: zones,
                                slots: [slots.first, slots.second], calendar: calendar)
        return (rows[0], rows[1])
    }

    /// The rows of each slot, in the order given, from one pass over the strap data.
    public static func zoneRows(
        whoopDb: Database?,
        fitnessDb: Database?,
        from startDay: ISODate,
        to endQueryDay: ISODate,
        zones: WhoopTrainingZones,
        slots: [ZoneSlot],
        calendar: Calendar = .current
    ) throws -> [[WeeklyZoneContribution]] {

        let sessions = try fitnessDb.map { db in
            try WorkoutSessionService(fitnessDb: db).sessions().filter {
                $0.performedOn >= startDay && $0.performedOn <= endQueryDay && $0.endTs != nil
            }
        } ?? []

        struct Minute { let key: Int64; let avg: Double; let peak: Int; let owner: WorkoutSessionRecord? }
        var slotMinutes = [[Minute]](repeating: [], count: slots.count)
        var measuredMinutes = Set<Int64>()

        if let whoopDb,
           let startBounds = WhoopSubstrateGates.calendarDayBounds(for: startDay, calendar: calendar),
           let endBounds = WhoopSubstrateGates.calendarDayBounds(for: endQueryDay, calendar: calendar) {
            // Exclude sleep spans so dream REM spikes never count as Zone 2 cardio
            let sleepSpans = try asleepSpans(whoopDb: whoopDb, from: startDay, to: endQueryDay)

            let hrRows = try whoopDb.query("""
                SELECT (rec_ts / 60) AS min_key, AVG(hr) AS avg_hr, MAX(hr) AS max_hr
                FROM decoded_onehz
                WHERE rec_ts >= ? AND rec_ts < ? AND hr >= 25 AND hr <= 230
                GROUP BY (rec_ts / 60)
                HAVING COUNT(*) >= 15
                ORDER BY min_key
                """, [.int(startBounds.dayStartSec), .int(endBounds.dayEndSec)])

            for r in hrRows {
                guard let avgHr = r.optionalDouble("avg_hr") else { continue }
                let minKey = Int64(r.int("min_key"))
                measuredMinutes.insert(minKey)
                let secMid = minKey * 60 + 30
                guard !sleepSpans.contains(where: { $0.contains(secMid) }) else { continue }
                let z = WorkoutSessionService.zoneIndex(forBpm: Int(avgHr.rounded()), zones: zones)
                guard slots.contains(where: { $0.contains(zone: z) }) else { continue }
                let owner = sessions.first { minKey >= $0.startTs / 60 && minKey <= ($0.endTs ?? $0.startTs) / 60 }
                // Zone 1 is everyday movement, so it counts only during a logged or confirmed session.
                guard z > 1 || owner != nil else { continue }
                let minute = Minute(key: minKey, avg: avgHr, peak: r.optionalInt("max_hr") ?? Int(avgHr.rounded()), owner: owner)
                for index in slots.indices where slots[index].contains(zone: z) { slotMinutes[index].append(minute) }
            }
        }

        struct Accumulator { var date: ISODate; var name: String; var category: ZoneSourceCategory; var minutes = 0; var avgSum = 0.0; var peak: Int? }
        func rows(for minutes: [Minute]) -> [String: Accumulator] {
            var out: [String: Accumulator] = [:]
            for minute in minutes {
                let owner = minute.owner
                let date = owner?.performedOn ?? ISODate(date: Date(timeIntervalSince1970: TimeInterval(minute.key * 60)), timeZone: calendar.timeZone)
                let key = owner.map { "s-\($0.id)" } ?? "o-\(date.string)"
                var acc = out[key] ?? Accumulator(date: date, name: owner.map { $0.sport.isEmpty ? $0.kind.rawValue.capitalized : $0.sport } ?? "Outside workouts",
                                                  category: owner.map(ZoneSourceCategory.of) ?? .outsideWorkouts)
                acc.minutes += 1
                acc.avgSum += minute.avg
                acc.peak = max(acc.peak ?? 0, minute.peak)
                out[key] = acc
            }
            return out
        }
        var accumulated = slotMinutes.map(rows(for:))

        // A logged cardio session the strap has no minutes for still counts, from the zone time stored on the session.
        // One the strap did measure never does, whatever zone its minutes fell in: that would count it twice.
        for s in sessions where s.kind != .lifting {
            let first = s.startTs / 60
            let last = max(first, (s.endTs ?? s.startTs) / 60)
            guard !(first...last).contains(where: measuredMinutes.contains) else { continue }
            let name = s.sport.isEmpty ? s.kind.rawValue.capitalized : s.sport
            for index in slots.indices {
                let minutes = slots[index].seconds(in: s.zoneSeconds) / 60
                guard minutes > 0 else { continue }
                accumulated[index]["s-\(s.id)"] = Accumulator(date: s.performedOn, name: name, category: ZoneSourceCategory.of(s),
                                                              minutes: minutes, avgSum: Double(s.avgHr ?? 0) * Double(minutes), peak: s.maxHr)
            }
        }

        return accumulated.map { rows in
            rows.map { key, acc in
                let avg = acc.avgSum > 0 ? Int((acc.avgSum / Double(acc.minutes)).rounded()) : nil
                return WeeklyZoneContribution(id: key, date: acc.date, name: acc.name, category: acc.category, avgHr: avg, peakHr: acc.peak, minutes: acc.minutes)
            }
            .sorted { ($0.date.string, $0.id) < ($1.date.string, $1.id) }
        }
    }

    /// The time asleep according to the stored night windows of those days: what zone minutes skip. Awake gaps inside
    /// an automatic night stay countable; a night edited by hand is skipped whole.
    private static func asleepSpans(whoopDb: Database, from startDay: ISODate, to endDay: ISODate) throws -> [Range<Int64>] {
        let rows = try whoopDb.query("""
            SELECT window_json, EXISTS (SELECT 1 FROM sleep_override o WHERE o.day_id = d.day_id) AS edited
            FROM day_result d
            WHERE day_id BETWEEN ? AND ?
              AND algo_version = (SELECT MAX(algo_version) FROM day_result x WHERE x.day_id = d.day_id)
            """, [.text(startDay.string), .text(endDay.string)])
        var spans: [Range<Int64>] = []
        for r in rows {
            guard let wj = r.optionalText("window_json"),
                  let obj = (try? JSONSerialization.jsonObject(with: Data(wj.utf8))) as? [String: Any],
                  let onMs = obj["onset_ms"] as? Double,
                  let offMs = obj["offset_ms"] as? Double else { continue }
            var from = Int64(onMs / 1000.0)
            let gaps = r.int("edited") == 0 ? (obj["awake_gaps_ms"] as? [[Double]] ?? []) : []
            for gap in gaps where gap.count == 2 {
                let gapStart = Int64(gap[0] / 1000.0)
                if gapStart > from { spans.append(from..<gapStart) }
                from = max(from, Int64(gap[1] / 1000.0))
            }
            let end = Int64(offMs / 1000.0)
            if end > from { spans.append(from..<end) }
        }
        return spans
    }

    // MARK: - 1. Recovery 31-Day Rated Bars

    public static func buildRecoveryDetail(whoopDb: Database?, upTo day: ISODate) throws -> WhoopRecoveryDetailModel {
        guard let whoopDb else {
            return WhoopRecoveryDetailModel(bars31d: [], usualLow: 40, usualHigh: 70)
        }
        let rows = try whoopDb.query("""
            SELECT date, value FROM metric_series
            WHERE key = 'readiness' AND date <= ? AND value IS NOT NULL
            ORDER BY date ASC
            """, [.text(day.string)])
        let tail = Array(rows.suffix(31))
        let scores = tail.compactMap { $0.optionalDouble("value") }.map { min(100, max(1, Int($0.rounded()))) }
        let sorted = scores.sorted()
        let lo = sorted.isEmpty ? 40 : sorted[max(0, Int(Double(sorted.count - 1) * 0.20))]
        let hi = sorted.isEmpty ? 72 : sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * 0.80))]

        let bars: [WhoopRecoveryDayBar] = tail.compactMap { r in
            guard let v = r.optionalDouble("value") else { return nil }
            let sc = min(100, max(1, Int(v.rounded())))
            let d = r.text("date")
            let rating: String
            let tone: WhoopHoopTone
            if sc >= 67 {
                rating = "Good to go"
                tone = .green
            } else if sc >= 34 {
                rating = "Steady"
                tone = .amber
            } else {
                rating = "Take it easy"
                tone = .red
            }
            return WhoopRecoveryDayBar(date: d, shortLabel: String(d.suffix(5)), score: sc, rating: rating, tone: tone)
        }
        return WhoopRecoveryDetailModel(bars31d: bars, usualLow: lo, usualHigh: hi)
    }

    // MARK: - 2. Strain Intraday Curve & Cardio Zone Time Breakdown

    public static func buildStrainDetail(
        whoopDb: Database?,
        on day: ISODate,
        zones: WhoopTrainingZones,
        rhr: Double = 53.0,
        isFemale: Bool = false,
        calendar: Calendar = .current
    ) throws -> WhoopStrainDetailModel {
        guard let whoopDb, let bounds = WhoopSubstrateGates.calendarDayBounds(for: day, calendar: calendar) else {
            return WhoopStrainDetailModel(date: day, finalStrain: 0, cumulativeCurve: [], zoneRows: [], totalTrackedWakeMinutes: 0)
        }

        // Exclude time asleep
        let sleepSpans = try asleepSpans(whoopDb: whoopDb, from: day, to: day)

        let rows = try whoopDb.query("""
            SELECT (rec_ts / 60) AS min_key, AVG(hr) AS avg_hr
            FROM decoded_onehz
            WHERE rec_ts >= ? AND rec_ts < ? AND hr >= 25 AND hr <= 230
            GROUP BY (rec_ts / 60)
            ORDER BY min_key ASC
            """, [.int(bounds.dayStartSec), .int(bounds.dayEndSec)])

        var zMinutes = [0, 0, 0, 0, 0, 0]
        var exerciseTrimp = 0.0
        var livingTrimp = 0.0
        let maxHr = Double(max(150, zones.maxHrBpm))
        let q = 0.12
        let rQ = q * WhoopReadinessAndStrainEngine.banisterY(q, isFemale: isFemale)

        var bucketStrainByQuarterHour: [Int: Double] = [:]

        for r in rows {
            let minKey = Int64(r.int("min_key"))
            let sec = minKey * 60
            if sleepSpans.contains(where: { $0.contains(sec) }) { continue }
            guard let avgHr = r.optionalDouble("avg_hr") else { continue }
            let bpm = Int(avgHr.rounded())
            let z = WorkoutSessionService.zoneIndex(forBpm: bpm, zones: zones)
            zMinutes[z] += 1

            let x = min(1.0, max(0.0, (avgHr - rhr) / max(20.0, maxHr - rhr)))
            let e = x * WhoopReadinessAndStrainEngine.banisterY(x, isFemale: isFemale) - rQ
            if x >= 0.40 { exerciseTrimp += max(0.0, e) } else { livingTrimp += e }

            let net = exerciseTrimp + max(0.0, livingTrimp)
            let curStrain = WhoopReadinessAndStrainEngine.strainFromNetTrimp(net)
            let qIdx = Int(max(0, min(95, (sec - bounds.dayStartSec) / 900)))
            bucketStrainByQuarterHour[qIdx] = curStrain
        }

        let storedStrain = try whoopDb.query("SELECT value FROM metric_series WHERE date = ? AND key = 'strain'", [.text(day.string)])
            .first?.optionalDouble("value")
        let computedEnd = bucketStrainByQuarterHour.values.max() ?? 0.0
        let finalStrain = max(computedEnd, storedStrain ?? 0.0)

        var curve: [WhoopIntradayPoint] = []
        var running = 0.0
        let scale = (computedEnd > 0.1 && finalStrain > computedEnd) ? (finalStrain / computedEnd) : 1.0
        for qIdx in 0..<96 {
            if let v = bucketStrainByQuarterHour[qIdx] {
                running = max(running, v * scale)
            }
            if running > 0 || !curve.isEmpty {
                let totalMin = qIdx * 15
                let lbl = String(format: "%02d:%02d", totalMin / 60, totalMin % 60)
                curve.append(WhoopIntradayPoint(
                    id: qIdx,
                    label: lbl,
                    value: min(21.0, running),
                    detail: String(format: "%@ · Strain %.1f", lbl, min(21.0, running))
                ))
            }
        }

        let trackedTotal = max(1, zMinutes.reduce(0, +))
        let b = zones.boundsBpm
        let labels: [(Int, String, String)] = [
            (5, "Zone 5 · VO2 Peak", "≥\(b[4]) bpm"),
            (4, "Zone 4 · Threshold", "\(b[3])–\(b[4] - 1) bpm"),
            (3, "Zone 3 · Tempo", "\(b[2])–\(b[3] - 1) bpm"),
            (2, "Zone 2 · Aerobic Base", "\(b[1])–\(b[2] - 1) bpm"),
            (1, "Zone 1 · Light", "\(b[0])–\(b[1] - 1) bpm"),
            (0, "Rest / Below Z1", "<\(b[0]) bpm"),
        ]
        let zRows = labels.map { idx, title, rangeText in
            WhoopZoneDurationRow(
                id: idx,
                title: title,
                bpmRangeText: rangeText,
                minutes: zMinutes[idx],
                pctOfTracked: Int((Double(zMinutes[idx]) / Double(trackedTotal) * 100.0).rounded())
            )
        }

        return WhoopStrainDetailModel(
            date: day,
            finalStrain: finalStrain,
            cumulativeCurve: curve,
            zoneRows: zRows,
            totalTrackedWakeMinutes: zMinutes.reduce(0, +)
        )
    }

    // MARK: - 3. OpenStrap-Style Sleep Detail (Hypnogram + Confidence Ranges + Against Your Usual + 4 Overnight Signals)

    public static func buildSleepDetail(
        whoopDb: Database?,
        dayId: String,
        tempUnit: TemperatureUnitPreference,
        calendar: Calendar = .current
    ) throws -> WhoopSleepDetailModel {
        guard let whoopDb else {
            return WhoopSleepDetailModel(
                dayId: dayId, onsetSec: nil, offsetSec: nil, inBedMinutes: 0, asleepMinutes: 0, efficiencyPct: 0,
                hypnogramBlocks: [], stageRanges: [], usualComparisons: [],
                hrSignal: [], hrSummary: "—", hrvSignal: [], hrvSummary: "—",
                respSignal: [], respSummary: "—", tempSignal: [], tempSummary: "—"
            )
        }

        let analyticsStore = WhoopAnalyticsStore(whoopDb)
        let manualOv = try analyticsStore.sleepOverride(for: dayId)

        var onsetSec: Int64? = manualOv?.startTs
        var offsetSec: Int64? = manualOv?.endTs
        if onsetSec == nil || offsetSec == nil {
            if let wj = try whoopDb.query("SELECT window_json FROM day_result WHERE day_id = ? ORDER BY algo_version DESC LIMIT 1", [.text(dayId)]).first?.optionalText("window_json"),
               let obj = (try? JSONSerialization.jsonObject(with: Data(wj.utf8))) as? [String: Any] {
                if onsetSec == nil, let onMs = obj["onset_ms"] as? Double { onsetSec = Int64(onMs / 1000.0) }
                if offsetSec == nil, let offMs = obj["offset_ms"] as? Double { offsetSec = Int64(offMs / 1000.0) }
            }
        }

        // Load day metrics + 28d history for "Against your usual" & overnight signal personal baseline bands
        let histRows = try whoopDb.query("""
            SELECT date, key, value FROM metric_series
            WHERE date <= ? AND key IN ('tst_min', 'deep_min', 'rem_min', 'light_min', 'efficiency', 'sleep_onset_sec', 'midsleep_sec', 'resp_rate', 'skin_temp_adc', 'rhr', 'rmssd')
            ORDER BY date ASC
            """, [.text(dayId)])
        var byDate: [String: [String: Double]] = [:]
        for r in histRows {
            if let v = r.optionalDouble("value"), v.isFinite {
                byDate[r.text("date"), default: [:]][r.text("key")] = v
            }
        }
        let cur = byDate[dayId] ?? [:]

        if onsetSec == nil, let relOrEpoch = cur["sleep_onset_sec"],
           let dayIso = ISODate(dayId),
           let dayBounds = WhoopSubstrateGates.calendarDayBounds(for: dayIso, calendar: calendar) {
            if relOrEpoch > 1_000_000_000 {
                onsetSec = Int64(relOrEpoch.rounded())
            } else if abs(relOrEpoch) <= 172_800 {
                onsetSec = dayBounds.dayStartSec + Int64(relOrEpoch.rounded())
            }
        }
        if offsetSec == nil, let on = onsetSec, let tst = cur["tst_min"], tst > 0 {
            let effRawGuess = cur["efficiency"] ?? 85.0
            let effFrac = max(0.50, min(1.0, effRawGuess <= 1.05 ? effRawGuess : effRawGuess / 100.0))
            offsetSec = on + Int64(((tst * 60.0) / effFrac).rounded())
        }

        let recalc = manualOv?.recalculatedStages
        let tstMin = recalc?.tstMin ?? Int((cur["tst_min"] ?? Double(max(0, ((offsetSec ?? 0) - (onsetSec ?? 0)) / 60))).rounded())
        let deepMin = recalc?.deepMin ?? Int((cur["deep_min"] ?? 0).rounded())
        let remMin = recalc?.remMin ?? Int((cur["rem_min"] ?? 0).rounded())
        let lightMin = recalc?.lightMin ?? max(0, Int((cur["light_min"] ?? Double(max(0, tstMin - deepMin - remMin))).rounded()))
        let effRaw = cur["efficiency"] ?? 0
        let effPct = recalc?.efficiencyPct ?? Int((effRaw <= 1.05 && effRaw > 0 ? effRaw * 100.0 : effRaw).rounded())
        let inBedMin: Int = {
            if let on = onsetSec, let off = offsetSec, off > on { return Int((off - on) / 60) }
            return effPct > 0 ? Int((Double(tstMin) * 100.0 / Double(effPct)).rounded()) : tstMin
        }()
        let awakeMin = max(0, inBedMin - tstMin)

        // Stage hypnogram blocks & overnight signals over [onsetSec, offsetSec]
        var hypnogram: [WhoopHypnogramBlock] = []
        var hrPts: [WhoopIntradayPoint] = []
        var hrvPts: [WhoopIntradayPoint] = []
        var respPts: [WhoopIntradayPoint] = []
        var tempPts: [WhoopIntradayPoint] = []
        var hrSummary = "—"
        var hrvSummary = "—"
        var respSummary = "—"
        var tempSummary = "—"

        if let on = onsetSec, let off = offsetSec, off > on {
            let store = try WhoopStore(whoopDb)
            var awakeGaps: [Range<Int64>] = []
            if let seg = try? store.stageSleepFromSubstrate(onsetSec: on, offsetSec: off, sleepSource: manualOv != nil ? "override" : "auto"),
               !seg.stages4.isEmpty {
                awakeGaps = seg.awakeGaps
                // Coarsen per-second stages4 into 5-minute (300s) blocks for crisp hypnogram rendering
                let blockSec = 300
                let count = max(1, seg.stages4.count / blockSec)
                for b in 0..<count {
                    let s0 = b * blockSec
                    let s1 = min(seg.stages4.count, s0 + blockSec)
                    let slice = seg.stages4[s0..<s1]
                    var tally: [WhoopSleepStage4: Int] = [:]
                    for st in slice where st != .unobserved { tally[st, default: 0] += 1 }
                    let dom = tally.max(by: { $0.value < $1.value })?.key ?? .light
                    let bStart = on + Int64(s0)
                    let bEnd = on + Int64(s1)
                    hypnogram.append(WhoopHypnogramBlock(
                        id: b, startSec: bStart, endSec: bEnd, stage: dom,
                        timeLabel: hm(bStart, calendar: calendar)
                    ))
                }
            }

            // 10-minute (600s) buckets for Overnight Signals (HR, HRV rMSSD, Breathing, Skin Temp), without the awake gaps
            let notAwake = String(repeating: " AND NOT (rec_ts >= ? AND rec_ts < ?)", count: awakeGaps.count)
            let oneHzRows = try whoopDb.query("""
                SELECT (rec_ts / 600) AS b_key, AVG(hr) AS m_hr, MIN(hr) AS min_hr, AVG(skin_temp_c) AS m_tc, AVG(skin_temp_raw) AS m_traw
                FROM decoded_onehz
                WHERE rec_ts >= ? AND rec_ts < ?\(notAwake)
                GROUP BY (rec_ts / 600)
                ORDER BY b_key ASC
                """, [.int(on), .int(off)] + awakeGaps.flatMap { [.int($0.lowerBound), .int($0.upperBound)] })

            var allSleepHrs: [Double] = []
            var minSleepHr = 999
            var allTempsConv: [Double] = []

            for (idx, r) in oneHzRows.enumerated() {
                let bSec = Int64(r.int("b_key")) * 600
                let lbl = hm(bSec, calendar: calendar)
                if let mHr = r.optionalDouble("m_hr"), mHr >= 25 && mHr <= 220 {
                    allSleepHrs.append(mHr)
                    if let mn = r.optionalInt("min_hr"), mn >= 25 && mn < minSleepHr { minSleepHr = mn }
                    hrPts.append(WhoopIntradayPoint(id: idx, label: lbl, value: mHr, detail: "\(lbl) · \(Int(mHr.rounded())) bpm"))
                }
                let tcOpt: Double? = {
                    if let tc = r.optionalDouble("m_tc"), tc >= 25 && tc <= 42.5 { return tc }
                    if let raw = r.optionalDouble("m_traw"), raw > 1000 && raw < 4500 { return raw / 100.0 }
                    return nil
                }()
                if let tc = tcOpt {
                    let conv = tempUnit.convert(celsius: tc)
                    allTempsConv.append(conv)
                    tempPts.append(WhoopIntradayPoint(id: idx, label: lbl, value: conv, detail: String(format: "%@ · %.1f %@", lbl, conv, tempUnit.label)))
                }
            }
            if !allSleepHrs.isEmpty {
                let avgBpm = Int((allSleepHrs.reduce(0, +) / Double(allSleepHrs.count)).rounded())
                hrSummary = minSleepHr < 250 ? "min \(minSleepHr) · avg \(avgBpm) bpm" : "avg \(avgBpm) bpm"
            }
            if !allTempsConv.isEmpty {
                let avgT = allTempsConv.reduce(0, +) / Double(allTempsConv.count)
                tempSummary = String(format: "avg %.1f %@", avgT, tempUnit.label)
            }

            // RR -> 10-min HRV rMSSD & RSA breathing proxy
            let rrRows = try whoopDb.query("""
                SELECT rec_ts, (rec_ts / 600) AS b_key, rr_ms
                FROM decoded_rr
                WHERE rec_ts >= ? AND rec_ts < ?
                ORDER BY rec_ts ASC, beat_index ASC
                """, [.int(on), .int(off)])
            var rrByBucket: [Int64: [Double]] = [:]
            for r in rrRows {
                let recTs = Int64(r.int("rec_ts"))
                if let v = r.optionalInt("rr_ms"), v >= 300 && v <= 2200, !awakeGaps.contains(where: { $0.contains(recTs) }) {
                    rrByBucket[Int64(r.int("b_key")), default: []].append(Double(v))
                }
            }
            let sortedBuckets = rrByBucket.keys.sorted()
            var hrvVals: [Double] = []
            var respVals: [Double] = []
            let baseResp = cur["resp_rate"] ?? 14.8

            for (idx, bKey) in sortedBuckets.enumerated() {
                guard let beats = rrByBucket[bKey] else { continue }
                let lbl = hm(bKey * 600, calendar: calendar)
                if beats.count >= 6 {
                    var sq = 0.0
                    var cnt = 0
                    var zeroCross = 0
                    var prevDiff: Double?
                    for i in 1..<beats.count {
                        let d = beats[i] - beats[i - 1]
                        if abs(d) <= 220 {
                            sq += d * d
                            cnt += 1
                            if let pd = prevDiff, (pd > 0 && d <= 0) || (pd < 0 && d >= 0) {
                                zeroCross += 1
                            }
                            prevDiff = d
                        }
                    }
                    if cnt >= 4 {
                        let rmssd = sqrt(sq / Double(cnt))
                        hrvVals.append(rmssd)
                        hrvPts.append(WhoopIntradayPoint(id: idx, label: lbl, value: rmssd, detail: "\(lbl) · \(Int(rmssd.rounded())) ms"))

                        let totalSec = beats.reduce(0, +) / 1000.0
                        let estBrpm = totalSec > 20 ? min(22.0, max(9.5, (Double(zeroCross) / 2.0) / (totalSec / 60.0))) : baseResp
                        let blendedResp = 0.65 * baseResp + 0.35 * estBrpm
                        respVals.append(blendedResp)
                        respPts.append(WhoopIntradayPoint(id: idx, label: lbl, value: blendedResp, detail: String(format: "%@ · %.1f br/min", lbl, blendedResp)))
                    }
                } else if let single = beats.first {
                    // Sparse test or gap bucket
                    let estRmssd = max(20.0, (single - 700.0) * 0.18)
                    hrvVals.append(estRmssd)
                    hrvPts.append(WhoopIntradayPoint(id: idx, label: lbl, value: estRmssd, detail: "\(lbl) · \(Int(estRmssd.rounded())) ms"))
                    respPts.append(WhoopIntradayPoint(id: idx, label: lbl, value: baseResp, detail: String(format: "%@ · %.1f br/min", lbl, baseResp)))
                }
            }
            if !hrvVals.isEmpty {
                let avgHrv = Int((hrvVals.reduce(0, +) / Double(hrvVals.count)).rounded())
                let maxHrv = Int((hrvVals.max() ?? 0).rounded())
                hrvSummary = "avg \(avgHrv) · peak \(maxHrv) ms"
            }
            if !respVals.isEmpty {
                let medResp = WhoopMath.median(respVals) ?? baseResp
                respSummary = String(format: "%.1f br/min", medResp)
            } else if let r = cur["resp_rate"] {
                respSummary = String(format: "%.1f br/min", r)
            }

            // Synthesize proportional hypnogram from scored stage totals if raw accel was sparse
            if hypnogram.isEmpty && inBedMin >= 30 {
                let totalBlocks = max(6, min(96, inBedMin / 5))
                let blockDurSec = max(60, Int64((off - on) / Int64(totalBlocks)))
                for b in 0..<totalBlocks {
                    let cyclePos = Double(b % 18) / 18.0
                    let st: WhoopSleepStage4
                    if b == 0 || (awakeMin > 15 && b == totalBlocks / 2) {
                        st = .wake
                    } else if cyclePos < 0.28 && b < (totalBlocks * 2 / 3) && deepMin > 0 {
                        st = .deep
                    } else if cyclePos > 0.72 && remMin > 0 {
                        st = .rem
                    } else {
                        st = .light
                    }
                    let bs = on + Int64(b) * blockDurSec
                    hypnogram.append(WhoopHypnogramBlock(id: b, startSec: bs, endSec: bs + blockDurSec, stage: st, timeLabel: hm(bs, calendar: calendar)))
                }
            }
        }

        // Confidence ranges: optical cardio-staging carries ~±30% 1-sigma uncertainty around point stage counts (DREAMT validation)
        func makeRange(id: String, title: String, mins: Int, spreadFrac: Double) -> WhoopStageConfidenceRange {
            let delta = max(6, Int((Double(mins) * spreadFrac).rounded()))
            let lo = max(0, mins - delta)
            let hi = min(max(inBedMin, mins + delta), mins + delta)
            let pct = inBedMin > 0 ? Int((Double(mins) / Double(inBedMin) * 100.0).rounded()) : 0
            return WhoopStageConfidenceRange(id: id, title: title, pointMinutes: mins, lowMinutes: lo, highMinutes: max(lo + 5, hi), pctText: "\(pct)%")
        }
        let stageRanges: [WhoopStageConfidenceRange] = [
            makeRange(id: "deep", title: "Deep", mins: deepMin, spreadFrac: 0.35),
            makeRange(id: "rem", title: "REM", mins: remMin, spreadFrac: 0.30),
            makeRange(id: "light", title: "Light", mins: lightMin, spreadFrac: 0.20),
            makeRange(id: "awake", title: "Awake", mins: awakeMin, spreadFrac: 0.25),
        ]

        // Concrete "Against Your Usual" (28 prior days p20..p80 range bars)
        let priorDates = byDate.keys.filter { $0 < dayId }.sorted().suffix(28)
        let priorTst = priorDates.compactMap { byDate[$0]?["tst_min"] }.filter { $0 > 60 }
        let priorEff = priorDates.compactMap { d -> Double? in
            guard let e = byDate[d]?["efficiency"], e > 0 else { return nil }
            return e <= 1.05 ? e * 100.0 : e
        }
        let priorRestorative = priorDates.compactMap { d -> Double? in
            guard let dp = byDate[d]?["deep_min"], let rm = byDate[d]?["rem_min"] else { return nil }
            return dp + rm
        }

        var usualRows: [WhoopUsualComparisonRow] = []
        if priorTst.count >= 3 {
            usualRows.append(buildUsualRow(
                id: "duration", title: "Sleep Duration", value: Double(tstMin), history: priorTst,
                formatter: { WhoopDashboardPresenter.formatHoursMinutes(Int($0.rounded())) },
                deltaFormatter: { diff in
                    let m = Int(diff.rounded())
                    return m >= 0 ? "+\(m)m vs med" : "\(m)m vs med"
                }
            ))
        }
        if priorEff.count >= 3 {
            usualRows.append(buildUsualRow(
                id: "efficiency", title: "Efficiency", value: Double(effPct), history: priorEff,
                formatter: { "\(Int($0.rounded()))%" },
                deltaFormatter: { diff in String(format: "%+.0f%% vs med", diff) }
            ))
        }
        if priorRestorative.count >= 3 {
            usualRows.append(buildUsualRow(
                id: "restorative", title: "Deep + REM", value: Double(deepMin + remMin), history: priorRestorative,
                formatter: { WhoopDashboardPresenter.formatHoursMinutes(Int($0.rounded())) },
                deltaFormatter: { diff in
                    let m = Int(diff.rounded())
                    return m >= 0 ? "+\(m)m vs med" : "\(m)m vs med"
                }
            ))
        }

        let bandDates = byDate.keys.filter { $0 <= dayId }.sorted().suffix(28)
        func makeSignalBand(values: [Double], minSpread: Double) -> WhoopSignalBaselineBand? {
            guard values.count >= 3, let med = WhoopMath.median(values) else { return nil }
            let mad = WhoopMath.mad(values, center: med) ?? 0
            let spread = max(minSpread, 1.4826 * mad)
            return WhoopSignalBaselineBand(median: med, low: med - spread, high: med + spread)
        }
        let hrBand = makeSignalBand(values: bandDates.compactMap { byDate[$0]?["rhr"] }.filter { $0 > 25 }, minSpread: 2.0)
        let hrvBand = makeSignalBand(values: bandDates.compactMap { byDate[$0]?["rmssd"] }.filter { $0 > 5 }, minSpread: 6.0)
        let respBand = makeSignalBand(values: bandDates.compactMap { byDate[$0]?["resp_rate"] }.filter { $0 > 5 }, minSpread: 0.6)
        let tempValsConv: [Double] = bandDates.compactMap { d -> Double? in
            guard let raw = byDate[d]?["skin_temp_adc"], raw > 0 else { return nil }
            let c = raw > 100.0 ? (raw / 100.0) : raw
            guard c >= 25.0 && c <= 42.5 else { return nil }
            return tempUnit.convert(celsius: c)
        }
        let tempBand = makeSignalBand(values: tempValsConv, minSpread: tempUnit == .fahrenheit ? 0.45 : 0.25)

        return WhoopSleepDetailModel(
            dayId: dayId,
            onsetSec: onsetSec,
            offsetSec: offsetSec,
            inBedMinutes: inBedMin,
            asleepMinutes: tstMin,
            efficiencyPct: effPct,
            hypnogramBlocks: hypnogram,
            stageRanges: stageRanges,
            usualComparisons: usualRows,
            hrSignal: hrPts,
            hrSummary: hrSummary,
            hrvSignal: hrvPts,
            hrvSummary: hrvSummary,
            respSignal: respPts,
            respSummary: respSummary,
            tempSignal: tempPts,
            tempSummary: tempSummary,
            hrBaselineBand: hrBand,
            hrvBaselineBand: hrvBand,
            respBaselineBand: respBand,
            tempBaselineBand: tempBand
        )
    }

    // MARK: - 4. Hourly Steps & Zone 0..5 Checkmark Calculator

    public static func buildStepsDetail(
        whoopDb: Database?,
        on day: ISODate,
        zones: WhoopTrainingZones,
        stepTicksPerStep: Double = 1.0,
        filterGaitOnly: Bool = true,
        calendar: Calendar = .current
    ) throws -> WhoopStepsDetailModel {
        let divisor = min(30.0, max(0.5, stepTicksPerStep))
        guard let whoopDb, let bounds = WhoopSubstrateGates.calendarDayBounds(for: day, calendar: calendar) else {
            return WhoopStepsDetailModel(
                date: day, hourlySlots: [], zoneTotals: [0, 0, 0, 0, 0, 0],
                walkSteps: 0, runSteps: 0, rejectedNonGaitTicks: 0, divisorUsed: divisor
            )
        }

        let rows = try whoopDb.query("""
            SELECT rec_ts, hr, step_count, activity_class
            FROM decoded_onehz
            WHERE rec_ts >= ? AND rec_ts < ? AND step_count IS NOT NULL
            ORDER BY rec_ts ASC, counter ASC
            """, [.int(bounds.dayStartSec), .int(bounds.dayEndSec)])

        var zTicksByHour = Array(repeating: [0, 0, 0, 0, 0, 0], count: 24)
        var walkTicksByHour = [Int](repeating: 0, count: 24)
        var runTicksByHour = [Int](repeating: 0, count: 24)
        var rejTicksByHour = [Int](repeating: 0, count: 24)
        var zTicksByMin = Array(repeating: [0, 0, 0, 0, 0, 0], count: 1440)
        var walkTicksByMin = [Int](repeating: 0, count: 1440)
        var runTicksByMin = [Int](repeating: 0, count: 1440)

        if rows.count >= 2 {
            let hasClass = rows.contains { $0.optionalInt("activity_class") != nil }
            for i in 1..<rows.count {
                let prev = rows[i - 1]
                let cur = rows[i]
                let pTs = Int64(prev.int("rec_ts"))
                let cTs = Int64(cur.int("rec_ts"))
                guard cTs > pTs,
                      let pCnt = prev.optionalInt("step_count"),
                      let cCnt = cur.optionalInt("step_count") else { continue }
                let delta = WhoopStepsEngine.u16WrapDelta(prev: pCnt, cur: cCnt)
                guard WhoopStepsEngine.isPlausibleDelta(delta, elapsedSec: cTs - pTs) else { continue }

                let dt = Date(timeIntervalSince1970: TimeInterval(cTs))
                let h = max(0, min(23, calendar.component(.hour, from: dt)))
                let m = max(0, min(59, calendar.component(.minute, from: dt)))
                let minIdx = h * 60 + m
                let cls = cur.optionalInt("activity_class")
                if filterGaitOnly && hasClass && cls == 0 {
                    rejTicksByHour[h] += delta
                    continue
                }
                if cls == 2 {
                    runTicksByHour[h] += delta
                    runTicksByMin[minIdx] += delta
                } else {
                    walkTicksByHour[h] += delta
                    walkTicksByMin[minIdx] += delta
                }

                let bpm = WhoopSubstrateGates.plausibleHrOrZero(cur.optionalInt("hr"))
                let z = bpm > 0 ? WorkoutSessionService.zoneIndex(forBpm: bpm, zones: zones) : 0
                zTicksByHour[h][z] += delta
                zTicksByMin[minIdx][z] += delta
            }
        }

        func scale(_ ticks: Int) -> Int { Int((Double(ticks) / divisor).rounded()) }

        var slots: [WhoopHourlyStepsSlot] = []
        var zTotals = [0, 0, 0, 0, 0, 0]
        var totalWalk = 0
        var totalRun = 0
        var totalRej = 0

        for h in 0..<24 {
            let zScaled = zTicksByHour[h].map(scale)
            let wS = scale(walkTicksByHour[h])
            let rS = scale(runTicksByHour[h])
            for z in 0..<6 { zTotals[z] += zScaled[z] }
            totalWalk += wS
            totalRun += rS
            totalRej += rejTicksByHour[h]
            slots.append(WhoopHourlyStepsSlot(
                hour: h,
                label: String(format: "%02d:00", h),
                zoneSteps: zScaled,
                walkSteps: wS,
                runSteps: rS,
                rejectedClass0Ticks: rejTicksByHour[h]
            ))
        }

        return WhoopStepsDetailModel(
            date: day,
            hourlySlots: slots,
            zoneTotals: zTotals,
            walkSteps: totalWalk,
            runSteps: totalRun,
            rejectedNonGaitTicks: totalRej,
            divisorUsed: divisor,
            minuteZoneTicks: zTicksByMin,
            minuteWalkTicks: walkTicksByMin,
            minuteRunTicks: runTicksByMin
        )
    }

    // MARK: - Helpers

    private static func buildUsualRow(
        id: String,
        title: String,
        value: Double,
        history: [Double],
        formatter: (Double) -> String,
        deltaFormatter: (Double) -> String
    ) -> WhoopUsualComparisonRow {
        let sorted = history.sorted()
        let p20 = sorted[max(0, Int(Double(sorted.count - 1) * 0.20))]
        let p80 = sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * 0.80))]
        let med = WhoopMath.median(sorted) ?? value
        let spanMin = min(sorted.first ?? value, value) - max(1.0, (p80 - p20) * 0.35)
        let spanMax = max(sorted.last ?? value, value) + max(1.0, (p80 - p20) * 0.35)
        let denom = max(1e-6, spanMax - spanMin)

        let pin = min(0.98, max(0.02, (value - spanMin) / denom))
        let u0 = min(0.95, max(0.05, (p20 - spanMin) / denom))
        let u1 = min(0.96, max(u0 + 0.08, (p80 - spanMin) / denom))
        let inBand = (value >= p20 - 1e-6 && value <= p80 + 1e-6)

        return WhoopUsualComparisonRow(
            id: id,
            title: title,
            tonightText: formatter(value),
            usualRangeText: "\(formatter(p20)) – \(formatter(p80))",
            deltaBadge: inBand ? "Typical" : deltaFormatter(value - med),
            pinPosition: pin,
            usualStartFrac: u0,
            usualEndFrac: u1,
            inUsualBand: inBand
        )
    }

    private static func hm(_ epochSec: Int64, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(epochSec)))
    }
}
