import Foundation

public enum WhoopIntradayBinning: Int, CaseIterable, Equatable, Sendable {
    case m1 = 1
    case m5 = 5
    case m10 = 10
    case m15 = 15
    case m30 = 30

    public var label: String { "\(rawValue)m" }
}

public struct WhoopHrTempBucket: Identifiable, Equatable, Sendable {
    public let id: Int
    public let startMinuteOfDay: Int
    public let endMinuteOfDay: Int
    public let clockLabel: String
    public let avgHrBpm: Double?
    public let avgTempCelsius: Double?
    public let avgTempDisplay: Double?

    public var hasData: Bool { avgHrBpm != nil || avgTempDisplay != nil }
}

public struct WhoopIntradayHrTempSeries: Equatable, Sendable {
    public let day: ISODate
    public let binning: WhoopIntradayBinning
    public let tempUnit: TemperatureUnitPreference
    public let buckets: [WhoopHrTempBucket]
}

public struct WhoopWakingPostMealInspectorModel: Equatable, Sendable {
    public let day: ISODate
    public let tempUnit: TemperatureUnitPreference
    public let events: WhoopDayTimelineEvents
    public let minuteHrSums: [Double]
    public let minuteHrCounts: [Int]
    public let minuteTempSumsC: [Double]
    public let minuteTempCounts: [Int]
    public var windowStartMin: Int
    public var windowEndMin: Int
    public var binning: WhoopIntradayBinning
    public var visibleBuckets: [WhoopHrTempBucket]
    public var selectedBucketIndex: Int?
    public var activeEventId: String?
    public var focusedEventNote: String?

    public var selectedBucket: WhoopHrTempBucket? {
        guard let idx = selectedBucketIndex, idx >= 0, idx < visibleBuckets.count else {
            return visibleBuckets.last(where: \.hasData) ?? visibleBuckets.first
        }
        return visibleBuckets[idx]
    }

    public var startTimeLabel: String {
        WhoopDayTimelineEventsService.formatAmPm(minuteOfDay: windowStartMin)
    }

    public var endTimeLabel: String {
        WhoopDayTimelineEventsService.formatAmPm(minuteOfDay: windowEndMin)
    }

    public func withBinning(_ newBinning: WhoopIntradayBinning) -> WhoopWakingPostMealInspectorModel {
        var copy = self
        copy.binning = newBinning
        copy.visibleBuckets = WhoopWakingPostMealEngine.aggregate(
            minuteHrSums: minuteHrSums,
            minuteHrCounts: minuteHrCounts,
            minuteTempSumsC: minuteTempSumsC,
            minuteTempCounts: minuteTempCounts,
            startMin: windowStartMin,
            endMin: windowEndMin,
            binning: newBinning,
            tempUnit: tempUnit
        )
        if let cur = selectedBucket {
            let targetMin = cur.startMinuteOfDay
            copy.selectedBucketIndex = copy.visibleBuckets.enumerated().min(by: {
                abs($0.element.startMinuteOfDay - targetMin) < abs($1.element.startMinuteOfDay - targetMin)
            })?.offset
        } else {
            copy.selectedBucketIndex = copy.visibleBuckets.lastIndex(where: \.hasData)
        }
        return copy
    }

    /// Zooms into a 1-hour window around `marker` (`[event - 15m, event + 44m]`) and locks the scrubber at `+25 min` post-event.
    public func focusing(
        onEvent marker: WhoopTimelinePointMarker,
        resolution: WhoopIntradayBinning = .m1
    ) -> WhoopWakingPostMealInspectorModel {
        let winStart = max(0, min(1380, marker.minuteOfDay - 15))
        let winEnd = min(1439, winStart + 59)
        let buckets = WhoopWakingPostMealEngine.aggregate(
            minuteHrSums: minuteHrSums,
            minuteHrCounts: minuteHrCounts,
            minuteTempSumsC: minuteTempSumsC,
            minuteTempCounts: minuteTempCounts,
            startMin: winStart,
            endMin: winEnd,
            binning: resolution,
            tempUnit: tempUnit
        )

        let targetMin = min(1439, marker.minuteOfDay + 25)
        var chosenIdx = buckets.firstIndex { $0.startMinuteOfDay <= targetMin && $0.endMinuteOfDay >= targetMin }
        var note = "+25m post \(marker.title)"
        if let idx = chosenIdx, !buckets[idx].hasData {
            if let fallback = buckets.lastIndex(where: \.hasData) {
                chosenIdx = fallback
                let delta = buckets[fallback].startMinuteOfDay - marker.minuteOfDay
                note = delta >= 0 ? "+\(delta)m post \(marker.title) (latest sample)" : "\(delta)m around \(marker.title)"
            }
        } else if chosenIdx == nil {
            chosenIdx = buckets.lastIndex(where: \.hasData) ?? (buckets.isEmpty ? nil : 0)
        }

        var copy = self
        copy.windowStartMin = winStart
        copy.windowEndMin = winEnd
        copy.binning = resolution
        copy.visibleBuckets = buckets
        copy.selectedBucketIndex = chosenIdx
        copy.activeEventId = marker.id
        copy.focusedEventNote = note
        return copy
    }

    public func resettingFullDay(binning: WhoopIntradayBinning = .m5) -> WhoopWakingPostMealInspectorModel {
        let buckets = WhoopWakingPostMealEngine.aggregate(
            minuteHrSums: minuteHrSums,
            minuteHrCounts: minuteHrCounts,
            minuteTempSumsC: minuteTempSumsC,
            minuteTempCounts: minuteTempCounts,
            startMin: 0,
            endMin: 1439,
            binning: binning,
            tempUnit: tempUnit
        )
        var copy = self
        copy.windowStartMin = 0
        copy.windowEndMin = 1439
        copy.binning = binning
        copy.visibleBuckets = buckets
        copy.selectedBucketIndex = buckets.lastIndex(where: \.hasData)
        copy.activeEventId = nil
        copy.focusedEventNote = nil
        return copy
    }
}

public enum WhoopWakingPostMealEngine {
    public static func loadMinuteGrids(
        whoopDb: Database?,
        on day: ISODate,
        calendar: Calendar = .current
    ) throws -> (hrSums: [Double], hrCounts: [Int], tempSumsC: [Double], tempCounts: [Int]) {
        var hrSums = [Double](repeating: 0, count: 1440)
        var hrCounts = [Int](repeating: 0, count: 1440)
        var tempSumsC = [Double](repeating: 0, count: 1440)
        var tempCounts = [Int](repeating: 0, count: 1440)

        guard let whoopDb, let bounds = WhoopSubstrateGates.calendarDayBounds(for: day, calendar: calendar) else {
            return (hrSums, hrCounts, tempSumsC, tempCounts)
        }

        let rows = try whoopDb.query("""
            SELECT rec_ts, hr, skin_temp_c
            FROM decoded_onehz
            WHERE rec_ts >= ? AND rec_ts < ? AND (hr IS NOT NULL OR skin_temp_c IS NOT NULL)
            """, [.int(bounds.dayStartSec), .int(bounds.dayEndSec)])

        for r in rows {
            guard let ts = r.optionalInt64("rec_ts") else { continue }
            let minOfDay = max(0, min(1439, Int((ts - bounds.dayStartSec) / 60)))
            let bpm = WhoopSubstrateGates.plausibleHrOrZero(r.optionalInt("hr"))
            if bpm > 0 {
                hrSums[minOfDay] += Double(bpm)
                hrCounts[minOfDay] += 1
            }
            if let tc = r.optionalDouble("skin_temp_c"), tc >= 24.0 && tc <= 42.5 {
                tempSumsC[minOfDay] += tc
                tempCounts[minOfDay] += 1
            }
        }
        return (hrSums, hrCounts, tempSumsC, tempCounts)
    }

    public static func aggregate(
        minuteHrSums: [Double],
        minuteHrCounts: [Int],
        minuteTempSumsC: [Double],
        minuteTempCounts: [Int],
        startMin: Int,
        endMin: Int,
        binning: WhoopIntradayBinning,
        tempUnit: TemperatureUnitPreference
    ) -> [WhoopHrTempBucket] {
        guard minuteHrSums.count == 1440, startMin <= endMin else { return [] }
        let step = max(1, binning.rawValue)
        var out: [WhoopHrTempBucket] = []
        var m = max(0, startMin)
        let hi = min(1439, endMin)
        var idx = 0

        while m <= hi {
            let bEnd = min(hi, m + step - 1)
            var hSum = 0.0
            var hCnt = 0
            var tSum = 0.0
            var tCnt = 0
            for k in m...bEnd {
                hSum += minuteHrSums[k]
                hCnt += minuteHrCounts[k]
                tSum += minuteTempSumsC[k]
                tCnt += minuteTempCounts[k]
            }
            let avgHr = hCnt > 0 ? (hSum / Double(hCnt)) : nil
            let avgTc = tCnt > 0 ? (tSum / Double(tCnt)) : nil
            let avgDisp = avgTc.map { tempUnit.convert(celsius: $0) }
            out.append(WhoopHrTempBucket(
                id: idx,
                startMinuteOfDay: m,
                endMinuteOfDay: bEnd,
                clockLabel: WhoopDayTimelineEventsService.formatAmPm(minuteOfDay: m),
                avgHrBpm: avgHr,
                avgTempCelsius: avgTc,
                avgTempDisplay: avgDisp
            ))
            idx += 1
            m += step
        }
        return out
    }

    public static func loadIntradaySeries(
        whoopDb: Database?,
        on day: ISODate,
        binning: WhoopIntradayBinning = .m5,
        tempUnit: TemperatureUnitPreference = .celsius,
        calendar: Calendar = .current
    ) throws -> WhoopIntradayHrTempSeries {
        let grids = try loadMinuteGrids(whoopDb: whoopDb, on: day, calendar: calendar)
        let buckets = aggregate(
            minuteHrSums: grids.hrSums,
            minuteHrCounts: grids.hrCounts,
            minuteTempSumsC: grids.tempSumsC,
            minuteTempCounts: grids.tempCounts,
            startMin: 0,
            endMin: 1439,
            binning: binning,
            tempUnit: tempUnit
        ).filter(\.hasData)
        return WhoopIntradayHrTempSeries(day: day, binning: binning, tempUnit: tempUnit, buckets: buckets)
    }

    public static func buildInspector(
        whoopDb: Database?,
        fitnessDb: Database?,
        on day: ISODate,
        binning: WhoopIntradayBinning = .m5,
        tempUnit: TemperatureUnitPreference = .celsius,
        calendar: Calendar = .current
    ) throws -> WhoopWakingPostMealInspectorModel {
        let events = try WhoopDayTimelineEventsService.resolve(
            whoopDb: whoopDb, fitnessDb: fitnessDb, on: day, calendar: calendar
        )
        let grids = try loadMinuteGrids(whoopDb: whoopDb, on: day, calendar: calendar)
        let buckets = aggregate(
            minuteHrSums: grids.hrSums,
            minuteHrCounts: grids.hrCounts,
            minuteTempSumsC: grids.tempSumsC,
            minuteTempCounts: grids.tempCounts,
            startMin: 0,
            endMin: 1439,
            binning: binning,
            tempUnit: tempUnit
        )
        return WhoopWakingPostMealInspectorModel(
            day: day,
            tempUnit: tempUnit,
            events: events,
            minuteHrSums: grids.hrSums,
            minuteHrCounts: grids.hrCounts,
            minuteTempSumsC: grids.tempSumsC,
            minuteTempCounts: grids.tempCounts,
            windowStartMin: 0,
            windowEndMin: 1439,
            binning: binning,
            visibleBuckets: buckets,
            selectedBucketIndex: buckets.lastIndex(where: \.hasData),
            activeEventId: nil,
            focusedEventNote: nil
        )
    }
}
