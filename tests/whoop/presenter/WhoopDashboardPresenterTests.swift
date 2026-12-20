import XCTest
@testable import FitnessCore

final class WhoopDashboardPresenterTests: XCTestCase {
    func testTriadOrderRecoveryLeftStrainMiddleSleepRightAndLongevityCoaching() throws {
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)

        // Seed birth_date & sex + Waist measurement (30.5 in -> 77.47 cm) in fitnessDb
        let labSettings = LabSettings(fitnessDb)
        try labSettings.setSex(.male)
        try labSettings.setBirthDate(try XCTUnwrap(ISODate("1996-05-15")))
        let bodyMetrics = LogBodyMetrics(fitnessDb)
        try bodyMetrics.logWeight(kg: 74.8, on: "2026-11-26")
        try fitnessDb.execute("INSERT INTO body_measurements (measured_on, site, inches) VALUES ('2026-11-25', 'Waist', 30.5)")

        // Seed 20 days of metric_series in whoopDb
        let store = WhoopAnalyticsStore(whoopDb)
        for d in 7...26 {
            let day = String(format: "2026-11-%02d", d)
            try store.writeMetric(date: day, key: "readiness", value: 78.0 + Double(d % 5))
            try store.writeMetric(date: day, key: "rmssd", value: 62.0 + Double(d % 6))
            try store.writeMetric(date: day, key: "ln_rmssd", value: log(62.0 + Double(d % 6)))
            try store.writeMetric(date: day, key: "rhr", value: 50.0 - Double(d % 3))
            try store.writeMetric(date: day, key: "resp_rate", value: 14.3)
            try store.writeMetric(date: day, key: "skin_temp_adc", value: 3450.0)
            try store.writeMetric(date: day, key: "strain", value: 12.6)
            try store.writeMetric(date: day, key: "trimp", value: 95.0 + Double(d))
            try store.writeMetric(date: day, key: "tst_min", value: 462.0)
            try store.writeMetric(date: day, key: "deep_min", value: 94.0)
            try store.writeMetric(date: day, key: "rem_min", value: 112.0)
            try store.writeMetric(date: day, key: "light_min", value: 256.0)
            try store.writeMetric(date: day, key: "efficiency", value: 92.0)
            try store.writeMetric(date: day, key: "awakenings", value: 1.0)
            try store.writeMetric(date: day, key: "steps", value: 8900.0)
            try store.writeMetric(date: day, key: "calories_total", value: 2640.0)
            try store.writeMetric(date: day, key: "calories", value: 860.0)
        }

        let targetDay = try XCTUnwrap(ISODate("2026-11-26"))
        let snap = try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: targetDay)

        // Strict triad order requested by owner: Recovery (0-100%, left) · Strain (0-21, middle) · Sleep (hours/%, right)
        XCTAssertEqual(snap.triad.map(\.title), ["Recovery", "Strain", "Sleep"])
        XCTAssertTrue(snap.triad[0].ringLabel.hasSuffix("%"))
        XCTAssertEqual(snap.triad[1].ringLabel, "12.6")
        XCTAssertEqual(snap.triad[1].ringSubLabel, "of 21")
        XCTAssertEqual(snap.triad[2].ringLabel, "7h42")

        XCTAssertEqual(snap.contributors.count, 4)
        XCTAssertNotNil(snap.longevity.fitnessAge)
        XCTAssertEqual(snap.longevity.fitnessAge?.estimator, .nes)
        XCTAssertNotNil(snap.longevity.vitality)
        XCTAssertGreaterThanOrEqual(snap.coaching.ctlSeries.count, 6)
    }

    func testZonesFollowTheBirthDateInTheProfile() throws {
        let day = try XCTUnwrap(ISODate("2026-12-20"))
        func zones(bornOn born: String) throws -> WhoopTrainingZones {
            let fitnessDb = try Database.inMemory()
            let whoopDb = try Database(path: ":memory:")
            try WhoopSubstrateSchema.apply(to: whoopDb)
            try LabSettings(fitnessDb).setBirthDate(try XCTUnwrap(ISODate(born)))
            return try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: day).zones
        }
        let older = try zones(bornOn: "1998-06-09")
        let younger = try zones(bornOn: "2005-06-09")
        XCTAssertEqual(older.boundsBpm[1], 113)
        XCTAssertEqual(younger.boundsBpm[1], 116, "a younger age gives a higher estimated maximum, so Zone 2 starts higher")
    }

    func testDefaultsPreviewUsesTheSameZonesAsTheWorkoutCard() throws {
        let day = try XCTUnwrap(ISODate("2026-12-20"))
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        try LabSettings(fitnessDb).setBirthDate(try XCTUnwrap(ISODate("1998-06-09")))
        try fitnessDb.execute("INSERT OR REPLACE INTO settings (key, value) VALUES ('app_default.one_mile_max_hr', '210')")
        let store = WhoopAnalyticsStore(whoopDb)

        // No resting heart rate on file: 60% to 70% of 210.
        let withoutResting = WhoopDashboardPresenter.zonesForDefaults(whoopDb: whoopDb, ageYears: 28, manualBounds: nil, oneMileMaxHr: 210, on: day)
        XCTAssertEqual(withoutResting.boundsBpm[1], 126)
        XCTAssertEqual(withoutResting.boundsBpm[2] - 1, 146)

        for d in 1...20 { try store.writeMetric(date: String(format: "2026-12-%02d", d), key: "rhr", value: 55) }
        let preview = WhoopDashboardPresenter.zonesForDefaults(whoopDb: whoopDb, ageYears: 28, manualBounds: nil, oneMileMaxHr: 210, on: day)
        XCTAssertEqual(preview.boundsBpm[1], 148, "55 + 60% of (210 − 55)")
        XCTAssertEqual(preview.boundsBpm[2] - 1, 163)

        let card = try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: day).zones
        XCTAssertEqual(preview.boundsBpm, card.boundsBpm, "Defaults shows what the Workout card counts with")
    }

    func testDayWithoutOvernightMetricsBindsHeaderToSelectedDayAndShowsDashesForRecoveryAndSleep() throws {
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        let store = WhoopAnalyticsStore(whoopDb)

        try store.writeMetric(date: "2026-11-26", key: "readiness", value: 51.0)
        try store.writeMetric(date: "2026-11-26", key: "tst_min", value: 467.0)
        try store.writeMetric(date: "2026-11-26", key: "rmssd", value: 82.6)
        try store.writeMetric(date: "2026-11-26", key: "rhr", value: 53.2)

        try store.writeMetric(date: "2026-11-27", key: "strain", value: 12.6)
        try store.writeMetric(date: "2026-11-27", key: "steps", value: 7841.0)

        let snap27 = try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: ISODate("2026-11-27")!)
        XCTAssertEqual(snap27.scoredRecoveryDayId, "2026-11-27")
        XCTAssertEqual(snap27.triad[0].ringLabel, "—")
        XCTAssertEqual(snap27.triad[1].ringLabel, "12.6")
        XCTAssertEqual(snap27.triad[2].ringLabel, "—")
    }

    func testMidnightRelativeSleepOnsetSecNeverProducesNegativeEpochTimestamp() throws {
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        let store = WhoopAnalyticsStore(whoopDb)

        try store.writeMetric(date: "2026-11-26", key: "tst_min", value: 467.0)
        try store.writeMetric(date: "2026-11-26", key: "sleep_onset_sec", value: -22_980.0)
        try whoopDb.execute("""
            INSERT INTO day_result (day_id, algo_version, payload_json, window_json, computed_at, readiness)
            VALUES ('2026-11-26', 124, '{}', '{"onset_ms":1795622820000.0,"offset_ms":1795655730000.0}', 1795660000, 51.35)
            """)

        let snap = try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: ISODate("2026-11-26")!)
        XCTAssertEqual(snap.sleep.onsetSec, 1_795_622_820)
        XCTAssertEqual(snap.sleep.offsetSec, 1_795_655_730)
    }

    func testCoachingRulesAreFedFromRealSessionsAndSetLogs() throws {
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        try WhoopAnalyticsStore(whoopDb).writeMetric(date: "2026-12-16", key: "readiness", value: 70.0)

        let squat = try fitnessDb.addExercise("Back squat", muscle: "Quads")
        let rdl = try fitnessDb.addExercise("Romanian deadlift", muscle: "Hamstrings")
        for _ in 0..<5 { try fitnessDb.addSet(exercise: squat, on: "2026-12-14", weight: 100, reps: 5) }
        for _ in 0..<3 { try fitnessDb.addSet(exercise: rdl, on: "2026-12-14", weight: 80, reps: 8) }
        try fitnessDb.addSet(exercise: squat, on: "2026-11-09", weight: 60, reps: 8, deload: true)
        let service = WorkoutSessionService(fitnessDb: fitnessDb)
        _ = try service.startSession(id: "tue-intervals", performedOn: date("2026-12-15"), kind: .intervals, sport: "HIIT", startTs: 1_797_000_000)
        _ = try service.finishSession(id: "tue-intervals", endTs: 1_797_002_700)

        let snap = try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: date("2026-12-16"))
        XCTAssertTrue(snap.coaching.trainingPattern.intervalNearHeavyLegDay)
        XCTAssertEqual(snap.coaching.evaluation.intervalLegStatus, .warning)
        XCTAssertEqual(snap.coaching.evaluation.loadSpacingStatus, .ok)
        XCTAssertEqual(snap.coaching.trainingPattern.trainingBlockWeek, 6)
        XCTAssertTrue(snap.coaching.evaluation.deloadRecommended)
        XCTAssertFalse(try SettingsRepository(fitnessDb).load().deload.enabled, "a recommendation never turns Deload Mode on")
    }

    func testThreeRedDaysRecommendADeloadWithoutStartingOne() throws {
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        let store = WhoopAnalyticsStore(whoopDb)
        for (day, score) in [("2026-12-14", 28.0), ("2026-12-15", 31.0), ("2026-12-16", 22.0)] {
            try store.writeMetric(date: day, key: "readiness", value: score)
        }

        let snap = try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: date("2026-12-16"))
        XCTAssertTrue(snap.coaching.evaluation.deloadRecommended)
        XCTAssertEqual(snap.readinessHeadline, "Rest / Deload recommended")
        XCTAssertFalse(try SettingsRepository(fitnessDb).load().deload.enabled)
    }

    func testNoTrainingDataNeverShowsAGreenRule() throws {
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        try WhoopAnalyticsStore(whoopDb).writeMetric(date: "2026-12-16", key: "readiness", value: 70.0)

        for db in [nil, whoopDb] {
            let snap = try WhoopDashboardPresenter.build(whoopDb: db, fitnessDb: fitnessDb, on: date("2026-12-16"))
            XCTAssertEqual(snap.coaching.evaluation.loadSpacingStatus, .notEnoughData)
            XCTAssertEqual(snap.coaching.evaluation.intervalLegStatus, .notEnoughData)
            XCTAssertFalse(snap.coaching.evaluation.deloadRecommended)
        }
    }
}
