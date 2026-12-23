import XCTest
@testable import FitnessCore

/// Synthetic strap data in UTC, with the wrist flag empty like the real strap leaves it.
struct StrapNight {
    let store: WhoopStore
    let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    init() throws { store = try WhoopStore.inMemory() }

    /// `"28 21:00"` is 2026-11-28 21:00 UTC.
    func at(_ dayAndTime: String) -> Int64 {
        let parts = dayAndTime.split(whereSeparator: { $0 == " " || $0 == ":" }).map { Int($0)! }
        let date = calendar.date(from: DateComponents(year: 2026, month: 11, day: parts[0], hour: parts[1], minute: parts[2]))!
        return Int64(date.timeIntervalSince1970)
    }

    func asleep(_ from: String, _ to: String) throws {
        try record(from, to, state: 2, hr: 52, rrMs: 1000, skinC: 34.8, accel: (0.01, 0.01, 0.99))
    }

    func awake(_ from: String, _ to: String, hr: Int = 80, onWrist: Int? = nil) throws {
        try record(from, to, state: 0, hr: hr, rrMs: 600, skinC: 30.0, accel: (0.30, 0.20, 0.93), onWrist: onWrist)
    }

    /// Awake and moving: the arm changes angle every 10 s.
    func moving(_ from: String, _ to: String, hr: Int = 85) throws {
        for second in stride(from: at(from), to: at(to), by: 20) {
            let end = min(second + 20, at(to))
            try record(second, min(second + 10, end), state: 0, hr: hr, rrMs: 700, skinC: 30, accel: (0.01, 0.01, 0.99))
            if second + 10 < end {
                try record(second + 10, end, state: 0, hr: hr, rrMs: 700, skinC: 30, accel: (0.70, 0.01, 0.70))
            }
        }
    }

    func record(_ from: String, _ to: String, state: Int, hr: Int, rrMs: Int, skinC: Double,
                accel: (Double, Double, Double), onWrist: Int? = nil) throws {
        try record(at(from), at(to), state: state, hr: hr, rrMs: rrMs, skinC: skinC, accel: accel, onWrist: onWrist)
    }

    func record(_ from: Int64, _ to: Int64, state: Int, hr: Int, rrMs: Int, skinC: Double,
                accel: (Double, Double, Double), onWrist: Int? = nil) throws {
        let span = [SQLValue.int(from), .int(to)]
        try store.db.transaction {
            try store.db.execute("""
                WITH RECURSIVE s(t) AS (SELECT ?1 UNION ALL SELECT t + 1 FROM s WHERE t + 1 < ?2)
                INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr, ax, ay, az, skin_temp_c, on_wrist, band_sleep_state)
                SELECT '', t * 1000, t, t, ?3, ?4, ?5, ?6, ?7, ?8, ?9 FROM s
                """, span + [.int(Int64(hr)), .double(accel.0), .double(accel.1), .double(accel.2), .double(skinC),
                             .optional(onWrist), .int(Int64(state))])
            try store.db.execute("""
                WITH RECURSIVE s(t) AS (SELECT ?1 UNION ALL SELECT t + 1 FROM s WHERE t + 1 < ?2)
                INSERT INTO decoded_rr (device_id, ts_ms, rec_ts, beat_index, rr_ts_ms, rr_ms, beat_ts_ms)
                SELECT '', t * 1000, t, 0, t * 1000, ?3 + ((t % 8) - 4) * 15, t * 1000 FROM s
                """, span + [.int(Int64(rrMs))])
        }
    }

    func derive() throws {
        try store.runAutomaticWakeDerivation(ageYears: 30, calendar: calendar)
    }

    func metric(_ key: String, _ day: String = "2026-11-29") throws -> Double? {
        try store.db.query("SELECT value FROM metric_series WHERE date = ? AND key = ?", [.text(day), .text(key)])
            .first?.optionalDouble("value")
    }

    func window(_ day: String = "2026-11-29") throws -> (onset: Int64, offset: Int64)? {
        guard let json = try store.db.query(
            "SELECT window_json FROM day_result WHERE day_id = ? ORDER BY algo_version DESC LIMIT 1", [.text(day)]
        ).first?.optionalText("window_json"),
              let obj = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let on = obj["onset_ms"] as? Double, let off = obj["offset_ms"] as? Double else { return nil }
        return (Int64(on / 1000), Int64(off / 1000))
    }

    /// The stored night starts and ends within a minute of the given times.
    func assertNight(_ from: String, _ to: String, day: String = "2026-11-29",
                     file: StaticString = #filePath, line: UInt = #line) throws {
        let night = try XCTUnwrap(try window(day), "no night", file: file, line: line)
        XCTAssertEqual(Double(night.onset), Double(at(from)), accuracy: 60, "start", file: file, line: line)
        XCTAssertEqual(Double(night.offset), Double(at(to)), accuracy: 60, "end", file: file, line: line)
    }

    /// Stages of the automatic night, limited to the seconds between the two times.
    func stages(_ from: String, _ to: String) throws -> Set<WhoopSleepStage4> {
        let night = try XCTUnwrap(try window())
        let seg = try XCTUnwrap(try store.stageSleepFromSubstrate(onsetSec: night.onset, offsetSec: night.offset, sleepSource: "auto"))
        let lo = Int(at(from) - night.onset), hi = Int(at(to) - night.onset)
        guard lo >= 0, hi <= seg.stages4.count else { return [] }
        return Set(seg.stages4[lo..<hi])
    }
}

final class SleepNightDetectionTests: XCTestCase {
    func testAShortWakeIsPartOfTheNightAndCountsAsAwake() throws {
        let strap = try StrapNight()
        try strap.asleep("28 21:00", "28 23:00")
        try strap.awake("28 23:00", "28 23:16")
        try strap.asleep("28 23:16", "29 05:00")

        try strap.derive()

        try strap.assertNight("28 21:00", "29 05:00")
        XCTAssertEqual(try strap.stages("28 23:00", "28 23:16"), [.wake])
        XCTAssertLessThanOrEqual(try XCTUnwrap(try strap.metric("tst_min")), 8 * 60 - 16)
    }

    func testAThreeHourWakeStaysInOneNightButNeverCountsAsSleep() throws {
        let strap = try StrapNight()
        try strap.asleep("28 20:00", "28 23:00")
        try strap.awake("28 23:00", "29 02:00")
        try strap.asleep("29 02:00", "29 07:00")

        try strap.derive()

        try strap.assertNight("28 20:00", "29 07:00")
        XCTAssertEqual(try strap.stages("28 23:00", "29 02:00"), [.wake])
        let asleep = try XCTUnwrap(try strap.metric("tst_min"))
        XCTAssertLessThanOrEqual(asleep, 8 * 60)
        XCTAssertGreaterThan(asleep, 7 * 60)
    }

    func testExactlyFourHoursAwakeStillJoins() throws {
        let strap = try StrapNight()
        try strap.asleep("28 21:00", "28 22:00")
        try strap.awake("28 22:00", "29 02:00")
        try strap.asleep("29 02:00", "29 04:00")

        try strap.derive()

        try strap.assertNight("28 21:00", "29 04:00")
    }

    func testMoreThanFourHoursAwakeIsNotJoinedAndTheLongestBlockWins() throws {
        let strap = try StrapNight()
        try strap.asleep("28 21:00", "28 22:00")
        try strap.awake("28 22:00", "29 02:05")
        try strap.asleep("29 02:05", "29 04:00")

        try strap.derive()

        try strap.assertNight("29 02:05", "29 04:00")
    }

    func testStrapOffIsNotAnAwakening() throws {
        let strap = try StrapNight()
        try strap.asleep("28 23:00", "29 00:00")
        try strap.asleep("29 02:00", "29 04:00")

        try strap.derive()

        try strap.assertNight("29 02:00", "29 04:00")
    }

    func testAStrapMarkedAsRemovedIsNotAnAwakening() throws {
        let strap = try StrapNight()
        try strap.asleep("28 23:00", "29 00:00")
        try strap.awake("29 00:00", "29 01:00", onWrist: 0)
        try strap.asleep("29 01:00", "29 03:00")

        try strap.derive()

        try strap.assertNight("29 01:00", "29 03:00")
    }

    func testAManualEditIsUnchangedAndStagedAsBefore() throws {
        let strap = try StrapNight()
        try strap.asleep("28 21:00", "28 23:00")
        try strap.awake("28 23:00", "29 02:00")
        try strap.asleep("29 02:00", "29 07:05")
        let analytics = WhoopAnalyticsStore(strap.store.db)
        try analytics.upsertSleepOverride(dayId: "2026-11-29", startTs: strap.at("28 21:00"), endTs: strap.at("29 07:05"),
                                          nowSec: strap.at("29 08:00"))
        let edit = try analytics.sleepOverride(for: "2026-11-29")

        try strap.derive()

        XCTAssertEqual(try analytics.sleepOverride(for: "2026-11-29"), edit)
        let seg = try XCTUnwrap(try strap.store.stageSleepFromSubstrate(
            onsetSec: strap.at("28 21:00"), offsetSec: strap.at("29 07:05"), sleepSource: "override"))
        XCTAssertEqual(seg.awakeGaps, [])
    }

    func testAwakeTimeIsLeftOutOfTheNightsReadings() throws {
        let strap = try StrapNight()
        try strap.asleep("28 22:00", "29 01:00")
        try strap.awake("29 01:00", "29 02:00", hr: 125)
        try strap.asleep("29 02:00", "29 05:00")

        try strap.derive()

        XCTAssertEqual(try XCTUnwrap(try strap.metric("rhr")), 52, accuracy: 1)
        XCTAssertLessThan(try XCTUnwrap(try strap.metric("sdnn")), 60, "600 ms awake beats would spread it past 150")
        XCTAssertLessThan(try XCTUnwrap(try strap.metric("rmssd")), 60)
        XCTAssertEqual(try XCTUnwrap(try strap.metric("skin_temp_adc")), 3480, accuracy: 1)
    }

    func testTheSleepPageShowsAwakeTimeAndLeavesItOutOfTheSignals() throws {
        let strap = try StrapNight()
        try strap.asleep("28 22:00", "29 01:00")
        try strap.awake("29 01:00", "29 02:00", hr: 125)
        try strap.asleep("29 02:00", "29 05:00")
        try strap.derive()

        let detail = try WhoopDetailPresenters.buildSleepDetail(
            whoopDb: strap.store.db, dayId: "2026-11-29", tempUnit: .celsius, calendar: strap.calendar)

        let inGap = detail.hypnogramBlocks.filter { $0.startSec >= strap.at("29 01:00") && $0.endSec <= strap.at("29 02:00") }
        XCTAssertFalse(inGap.isEmpty)
        XCTAssertEqual(Set(inGap.map(\.stage)), [.wake])
        XCTAssertEqual(detail.hrSummary, "min 52 · avg 52 bpm")
        XCTAssertFalse(detail.hrvSignal.contains { $0.label == "01:30" })
    }

    func testAwakeTimeInsideANightStillCountsAsZoneMinutes() throws {
        let strap = try StrapNight()
        try strap.asleep("28 21:00", "29 00:00")
        try strap.awake("29 00:00", "29 00:20", hr: 125)
        try strap.asleep("29 00:20", "29 05:00")
        try strap.derive()
        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 118, 135, 150, 165], maxHrBpm: 185)
        let day = ISODate("2026-11-29")!
        func zone2Minutes() throws -> (weekly: Int, strainPage: Int) {
            let weekly = try WhoopDetailPresenters.zoneBreakdown(
                whoopDb: strap.store.db, fitnessDb: nil, from: day, to: day, zones: zones, calendar: strap.calendar)
            let strain = try WhoopDetailPresenters.buildStrainDetail(
                whoopDb: strap.store.db, on: day, zones: zones, calendar: strap.calendar)
            return (weekly.first.map(\.minutes).reduce(0, +), strain.zoneRows.first { $0.id == 2 }!.minutes)
        }

        XCTAssertEqual(try zone2Minutes().weekly, 20)
        XCTAssertEqual(try zone2Minutes().strainPage, 20)

        try WhoopAnalyticsStore(strap.store.db).upsertSleepOverride(
            dayId: "2026-11-29", startTs: strap.at("28 21:00"), endTs: strap.at("29 05:00"), nowSec: strap.at("29 08:00"))

        XCTAssertEqual(try zone2Minutes().weekly, 0, "a night edited by hand is skipped whole, as before")
    }

    // MARK: - Working a night out again

    func testASyncDuringSleepDoesNotFreezeTheNight() throws {
        let strap = try StrapNight()
        try strap.asleep("28 23:00", "29 04:25")
        try strap.derive()
        try strap.assertNight("28 23:00", "29 04:25")

        try strap.asleep("29 04:25", "29 05:04")
        try strap.awake("29 05:04", "29 07:00")
        try strap.derive()

        try strap.assertNight("28 23:00", "29 05:04")
    }

    func testWithoutNewerStrapDataTheNightIsNotWorkedOutAgain() throws {
        let strap = try StrapNight()
        try strap.asleep("29 01:00", "29 04:00")
        try strap.derive()
        try strap.setMetric("tst_min", 1)

        try strap.derive()

        XCTAssertEqual(try strap.metric("tst_min"), 1)
    }

    func testANightWorkedOutAfter13IsFinal() throws {
        let strap = try StrapNight()
        try strap.asleep("29 01:00", "29 04:00")
        try strap.awake("29 04:00", "29 14:00")
        try strap.derive()
        try strap.setMetric("tst_min", 1)

        try strap.awake("29 14:00", "29 15:00")
        try strap.derive()

        XCTAssertEqual(try strap.metric("tst_min"), 1)
    }

    func testWorkingItOutAgainKeepsTheOldResultWhenNothingIsFound() throws {
        let strap = try StrapNight()
        try strap.asleep("29 01:00", "29 04:00")
        try strap.derive()
        let stored = try strap.storedDay("2026-11-29")

        try strap.store.db.execute("DELETE FROM decoded_onehz")
        try strap.awake("29 04:00", "29 07:00")
        try strap.derive()

        XCTAssertEqual(try strap.storedDay("2026-11-29").night, stored.night)
    }

    func testAHalfNightEditedByHandIsLeftAlone() throws {
        let strap = try StrapNight()
        try strap.asleep("29 01:00", "29 04:00")
        try strap.derive()
        try strap.editByHand("29 00:30", "29 06:00")
        let stored = try strap.storedDay("2026-11-29")

        try strap.asleep("29 04:00", "29 05:00")
        try strap.derive()

        XCTAssertEqual(try strap.storedDay("2026-11-29").night, stored.night)
    }

    // MARK: - The one-time run

    func testOldNightsAreWorkedOutAgainOnce() throws {
        let strap = try StrapNight()
        for (evening, morning, day) in [("27", "28", "2026-11-28"), ("28", "29", "2026-11-29")] {
            try strap.asleep("\(evening) 22:00", "\(evening) 23:00")
            try strap.awake("\(evening) 23:00", "\(evening) 23:30")
            try strap.asleep("\(evening) 23:30", "\(morning) 02:00")
            try strap.storeOldNight(day, "\(evening) 23:30", "\(morning) 02:00")
        }

        try strap.store.recalculateAutomaticNightsOnce(calendar: strap.calendar)

        try strap.assertNight("27 22:00", "28 02:00", day: "2026-11-28")
        try strap.assertNight("28 22:00", "29 02:00")

        try strap.setMetric("tst_min", 1)
        try strap.store.recalculateAutomaticNightsOnce(calendar: strap.calendar)

        XCTAssertEqual(try strap.metric("tst_min"), 1, "a second app start does not work it out again")
    }

    func testTheOneTimeRunNeverTouchesADayEditedByHand() throws {
        let strap = try StrapNight()
        try strap.asleep("28 22:00", "28 23:00")
        try strap.awake("28 23:00", "28 23:30")
        try strap.asleep("28 23:30", "29 02:00")
        try strap.storeOldNight("2026-11-29", "28 23:30", "29 02:00")
        try strap.editByHand("28 22:00", "29 02:00")
        let stored = try strap.storedDay("2026-11-29")

        try strap.store.recalculateAutomaticNightsOnce(calendar: strap.calendar)

        XCTAssertEqual(try strap.storedDay("2026-11-29"), stored)
    }

    func testTheOneTimeRunKeepsWhatTheStrapDataCannotCover() throws {
        let strap = try StrapNight()
        try strap.storeOldNight("2026-11-20", "19 22:00", "20 05:00")
        // Strap data starts at midnight, after this night had already begun.
        try strap.storeOldNight("2026-11-27", "26 21:00", "27 04:00")
        try strap.asleep("27 00:00", "27 04:00")
        let noData = try strap.storedDay("2026-11-20")
        let halfCovered = try strap.storedDay("2026-11-27")

        try strap.store.recalculateAutomaticNightsOnce(calendar: strap.calendar)

        XCTAssertEqual(try strap.storedDay("2026-11-20"), noData)
        XCTAssertEqual(try strap.storedDay("2026-11-27"), halfCovered)
    }

    // MARK: - Naps

    func testALowStillBlockInTheAfternoonIsSuggestedAsANapOnceAndStaysDismissed() throws {
        let strap = try StrapNight()
        try strap.moving("29 12:00", "29 14:00")
        try strap.record("29 14:00", "29 14:40", state: 1, hr: 55, rrMs: 1000, skinC: 34, accel: (0.01, 0.01, 0.99))
        try strap.moving("29 14:40", "29 15:30")
        try strap.derive()

        let naps = try strap.naps()
        XCTAssertEqual(naps.count, 1)

        try WhoopAnalyticsStore(strap.store.db).updateProposalStatus(id: try XCTUnwrap(naps.first).id, status: "dismissed")
        try strap.moving("29 15:30", "29 15:40")
        try strap.derive()

        XCTAssertEqual(try strap.naps().map(\.status), ["dismissed"])
    }

    func testSleepAfterAWakeUpInTheNightIsNotOfferedAsANap() throws {
        let strap = try StrapNight()
        try strap.asleep("28 23:00", "29 02:00")
        try strap.moving("29 02:00", "29 02:30")
        try strap.asleep("29 02:30", "29 05:00")
        try strap.moving("29 05:00", "29 07:00")

        try strap.derive()

        XCTAssertEqual(try strap.naps().count, 0)
    }
}

extension StrapNight {
    /// Everything stored for one day's night, for before/after comparison.
    struct StoredDay: Equatable {
        let night: [String]
        let edit: WhoopSleepOverrideRecord?
    }

    func storedDay(_ day: String) throws -> StoredDay {
        let metrics = try store.db.query(
            "SELECT key || '=' || value AS line FROM metric_series WHERE date = ? AND key NOT IN ('strain', 'trimp', 'steps') ORDER BY key",
            [.text(day)])
        let results = try store.db.query("""
            SELECT algo_version || ' ' || window_json || ' ' || computed_at || ' ' || IFNULL(rmssd, '-') AS line
            FROM day_result WHERE day_id = ? ORDER BY algo_version
            """, [.text(day)])
        return StoredDay(night: (metrics + results).map { $0.text("line") },
                         edit: try WhoopAnalyticsStore(store.db).sleepOverride(for: day))
    }

    func setMetric(_ key: String, _ value: Double, _ day: String = "2026-11-29") throws {
        try store.db.execute("INSERT OR REPLACE INTO metric_series (date, key, value) VALUES (?, ?, ?)",
                             [.text(day), .text(key), .double(value)])
    }

    func editByHand(_ from: String, _ to: String, day: String = "2026-11-29") throws {
        try WhoopAnalyticsStore(store.db).upsertSleepOverride(dayId: day, startTs: at(from), endTs: at(to), nowSec: at(to))
    }

    /// A night as an earlier app version stored it.
    func storeOldNight(_ day: String, _ from: String, _ to: String) throws {
        try setMetric("tst_min", Double(at(to) - at(from)) / 60, day)
        try setMetric("rmssd", 40, day)
        try store.db.execute("""
            INSERT INTO day_result (day_id, algo_version, payload_json, window_json, computed_at, finalized)
            VALUES (?, 113, '{}', ?, ?, 1)
            """, [.text(day), .text("{\"onset_ms\":\(at(from) * 1000),\"offset_ms\":\(at(to) * 1000)}"), .int(at(to) * 1000)])
    }

    func naps() throws -> [WhoopActivityProposal] {
        try WhoopAnalyticsStore(store.db).activityProposals().filter { $0.kind == "nap" }
    }
}
