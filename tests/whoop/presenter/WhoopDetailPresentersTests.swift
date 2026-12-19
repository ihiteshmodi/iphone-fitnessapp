import XCTest
@testable import FitnessCore

final class WhoopDetailPresentersTests: XCTestCase {
    func testTrueWeeklyZoneMinutesCountsGenuineHeartRateZonesNotActiveMinutes() throws {
        let store = try WhoopStore.inMemory()
        let day = ISODate("2026-11-26")!
        let bounds = try XCTUnwrap(WhoopSubstrateGates.calendarDayBounds(for: day))

        // Insert 20 minutes (1,200 seconds) at 124 bpm (Zone 2) and 10 minutes (600 seconds) at 168 bpm (Zone 4),
        // plus 300 minutes of active_min in metric_series that MUST NOT inflate Zone 2!
        try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES ('2026-11-26', 'active_min', 300)", [])
        for s in 0..<1200 {
            let ts = bounds.dayStartSec + 36_000 + Int64(s)
            try store.db.execute(
                "INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, 124)",
                [.int(ts * 1000), .int(ts), .int(Int64(s + 1))]
            )
        }
        for s in 0..<600 {
            let ts = bounds.dayStartSec + 40_200 + Int64(s)
            try store.db.execute(
                "INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, 168)",
                [.int(ts * 1000), .int(ts), .int(Int64(2000 + s))]
            )
        }

        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 115, 140, 160, 178], maxHrBpm: 190)
        let wk = try WhoopDetailPresenters.trueWeeklyZoneMinutes(whoopDb: store.db, fitnessDb: nil, endingOn: day, zones: zones)
        XCTAssertEqual(wk.zone2Minutes, 20)
        XCTAssertEqual(wk.zone4And5Minutes, 10)
    }

    func testWeeklyZoneBreakdownListsEveryContributingSessionAndMatchesTheCardTotals() throws {
        let store = try WhoopStore.inMemory()
        let fitnessDb = try Database.inMemory()
        let walkDay = ISODate("2026-11-24")!
        let rowerDay = ISODate("2026-11-25")!
        let rideDay = ISODate("2026-11-26")!
        func seed(_ day: ISODate, offset: Int64, seconds: Int, bpm: Int) throws -> Int64 {
            let start = try XCTUnwrap(WhoopSubstrateGates.calendarDayBounds(for: day)).dayStartSec + offset
            for s in 0..<seconds {
                let ts = start + Int64(s)
                try store.db.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, ?)",
                                     [.int(ts * 1000), .int(ts), .int(ts), .int(Int64(bpm))])
            }
            return start
        }
        // 20 min Zone 2 walk outside any workout; a ride with 20 min Zone 2 then 10 min Zone 4.
        _ = try seed(walkDay, offset: 30_000, seconds: 1_200, bpm: 124)
        let rideStart = try seed(rideDay, offset: 36_000, seconds: 1_200, bpm: 124)
        _ = try seed(rideDay, offset: 37_200, seconds: 600, bpm: 168)
        let sessions = WorkoutSessionService(fitnessDb: fitnessDb)
        try sessions.startSession(id: "ride", performedOn: rideDay, kind: .easyCardio, sport: "Cycling", startTs: rideStart)
        try sessions.finishSession(id: "ride", endTs: rideStart + 1_800)
        // A rower session with no strap data at all: only its stored zone time counts.
        try sessions.startSession(id: "rower", performedOn: rowerDay, kind: .easyCardio, sport: "Rowing", startTs: 1_000)
        try sessions.finishSession(id: "rower", endTs: 2_800)
        try fitnessDb.execute("UPDATE workout_sessions SET zone2_sec = 1500, avg_hr = 121, max_hr = 133 WHERE id = 'rower'")
        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 115, 140, 160, 178], maxHrBpm: 190)

        let breakdown = try WhoopDetailPresenters.weeklyZoneBreakdown(whoopDb: store.db, fitnessDb: fitnessDb, endingOn: rideDay, zones: zones)
        let totals = try WhoopDetailPresenters.trueWeeklyZoneMinutes(whoopDb: store.db, fitnessDb: fitnessDb, endingOn: rideDay, zones: zones)

        XCTAssertEqual(breakdown.zone2.map(\.name), ["Outside workouts", "Rowing", "Cycling"])
        XCTAssertEqual(breakdown.zone2.map(\.date), [walkDay, rowerDay, rideDay])
        XCTAssertEqual(breakdown.zone2.map(\.minutes), [20, 25, 20])
        XCTAssertEqual(breakdown.zone2.map(\.avgHr), [124, 121, 124])
        XCTAssertEqual(breakdown.zone2.map(\.peakHr), [124, 133, 124])
        XCTAssertEqual(breakdown.zone4And5.map(\.name), ["Cycling"])
        XCTAssertEqual(breakdown.zone4And5.map(\.minutes), [10])
        XCTAssertEqual(breakdown.zone2.reduce(0) { $0 + $1.minutes }, totals.zone2Minutes)
        XCTAssertEqual(breakdown.zone4And5.reduce(0) { $0 + $1.minutes }, totals.zone4And5Minutes)
    }

    func testZone4And5BreakdownListsIntervalWorkoutsFromStrapMinutesAndStoredZoneTimeAndMatchesTheCard() throws {
        let store = try WhoopStore.inMemory()
        let fitnessDb = try Database.inMemory()
        let day = ISODate("2026-11-26")!
        let dayStart = try XCTUnwrap(WhoopSubstrateGates.calendarDayBounds(for: day)).dayStartSec
        let intervalStart = dayStart + 36_000
        // 20 minutes alternating 30 s at 165 and 30 s at 180 bpm: every minute averages 172.5.
        for s in 0..<1_200 {
            let ts = intervalStart + Int64(s)
            try store.db.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, ?)",
                                 [.int(ts * 1000), .int(ts), .int(ts), .int(s % 60 < 30 ? 165 : 180)])
        }
        let sessions = WorkoutSessionService(fitnessDb: fitnessDb)
        try sessions.startSession(id: "intervals", performedOn: day, kind: .intervals, sport: "Intervals", startTs: intervalStart)
        try sessions.finishSession(id: "intervals", endTs: intervalStart + 1_200)
        let treadmillStart = dayStart + 50_000
        try sessions.startSession(id: "treadmill", performedOn: day, kind: .intervals, sport: "Treadmill", startTs: treadmillStart)
        try sessions.finishSession(id: "treadmill", endTs: treadmillStart + 900)
        try fitnessDb.execute("UPDATE workout_sessions SET zone4_sec = 600, zone5_sec = 300, avg_hr = 168, max_hr = 176 WHERE id = 'treadmill'")
        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 115, 140, 160, 178], maxHrBpm: 190)

        let breakdown = try WhoopDetailPresenters.weeklyZoneBreakdown(whoopDb: store.db, fitnessDb: fitnessDb, endingOn: day, zones: zones)
        let totals = try WhoopDetailPresenters.trueWeeklyZoneMinutes(whoopDb: store.db, fitnessDb: fitnessDb, endingOn: day, zones: zones)

        XCTAssertEqual(breakdown.zone4And5.map(\.name), ["Intervals", "Treadmill"])
        XCTAssertEqual(breakdown.zone4And5.map(\.minutes), [20, 15])
        XCTAssertEqual(breakdown.zone4And5.map(\.avgHr), [173, 168])
        XCTAssertEqual(breakdown.zone4And5.map(\.peakHr), [180, 176])
        XCTAssertEqual(totals.zone4And5Minutes, 35)
        XCTAssertTrue(breakdown.zone2.isEmpty)
    }

    func testZone4And5BreakdownIsEmptyWhenNoFullMinuteAveragedIntoZone4() throws {
        let store = try WhoopStore.inMemory()
        let day = ISODate("2026-11-26")!
        let start = try XCTUnwrap(WhoopSubstrateGates.calendarDayBounds(for: day)).dayStartSec + 36_000
        // 5 s spikes to 170 bpm inside minutes that average 142 bpm: Zone 3, not Zone 4–5.
        for s in 0..<600 {
            let ts = start + Int64(s)
            try store.db.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, ?)",
                                 [.int(ts * 1000), .int(ts), .int(ts), .int(s % 60 < 5 ? 170 : 139)])
        }
        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 115, 140, 160, 178], maxHrBpm: 190)

        let breakdown = try WhoopDetailPresenters.weeklyZoneBreakdown(whoopDb: store.db, fitnessDb: nil, endingOn: day, zones: zones)

        XCTAssertTrue(breakdown.zone4And5.isEmpty)
        XCTAssertTrue(breakdown.zone2.isEmpty)
    }

    func testSleepDetailBuildsHypnogramConfidenceRangesAgainstUsualAndFourOvernightSignals() throws {
        let store = try WhoopStore.inMemory()
        let day = ISODate("2026-11-26")!
        let onset: Int64 = 1_795_622_820
        let offset: Int64 = onset + 7200 // 2h test sleep slice
        try store.db.execute(
            "INSERT INTO day_result (day_id, algo_version, payload_json, window_json, computed_at) VALUES (?, 133, '{}', ?, ?)",
            [.text(day.string), .text("{\"onset_ms\":\(onset * 1000).0,\"offset_ms\":\(offset * 1000).0}"), .int(offset)]
        )
        try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES ('2026-11-26', 'tst_min', 110)", [])
        try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES ('2026-11-26', 'deep_min', 28)", [])
        try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES ('2026-11-26', 'rem_min', 24)", [])
        try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES ('2026-11-26', 'light_min', 58)", [])
        try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES ('2026-11-26', 'efficiency', 92)", [])

        for i in stride(from: 0, to: 7200, by: 60) {
            let ts = onset + Int64(i)
            try store.db.execute(
                "INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr, ax, ay, az, skin_temp_c) VALUES ('', ?, ?, ?, ?, 0.0, 0.1, 0.99, 35.4)",
                [.int(ts * 1000), .int(ts), .int(Int64(i + 1)), .int(Int64(52 + (i / 600) % 6))]
            )
            try store.db.execute(
                "INSERT INTO decoded_rr (device_id, ts_ms, rec_ts, beat_index, rr_ts_ms, rr_ms, beat_ts_ms) VALUES ('', ?, ?, 0, ?, ?, ?)",
                [.int(ts * 1000), .int(ts), .int(ts * 1000), .int(Int64(1080 + (i % 180))), .int(ts * 1000)]
            )
        }

        let detail = try WhoopDetailPresenters.buildSleepDetail(whoopDb: store.db, dayId: day.string, tempUnit: .celsius)
        XCTAssertFalse(detail.hypnogramBlocks.isEmpty)
        XCTAssertEqual(detail.stageRanges.count, 4) // Deep, REM, Light, Awake
        XCTAssertLessThan(detail.stageRanges[0].lowMinutes, detail.stageRanges[0].highMinutes)
        XCTAssertFalse(detail.hrSignal.isEmpty)
        XCTAssertFalse(detail.tempSignal.isEmpty)
    }

    func testSleepDetailComputes28DayPersonalBaselineBandsForAllFourOvernightSignals() throws {
        let store = try WhoopStore.inMemory()
        for d in 1...10 {
            let ds = String(format: "2026-11-%02d", d)
            try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'rhr', ?)", [.text(ds), .double(52.0 + Double(d % 3))])
            try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'rmssd', ?)", [.text(ds), .double(76.0 + Double(d % 5) * 2.0)])
            try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'resp_rate', ?)", [.text(ds), .double(13.8 + Double(d % 3) * 0.3)])
            try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'skin_temp_adc', ?)", [.text(ds), .double(3500.0 + Double(d % 4) * 15.0)])
        }

        let detail = try WhoopDetailPresenters.buildSleepDetail(whoopDb: store.db, dayId: "2026-11-10", tempUnit: .celsius)
        XCTAssertNotNil(detail.hrBaselineBand)
        XCTAssertNotNil(detail.hrvBaselineBand)
        XCTAssertNotNil(detail.respBaselineBand)
        XCTAssertNotNil(detail.tempBaselineBand)
        XCTAssertEqual(detail.tempBaselineBand?.median ?? 0, 35.15, accuracy: 0.5)
    }

    func testStepsDetailSupportsMultiResolutionSlicingOneHourFocusAndDualComparisonModes() throws {
        let store = try WhoopStore.inMemory()
        let day = try XCTUnwrap(ISODate("2026-11-30"))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let bounds = try XCTUnwrap(WhoopSubstrateGates.calendarDayBounds(for: day, calendar: cal))

        // Seed 1 Hz steps inside 08:25..08:28:
        // - 08:25 (minute 505): +410 steps at 108 bpm (Zone 1)
        // - 08:26 (minute 506): +590 steps at 128 bpm (Zone 2)
        // - 08:27 (minute 507): +100 steps at 88 bpm  (Zone 0)
        var runningCount = 1_000
        let start0825 = bounds.dayStartSec + (8 * 3600) + (25 * 60)
        try store.db.execute(
            "INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr, step_count, activity_class) VALUES ('', ?, ?, 1, 108, ?, 1)",
            [.int((start0825 - 1) * 1000), .int(start0825 - 1), .int(Int64(runningCount))]
        )
        for s in 0..<205 {
            runningCount += 2
            let ts = start0825 + Int64(s % 55) + Int64((s / 55) * 0)
            let monoTs = start0825 + Int64(s) // spans 08:25:00 .. 08:28:24? Wait: keep inside 08:25..08:29!
            _ = ts
            _ = monoTs
        }
        // Let's insert clean 1-second ticks strictly inside 08:25 (205 ticks * 2 = 410 in 50s -> wait: maxTicksPerSecond = 4, so +4 per sec * 102s or +3 per sec!)
        try store.db.execute("DELETE FROM decoded_onehz", [])
        runningCount = 1_000
        var curTs = start0825 - 1
        try store.db.execute(
            "INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr, step_count, activity_class) VALUES ('', ?, ?, 1, 108, ?, 1)",
            [.int(curTs * 1000), .int(curTs), .int(Int64(runningCount))]
        )
        var seq = 2
        // 410 ticks at 108 bpm (Zone 1) across 08:25:00..08:26:49 (103 seconds, <= 4 ticks/s)
        var remZ1 = 410
        while remZ1 > 0 {
            curTs += 1
            let step = min(4, remZ1)
            runningCount += step
            remZ1 -= step
            try store.db.execute(
                "INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr, step_count, activity_class) VALUES ('', ?, ?, ?, 108, ?, 1)",
                [.int(curTs * 1000), .int(curTs), .int(Int64(seq)), .int(Int64(runningCount))]
            )
            seq += 1
        }
        // 590 ticks at 128 bpm (Zone 2) across next 148 seconds (still inside 08:25..08:29!)
        var remZ2 = 590
        while remZ2 > 0 {
            curTs += 1
            let step = min(4, remZ2)
            runningCount += step
            remZ2 -= step
            try store.db.execute(
                "INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr, step_count, activity_class) VALUES ('', ?, ?, ?, 128, ?, 1)",
                [.int(curTs * 1000), .int(curTs), .int(Int64(seq)), .int(Int64(runningCount))]
            )
            seq += 1
        }
        // 100 ticks at 88 bpm (Zone 0) across next 25 seconds (ends around 08:29:35, strictly inside 08:25–08:29!)
        var remZ0 = 100
        while remZ0 > 0 {
            curTs += 1
            let step = min(4, remZ0)
            runningCount += step
            remZ0 -= step
            try store.db.execute(
                "INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr, step_count, activity_class) VALUES ('', ?, ?, ?, 88, ?, 1)",
                [.int(curTs * 1000), .int(curTs), .int(Int64(seq)), .int(Int64(runningCount))]
            )
            seq += 1
        }

        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 120, 140, 160, 175], maxHrBpm: 190)
        let det = try WhoopDetailPresenters.buildStepsDetail(
            whoopDb: store.db, on: day, zones: zones, stepTicksPerStep: 1.0, filterGaitOnly: true, calendar: cal
        )

        let selected: Set<Int> = [1, 2]
        XCTAssertEqual(det.peakActiveHour(selectedZones: selected), 8)
        XCTAssertEqual(det.timelineBuckets(resolution: .h1, focusedHour: 8).count, 24)
        XCTAssertEqual(det.timelineBuckets(resolution: .m30, focusedHour: 8).count, 48)
        XCTAssertEqual(det.timelineBuckets(resolution: .m15, focusedHour: 8).count, 96)

        let fiveMinBuckets = det.timelineBuckets(resolution: .m5, focusedHour: 8)
        XCTAssertEqual(fiveMinBuckets.count, 12)
        let b0825 = try XCTUnwrap(fiveMinBuckets.first(where: { $0.rangeLabel == "08:25–08:29" }))
        XCTAssertEqual(b0825.steps(selectedZones: selected), 1_000)
        XCTAssertEqual(b0825.steps(selectedZones: Set(0...5)), 1_100)
        XCTAssertEqual(b0825.readoutText(mode: .selectedVsAll, selectedZones: selected), "1,000 counted (1,100 all zones)")
        XCTAssertEqual(b0825.readoutText(mode: .selectedBreakdown, selectedZones: selected), "Z1: 410 steps (41%) · Z2: 590 steps (59%)")

        let oneMinBuckets = det.timelineBuckets(resolution: .m1, focusedHour: 8)
        XCTAssertEqual(oneMinBuckets.count, 60)
        XCTAssertEqual(oneMinBuckets.reduce(0) { $0 + $1.steps(selectedZones: selected) }, 1_000)
    }
}
