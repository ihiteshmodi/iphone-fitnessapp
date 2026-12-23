import XCTest
@testable import FitnessCore

/// T15 scenarios from ai-analysis-export.feature: the checklist, body measurements, workouts and the heart-rate curve. Today is 2026-10-20.
final class AiExportSectionsTests: XCTestCase {
    private let today = ISODate("2026-10-20")!
    private var db: Database!
    private var whoop: Database!
    /// 2026-10-05 07:00 UTC.
    private let fiveOctStart: Int64 = 1_791_183_600

    override func setUpWithError() throws {
        db = try Database.inMemory()
        whoop = try WhoopStore.inMemory().db
    }

    private func json(_ selection: AiExportSelection, range: AiExportRange = .months(3), markers: AiMarkerSelection = .all,
                      withWhoop: Bool = true) throws -> [String: Any] {
        let catalogue = try LabCatalogue(data: Data(#"{"markers": [{"id": "a", "name": "A", "chapter": "X", "units": [{"unit": "u", "default": true}]}]}"#.utf8))
        let service = AiAnalysisExportService(db, catalogue: catalogue, whoopDb: withWhoop ? whoop : nil)
        let data = try service.json(range: range, markers: markers, sections: selection, today: today)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func addBenchSession() throws {
        try db.execute("INSERT INTO exercises (id, name, muscle, source) VALUES (1, 'Bench Press', 'Chest', 'library')")
        try db.execute("""
            INSERT INTO workout_sessions (id, performed_on, kind, sport, start_ts, end_ts, avg_hr, max_hr, zone0_sec, zone1_sec, zone2_sec, zone3_sec, zone4_sec, zone5_sec)
            VALUES ('s-5oct', '2026-10-05', 'lifting', 'Strength', ?, ?, 110, 150, 300, 1800, 1200, 240, 60, 0)
            """, [.int(fiveOctStart), .int(fiveOctStart + 3600)])
        try db.execute("INSERT INTO set_logs (performed_on, exercise_id, weight_kg, reps, logged_at_ts, session_id) VALUES ('2026-10-05', 1, 60, 8, ?, 's-5oct')",
                       [.int(fiveOctStart + 600)])
        try db.execute("INSERT INTO set_logs (performed_on, exercise_id, weight_kg, reps, logged_at_ts, session_id) VALUES ('2026-10-05', 1, 62.5, 6, ?, 's-5oct')",
                       [.int(fiveOctStart + 900)])
    }

    private func addRun(day: String, id: String, start: Int64) throws {
        try db.execute("""
            INSERT INTO workout_sessions (id, performed_on, kind, sport, start_ts, end_ts, avg_hr, max_hr, zone2_sec)
            VALUES (?, ?, 'easy_cardio', 'Cardio / Run', ?, ?, 130, 142, 1800)
            """, [.text(id), .text(day), .int(start), .int(start + 1800)])
    }

    private func addOneHz(from start: Int64, seconds: Int, bpm: Int) throws {
        try whoop.execute("BEGIN")
        for second in 0..<seconds {
            let ts = start + Int64(second)
            try whoop.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, ?)", [.int(ts * 1000), .int(ts), .int(ts), .int(Int64(bpm + second / 60))])
        }
        try whoop.execute("COMMIT")
    }

    // MARK: Checklist

    func testEveryBoxIsTickedByDefaultExceptTheHeartRateCurve() {
        XCTAssertEqual(AiExportSelection.defaults.sections, Set(AiExportSection.allCases).subtracting([.workoutHrCurve]))
    }

    func testTickingTheCurveTicksWorkoutsAndUntickingWorkoutsUnticksTheCurve() {
        let withCurve = AiExportSelection(sections: [.bloodwork]).setting(.workoutHrCurve, to: true)
        XCTAssertEqual(withCurve.sections, [.bloodwork, .workouts, .workoutHrCurve])

        XCTAssertEqual(withCurve.setting(.workouts, to: false).sections, [.bloodwork])
    }

    func testIncludedNamesAreListedInFileOrder() {
        XCTAssertEqual(AiExportSelection(sections: [.workouts, .bloodwork, .dietPlans]).included, ["diet_plans", "bloodwork", "workouts"])
    }

    func testTheLastChoicesAreRememberedInOneSettingsKey() throws {
        let store = AiExportSelectionStore(db)
        XCTAssertEqual(try store.load(), .defaults)

        try store.save(AiExportSelection(sections: [.supplements, .bloodwork]))

        XCTAssertEqual(try AiExportSelectionStore(db).load().sections, [.supplements, .bloodwork])
        XCTAssertEqual(try db.query("SELECT value FROM settings WHERE key = 'ai_export_sections'").count, 1)
    }

    func testAnUnreadableRememberedValueFallsBackToTheDefaults() throws {
        try db.execute("INSERT INTO settings (key, value) VALUES ('ai_export_sections', 'nonsense,,')")

        XCTAssertEqual(try AiExportSelectionStore(db).load(), .defaults)
    }

    func testNothingTickedIsRefusedWithAClearMessageByTheServiceAndTheStore() throws {
        let none = AiExportSelection(sections: [])

        XCTAssertTrue(none.isEmpty)
        XCTAssertThrowsError(try json(none)) { XCTAssertEqual(($0 as? ValidationError)?.message, "Tick at least one thing to export.") }
        XCTAssertThrowsError(try AiExportSelectionStore(db).save(none)) { XCTAssertEqual(($0 as? ValidationError)?.message, "Tick at least one thing to export.") }
    }

    func testOnlyBloodworkGivesOnlyBloodworkKeysAndASectionGuideToMatch() throws {
        let file = try json(AiExportSelection(sections: [.bloodwork]))

        XCTAssertEqual((file["meta"] as? [String: Any])?["included"] as? [String], ["bloodwork"])
        XCTAssertEqual(Set(file.keys), ["guide", "meta", "lab_draws", "lab_patterns", "lab_discordances"])
        let guide = try XCTUnwrap(file["guide"] as? [String: Any])
        XCTAssertEqual(Set(try XCTUnwrap(guide["sections"] as? [String: String]).keys), ["lab_draws", "lab_patterns", "lab_discordances"])
    }

    func testBloodworkTickedWithoutACatalogueAndNothingElseIsRefused() throws {
        let service = AiAnalysisExportService(db, catalogue: nil)

        XCTAssertThrowsError(try service.json(range: .months(3), markers: .all, sections: AiExportSelection(sections: [.bloodwork]), today: today)) {
            XCTAssertEqual(($0 as? ValidationError)?.message, "Bloodwork is not available on this device yet, so there is nothing to export.")
        }
    }

    // MARK: Body

    func testBodyMeasurementsInsideTheRangeComeWithSiteUnitAndValue() throws {
        try LogBodyMetrics(db).logWeight(kg: 79.9, on: ISODate("2026-10-10")!)
        let measurements = MeasurementService(db, clock: FixedClock(today))
        _ = try measurements.logReading(site: "Waist", inches: 34, on: "2026-06-01")
        _ = try measurements.logReading(site: "Waist", inches: 33.5, on: "2026-10-12")
        _ = try measurements.logReading(site: "Body Fat", inches: 18.2, on: "2026-10-12")

        let file = try json(AiExportSelection(sections: [.body]))

        XCTAssertEqual((file["body_weight"] as? [[String: Any]])?.map { $0["kg"] as? Double }, [79.9])
        let rows = try XCTUnwrap(file["body_measurements"] as? [[String: Any]])
        XCTAssertEqual(rows.map { $0["site"] as? String }, ["Body Fat", "Waist"])
        let waist = try XCTUnwrap(rows.first { ($0["site"] as? String) == "Waist" })
        XCTAssertEqual(waist["unit"] as? String, "in")
        XCTAssertEqual((waist["readings"] as? [[String: Any]])?.map { $0["date"] as? String }, ["2026-10-12"])
        XCTAssertEqual((waist["readings"] as? [[String: Any]])?.map { $0["value"] as? Double }, [33.5])
        XCTAssertEqual(rows.first { ($0["site"] as? String) == "Body Fat" }?["unit"] as? String, "%")
    }

    func testWithNoMeasurementInTheRangeEachSitesLatestReadingBeforeTheEndIsGivenAndTagged() throws {
        let measurements = MeasurementService(db, clock: FixedClock(today))
        _ = try measurements.logReading(site: "Waist", inches: 34, on: "2026-05-01")
        _ = try measurements.logReading(site: "Waist", inches: 33.8, on: "2026-06-01")
        _ = try measurements.logReading(site: "Chest", inches: 40, on: "2026-04-10")

        let rows = try XCTUnwrap(try json(AiExportSelection(sections: [.body]))["body_measurements"] as? [[String: Any]])

        XCTAssertEqual(rows.map { $0["site"] as? String }, ["Chest", "Waist"])
        XCTAssertEqual(rows.map { $0["as_of_date"] as? String }, ["2026-04-10", "2026-06-01"])
        XCTAssertEqual(rows.compactMap { $0["outside_export_window"] as? Bool }, [true, true])
        let waist = try XCTUnwrap(rows.last?["readings"] as? [[String: Any]])
        XCTAssertEqual(waist.map { $0["value"] as? Double }, [33.8])
    }

    func testMeasurementsInTheRangeCarryNoTagsAndOneAfterTheEndLeavesANote() throws {
        let measurements = MeasurementService(db, clock: FixedClock(today))
        _ = try measurements.logReading(site: "Waist", inches: 33.5, on: "2026-10-12")

        let inside = try XCTUnwrap(try json(AiExportSelection(sections: [.body]))["body_measurements"] as? [[String: Any]])
        XCTAssertNil(inside.first?["as_of_date"])
        XCTAssertNil(inside.first?["outside_export_window"])

        let beforeIt = try json(AiExportSelection(sections: [.body]), range: .custom(from: date("2026-09-01"), to: date("2026-09-30")))
        XCTAssertEqual(beforeIt["body_measurements"] as? [String: String], ["note": "Nothing recorded on or before 2026-09-30"])
    }

    // MARK: Workouts

    func testEachSessionHasItsSummaryZoneMinutesAndExercisesAsWeightRepsSets() throws {
        try addBenchSession()
        try addRun(day: "2026-10-08", id: "run-8oct", start: fiveOctStart + 3 * 86_400)
        try addRun(day: "2026-05-01", id: "old-run", start: fiveOctStart - 150 * 86_400)

        let file = try json(AiExportSelection(sections: [.workouts]))

        XCTAssertEqual((file["meta"] as? [String: Any])?["included"] as? [String], ["workouts"])
        let sessions = try XCTUnwrap(file["workouts"] as? [[String: Any]])
        XCTAssertEqual(sessions.map { $0["date"] as? String }, ["2026-10-05", "2026-10-08"])
        let lift = sessions[0]
        XCTAssertEqual(lift["type"] as? String, "Strength")
        XCTAssertEqual(lift["minutes"] as? Double, 60)
        XCTAssertEqual(lift["avg_hr"] as? Int, 110)
        XCTAssertEqual(lift["peak_hr"] as? Int, 150)
        let zones = try XCTUnwrap(lift["zone_minutes"] as? [String: Double])
        XCTAssertEqual(["zone_0", "zone_1", "zone_2", "zone_3", "zone_4", "zone_5"].map { zones[$0] }, [5, 30, 20, 4, 1, 0])
        let bench = try XCTUnwrap((lift["exercises"] as? [[String: Any]])?.first)
        XCTAssertEqual(bench["name"] as? String, "Bench Press")
        XCTAssertEqual(bench["sets"] as? [[Double]], [[60, 8], [62.5, 6]])
        XCTAssertEqual(sessions[1]["type"] as? String, "Cardio / Run")
        XCTAssertEqual((sessions[1]["exercises"] as? [Any])?.count, 0)
        XCTAssertNil(lift["hr_curve"])
    }

    func testSetsOnADayWithNoRecordedSessionStillAppearAsOneStrengthSession() throws {
        try db.execute("INSERT INTO exercises (id, name, muscle, source) VALUES (1, 'Squat', 'Quads', 'library')")
        try db.execute("INSERT INTO set_logs (performed_on, exercise_id, weight_kg, reps) VALUES ('2026-10-07', 1, 100, 5)")
        try db.execute("INSERT INTO set_logs (performed_on, exercise_id, weight_kg, reps) VALUES ('2026-10-07', 1, 100, 4)")

        let sessions = try XCTUnwrap(try json(AiExportSelection(sections: [.workouts]))["workouts"] as? [[String: Any]])

        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions[0]["type"] as? String, "Strength")
        XCTAssertEqual(sessions[0]["date"] as? String, "2026-10-07")
        XCTAssertEqual(((sessions[0]["exercises"] as? [[String: Any]])?.first)?["sets"] as? [[Double]], [[100, 5], [100, 4]])
        XCTAssertEqual(sessions[0]["avg_hr"] as? NSNull, NSNull())
    }

    func testTheHeartRateCurveHasOnePointPerMinuteAndOnlyWhenTicked() throws {
        try addBenchSession()
        try addOneHz(from: fiveOctStart, seconds: 600, bpm: 100)

        let without = try json(AiExportSelection(sections: [.workouts]))
        let with = try json(AiExportSelection(sections: [.workouts, .workoutHrCurve]))

        XCTAssertNil(((without["workouts"] as? [[String: Any]])?.first)?["hr_curve"])
        let curve = try XCTUnwrap(((with["workouts"] as? [[String: Any]])?.first)?["hr_curve"] as? [String: Any])
        XCTAssertEqual(curve["step_seconds"] as? Int, 60)
        XCTAssertEqual(curve["start_ts"] as? Int, Int(fiveOctStart))
        let bpm = try XCTUnwrap(curve["bpm"] as? [Any])
        XCTAssertEqual(bpm.prefix(10).compactMap { $0 as? Int }, [100, 101, 102, 103, 104, 105, 106, 107, 108, 109], "1-minute averages, not 600 raw points")
        XCTAssertTrue(bpm.dropFirst(10).allSatisfy { $0 is NSNull }, "minutes with no heart-rate data are null")
        XCTAssertEqual((with["meta"] as? [String: Any])?["included"] as? [String], ["workouts", "workout_hr_curve"])
    }

    func testTheCurveAloneBringsTheWorkoutsAlong() throws {
        try addBenchSession()

        let file = try json(AiExportSelection(sections: [.workoutHrCurve]))

        XCTAssertEqual((file["meta"] as? [String: Any])?["included"] as? [String], ["workouts", "workout_hr_curve"])
        XCTAssertNotNil(file["workouts"])
    }

    func testTheCurveIsNullWhenThereIsNoHeartRateDatabase() throws {
        try addBenchSession()

        let sessions = try XCTUnwrap(try json(AiExportSelection(sections: [.workouts, .workoutHrCurve]), withWhoop: false)["workouts"] as? [[String: Any]])

        XCTAssertEqual(sessions.first?["hr_curve"] as? NSNull, NSNull())
    }

    func testThreeMonthsOfSessionsStayUnder300KBAtSummaryLevel() throws {
        try db.execute("INSERT INTO exercises (id, name, muscle, source) VALUES (1, 'Bench Press', 'Chest', 'library'), (2, 'Row', 'Back', 'library'), (3, 'Squat', 'Quads', 'library'), (4, 'Curl', 'Biceps', 'library'), (5, 'Press', 'Shoulders', 'library'), (6, 'Dip', 'Triceps', 'library')")
        try db.execute("BEGIN")
        for day in 0..<65 {
            let start = fiveOctStart - Int64(day) * 86_400 * 3 / 2
            let date = today.adding(days: -day * 3 / 2)
            try db.execute("""
                INSERT INTO workout_sessions (id, performed_on, kind, sport, start_ts, end_ts, avg_hr, max_hr, zone0_sec, zone1_sec, zone2_sec, zone3_sec, zone4_sec, zone5_sec)
                VALUES (?, ?, 'lifting', 'Strength', ?, ?, 112, 160, 300, 1800, 1200, 240, 60, 0)
                """, [.text("s\(day)"), .text(date.string), .int(start), .int(start + 3600)])
            for exercise in 1...6 {
                for set in 0..<4 {
                    try db.execute("INSERT INTO set_logs (performed_on, exercise_id, weight_kg, reps, logged_at_ts, session_id) VALUES (?, ?, ?, ?, ?, ?)",
                                   [.text(date.string), .int(Int64(exercise)), .double(62.5 + Double(exercise)), .int(8 + Int64(set)), .int(start + Int64(exercise * 400 + set * 60)), .text("s\(day)")])
                }
            }
        }
        try db.execute("COMMIT")

        let service = AiAnalysisExportService(db, catalogue: nil)
        let summary = try service.json(range: .months(3), markers: .all, sections: AiExportSelection(sections: [.workouts]), today: today)

        let sessions = try XCTUnwrap(JSONSerialization.jsonObject(with: summary) as? [String: Any])["workouts"] as? [[String: Any]]
        XCTAssertGreaterThan(try XCTUnwrap(sessions).count, 50)
        XCTAssertLessThan(summary.count, 300_000)
        XCTAssertGreaterThan(summary.count, 50_000)
    }
}
