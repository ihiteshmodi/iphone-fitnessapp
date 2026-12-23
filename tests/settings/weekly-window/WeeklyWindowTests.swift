import XCTest
@testable import FitnessCore

final class WeeklyWindowTests: XCTestCase {
    func testDefaultConfigUsesStrictMondayToSundayCalendarWeek() throws {
        let db = try Database.inMemory()
        let defaults = try AppDefaultsStore(db).load()

        XCTAssertEqual(defaults.weeklyWindow.mode, .calendarWeek)
        XCTAssertEqual(defaults.weeklyWindow.startWeekday, 1)
        XCTAssertEqual(defaults.weeklyWindow.rollingDays, 7)

        let wed = try XCTUnwrap(ISODate("2026-12-02"))
        let span = defaults.weeklyWindow.resolve(asOf: wed)
        XCTAssertEqual(span.startDay, ISODate("2026-11-30"))
        XCTAssertEqual(span.endDay, ISODate("2026-12-06"))
        XCTAssertEqual(span.effectiveEndDay, wed)
        XCTAssertEqual(span.priorStartDay, ISODate("2026-11-23"))
        XCTAssertEqual(span.priorEndDay, ISODate("2026-11-29"))
        XCTAssertEqual(span.cycleKey, "2026-CW-2026-11-30")
        XCTAssertEqual(span.headerTitle, "Mon–Sun HR Zone Targets")
    }

    func testCalendarWeekStartingSundayShiftsCurrentAndPriorBoundaries() throws {
        let cfg = WeeklyWindowConfig(mode: .calendarWeek, startWeekday: 7, rollingDays: 7)
        let mon = try XCTUnwrap(ISODate("2026-11-30"))
        let span = cfg.resolve(asOf: mon)

        XCTAssertEqual(span.startDay, ISODate("2026-11-29"))
        XCTAssertEqual(span.endDay, ISODate("2026-12-05"))
        XCTAssertEqual(span.priorStartDay, ISODate("2026-11-22"))
        XCTAssertEqual(span.priorEndDay, ISODate("2026-11-28"))
        XCTAssertEqual(span.headerTitle, "Sun–Sat HR Zone Targets")
    }

    func testStrictMondayToSundayDashboardExcludesPriorWeekFromCurrentTotalsAndUsesPriorCalendarWeekForProgressionCap() throws {
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)

        var snapDefaults = try AppDefaultsStore(fitnessDb).load()
        snapDefaults.weeklyWindow = WeeklyWindowConfig(mode: .calendarWeek, startWeekday: 1, rollingDays: 7)
        try AppDefaultsStore(fitnessDb).save(snapDefaults)

        try fitnessDb.execute("INSERT INTO exercises (id, name, muscle, source) VALUES (1, 'Bench Press', 'Chest', 'library')")
        for i in 1...30 {
            try fitnessDb.execute(
                "INSERT INTO set_logs (performed_on, exercise_id, weight_kg, reps) VALUES ('2026-11-26', 1, 80, ?)",
                [.int(Int64(8 + (i % 2)))]
            )
        }
        for i in 1...20 {
            try fitnessDb.execute(
                "INSERT INTO set_logs (performed_on, exercise_id, weight_kg, reps) VALUES ('2026-11-30', 1, 82.5, ?)",
                [.int(Int64(8 + (i % 2)))]
            )
        }

        let sessionSvc = WorkoutSessionService(fitnessDb: fitnessDb)
        let friStart: Int64 = 1_795_773_600
        _ = try sessionSvc.startSession(id: "fri-z2", performedOn: ISODate("2026-11-27")!, kind: .easyCardio, sport: "Zone 2 Run", startTs: friStart)
        try fitnessDb.execute(
            "UPDATE workout_sessions SET end_ts = ?, zone2_sec = 3600 WHERE id = 'fri-z2'",
            [.int(friStart + 3600)]
        )

        let monStart: Int64 = 1_796_032_800
        _ = try sessionSvc.startSession(id: "mon-z2", performedOn: ISODate("2026-11-30")!, kind: .easyCardio, sport: "Zone 2 Run", startTs: monStart)
        try fitnessDb.execute(
            "UPDATE workout_sessions SET end_ts = ?, zone2_sec = 2400 WHERE id = 'mon-z2'",
            [.int(monStart + 2400)]
        )

        let wed = try XCTUnwrap(ISODate("2026-12-02"))
        let dash = try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: wed)

        XCTAssertEqual(dash.coaching.evaluation.firstSlotMinutes, 40)
        XCTAssertEqual(dash.coaching.weeklyLiftingHours, 70.0 / 60.0, accuracy: 0.02)
        XCTAssertFalse(dash.coaching.evaluation.weeklyProgressionExceeded)
    }

    func testRollingTenDayWindowIncludesSessionsAcrossFullTenDaySpanAndPersists() throws {
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)

        var defaults = try AppDefaultsStore(fitnessDb).load()
        defaults.weeklyWindow = WeeklyWindowConfig(mode: .rollingDays, startWeekday: 1, rollingDays: 10)
        try AppDefaultsStore(fitnessDb).save(defaults)

        let reloaded = try AppDefaultsStore(fitnessDb).load()
        XCTAssertEqual(reloaded.weeklyWindow, WeeklyWindowConfig(mode: .rollingDays, startWeekday: 1, rollingDays: 10))

        let sessionSvc = WorkoutSessionService(fitnessDb: fitnessDb)
        let s1: Int64 = 1_795_341_600
        _ = try sessionSvc.startSession(id: "nov22-z2", performedOn: ISODate("2026-11-22")!, kind: .easyCardio, sport: "Cycling", startTs: s1)
        try fitnessDb.execute("UPDATE workout_sessions SET end_ts = ?, zone2_sec = 2700 WHERE id = 'nov22-z2'", [.int(s1 + 2700)])

        let s2: Int64 = 1_796_032_800
        _ = try sessionSvc.startSession(id: "nov30-z4", performedOn: ISODate("2026-11-30")!, kind: .intervals, sport: "HIIT", startTs: s2)
        try fitnessDb.execute("UPDATE workout_sessions SET end_ts = ?, zone4_sec = 1800 WHERE id = 'nov30-z4'", [.int(s2 + 1800)])

        let nov30 = try XCTUnwrap(ISODate("2026-11-30"))
        let dash = try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: nov30)

        XCTAssertEqual(dash.coaching.evaluation.firstSlotMinutes, 45)
        XCTAssertEqual(dash.coaching.evaluation.secondSlotMinutes, 30)
        XCTAssertTrue(dash.coaching.weeklyZoneWindowLabel.contains("11-21"))
    }
}
