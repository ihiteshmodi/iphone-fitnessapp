import XCTest
@testable import FitnessCore

/// Round 6 / T8 scenarios from zone-detail-sheets.feature: ticking which activities count, and Summarize by Category.
final class ZoneTickTests: XCTestCase {
    private let day = ISODate("2026-12-16")!
    private let week = ZoneDateRange(start: ISODate("2026-12-14")!, end: ISODate("2026-12-20")!)
    private let slot = ZoneSlot(position: .first, zoneRange: 2...3, weeklyTargetMinutes: 180)

    private func row(_ id: String, _ category: ZoneSourceCategory, _ minutes: Int, avg: Int? = nil, peak: Int? = nil) -> WeeklyZoneContribution {
        WeeklyZoneContribution(id: id, date: day, name: category.title, category: category, avgHr: avg, peakHr: peak, minutes: minutes)
    }

    private var exampleRows: [WeeklyZoneContribution] {
        [row("s", .strength, 120), row("o", .outsideWorkouts, 45), row("w", .postMealWalk, 40), row("d", .detectedCardio, 20)]
    }

    private func model(off: Set<ZoneSourceCategory>) -> ZoneDetailModel {
        ZoneDetailModel.build(focus: slot, range: week, rows: exampleRows, excluded: off)
    }

    func testOnlyTickedTypesCountTowardTheTarget() {
        let all = model(off: [])
        XCTAssertEqual(all.totalMinutes, 225)
        XCTAssertTrue(all.targetMet)

        let noWalk = model(off: [.postMealWalk])
        XCTAssertEqual(noWalk.totalMinutes, 185)
        XCTAssertTrue(noWalk.targetMet)

        let noWalkNoOutside = model(off: [.postMealWalk, .outsideWorkouts])
        XCTAssertEqual(noWalkNoOutside.totalMinutes, 140)
        XCTAssertFalse(noWalkNoOutside.targetMet)
        XCTAssertEqual(noWalkNoOutside.linePoints.last?.runningTotal, 140)
        XCTAssertEqual(noWalkNoOutside.shares.map(\.category), [.strength, .detectedCardio])
        XCTAssertEqual(noWalkNoOutside.countedRows.map(\.id), ["s", "d"])
    }

    func testACardSaysHowManyTypesAreOff() {
        XCTAssertEqual(slot.cardProgress(done: 140, typesOff: 2), "140/180m · 2 types off")
        XCTAssertEqual(slot.cardProgress(done: 185, typesOff: 1), "185/180m · 1 type off")
        XCTAssertEqual(slot.cardProgress(done: 140, typesOff: 0), "140/180m · 40m left")
    }

    func testEverythingUntickedShowsZeroWithItsOwnMessage() {
        let none = model(off: Set(ZoneSourceCategory.allCases))

        XCTAssertEqual(none.totalMinutes, 0)
        XCTAssertEqual(none.emptyMessage, "No ticked activity has minutes in this range")
    }

    func testSummarizeGivesOneCardPerTickedTypeWithWeightedAverageAndPeak() {
        let outside = [(30, 130, 134), (20, 125, 133), (16, 115, 120), (10, 110, 118), (10, 120, 125)]
            .enumerated().map { row("o\($0.offset)", .outsideWorkouts, $0.element.0, avg: $0.element.1, peak: $0.element.2) }
            + [row("o9", .outsideWorkouts, 10)]
        let rows = outside + [row("w", .postMealWalk, 25), row("s", .strength, 30, avg: 140, peak: 160)]

        let summaries = ZoneDetailModel.build(focus: slot, range: week, rows: rows, excluded: [.strength]).summaries

        // (30×130 + 20×125 + 16×115 + 10×110 + 10×120) / 86 = 122.6; the 10 minutes without heart rate are left out.
        XCTAssertEqual(summaries.map(\.text), [
            "Outside workouts (6 entries) · 96 min · Avg 123 · Peak 134",
            "Post-Meal Walk (1 entry) · 25 min · Avg — · Peak —",
        ])
    }

    func testDetectedActivitiesAreTheirOwnType() {
        func session(_ id: String, _ kind: WhoopCardioSessionKind, _ sport: String) -> WorkoutSessionRecord {
            WorkoutSessionRecord(id: id, performedOn: day, kind: kind, sport: sport, startTs: 0, endTs: 600, activeKcal: nil, avgHr: nil,
                                 maxHr: nil, strain: nil, zoneSeconds: [0, 0, 0, 0, 0, 0], longEnduranceExempt: false, notes: nil)
        }
        XCTAssertEqual(ZoneSourceCategory.of(session("auto-1", .easyCardio, "Cycling")), .detectedCardio)
        XCTAssertEqual(ZoneSourceCategory.of(session("auto-2", .easyCardio, "Sports")), .detectedCardio)
        XCTAssertEqual(ZoneSourceCategory.of(session("auto-3", .easyCardio, "Post-Meal Walk")), .postMealWalk)
        XCTAssertEqual(ZoneSourceCategory.of(session("auto-4", .lifting, "Strength")), .strength)
        XCTAssertEqual(ZoneSourceCategory.of(session("manual", .intervals, "HIIT")), .cardio)
    }

    func testCardioHiitIsOfferedOnlyWhenOtherCardioExistsOrIsOff() {
        let usual: [ZoneSourceCategory] = [.strength, .outsideWorkouts, .postMealWalk, .detectedCardio]
        XCTAssertEqual(ZoneSourceCategory.offered(rows: exampleRows, excluded: []), usual)
        XCTAssertEqual(ZoneSourceCategory.offered(rows: [row("h", .cardio, 5)], excluded: []), usual + [.cardio])
        XCTAssertEqual(ZoneSourceCategory.offered(rows: [], excluded: [.cardio]), usual + [.cardio])
    }

    func testTicksAreRememberedPerSlotAndSurviveSavingProfileAndDefaults() throws {
        let db = try Database.inMemory()
        let store = ZoneTickStore(db)
        XCTAssertEqual(try store.load(), ZoneTicks())

        try store.set(.postMealWalk, counted: false, for: .first)
        try store.set(.strength, counted: false, for: .second)
        try store.set(.strength, counted: true, for: .second)
        try AppDefaultsStore(db).save(AppDefaultsSnapshot())

        let ticks = try store.load()
        XCTAssertEqual(ticks.excluded(.first), [.postMealWalk])
        XCTAssertTrue(ticks.excluded(.second).isEmpty)
        XCTAssertFalse(ticks.counts(.postMealWalk, in: .first))
        XCTAssertTrue(ticks.counts(.postMealWalk, in: .second))
    }

    func testTheDashboardCountsOnlyTickedTypesInEveryModeButProgressionCountsEverything() throws {
        let fitnessDb = try Database.inMemory()
        func session(_ id: String, _ date: String, _ kind: WhoopCardioSessionKind, _ sport: String, zone2Minutes: Int) throws {
            let start = Int64(1_795_773_600)
            try WorkoutSessionService(fitnessDb: fitnessDb).startSession(id: id, performedOn: ISODate(date)!, kind: kind, sport: sport, startTs: start)
            try fitnessDb.execute("UPDATE workout_sessions SET end_ts = ?, zone2_sec = ? WHERE id = ?",
                                  [.int(start + Int64(zone2Minutes * 60)), .int(Int64(zone2Minutes * 60)), .text(id)])
        }
        try session("prior", "2026-12-09", .easyCardio, "Cycling", zone2Minutes: 100)
        try session("run", "2026-12-15", .easyCardio, "Run", zone2Minutes: 60)
        try session("walk", "2026-12-15", .easyCardio, "Post-Meal Walk", zone2Minutes: 90)
        try ZoneTickStore(fitnessDb).set(.postMealWalk, counted: false, for: .first)
        var custom = CustomModeSettings.starting
        custom.switches = [.splitAndCap]
        try AppDefaultsStore(fitnessDb).saveCustomMode(custom)

        let dash = try WhoopDashboardPresenter.build(whoopDb: nil, fitnessDb: fitnessDb, on: day)

        for mode in WhoopCoachingMode.allCases {
            let evaluation = try XCTUnwrap(dash.coaching.evaluationsByMode[mode])
            XCTAssertEqual(evaluation.firstSlotMinutes, 60, "\(mode)")
            XCTAssertTrue(evaluation.weeklyProgressionExceeded, "150 min of cardio against 100 last week, \(mode)")
        }
        XCTAssertEqual(dash.coaching.zoneTicks.excluded(.first), [.postMealWalk])
    }

    func testTheStrapPathCountsOnlyTickedTypes() throws {
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        let start = try XCTUnwrap(WhoopSubstrateGates.calendarDayBounds(for: day)).dayStartSec + 40_020
        for ts in start..<(start + 1200) {
            try whoopDb.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, 125)",
                                [.int(ts * 1000), .int(ts), .int(ts)])
        }
        try WorkoutSessionService(fitnessDb: fitnessDb).startSession(id: "walk", performedOn: day, kind: .easyCardio, sport: "Post-Meal Walk", startTs: start)
        try WorkoutSessionService(fitnessDb: fitnessDb).finishSession(id: "walk", endTs: start + 599)
        var defaults = AppDefaultsSnapshot()
        defaults.manualHrZoneBounds = [100, 118, 135, 150, 165]
        try AppDefaultsStore(fitnessDb).save(defaults)

        let before = try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: day)
        try ZoneTickStore(fitnessDb).set(.postMealWalk, counted: false, for: .first)
        let after = try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: day)

        XCTAssertEqual(before.coaching.evaluation.firstSlotMinutes, 20)
        XCTAssertEqual(after.coaching.evaluation.firstSlotMinutes, 10)
    }

    func testAnUntickedLiveWorkoutDoesNotAddItsMinutes() {
        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 120, 140, 160, 175], maxHrBpm: 190)
        let hero = LiveWorkoutHeroPresentation.build(bpm: 128, zones: zones, elapsedSec: 600, firstSlotDoneMin: 12,
                                                     sessionFirstSlotSec: 600, uncountedSlots: [.first])

        XCTAssertEqual(hero.targetProgressText, "Zone 2: 12 min elapsed · target 150 min")
        XCTAssertEqual(hero.lockScreenSubtitle, "Target: 12/150m · Elapsed 10:00")
        XCTAssertEqual(hero.sessionZoneSummaryText, "This session: Z2 10m · Z4–5 0m")
    }
}
