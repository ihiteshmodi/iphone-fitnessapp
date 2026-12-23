import XCTest
@testable import FitnessCore

final class ZoneDetailModelTests: XCTestCase {
    private func day(_ s: String) -> ISODate { ISODate(s)! }
    private func row(_ id: String, _ date: String, _ minutes: Int, name: String = "Strength",
                     category: ZoneSourceCategory = .strength, avg: Int? = nil, peak: Int? = nil) -> WeeklyZoneContribution {
        WeeklyZoneContribution(id: id, date: day(date), name: name, category: category, avgHr: avg, peakHr: peak, minutes: minutes)
    }

    // MARK: - T1 range stepping

    func testOpensOnTheCurrentCalendarWeek() {
        let range = ZoneDateRange.current(window: WeeklyWindowConfig(), today: day("2026-12-16"))
        XCTAssertEqual(range, ZoneDateRange(start: day("2026-12-14"), end: day("2026-12-20")))
        XCTAssertEqual(range.fullLabel, "2026-12-14 → 2026-12-20")
        XCTAssertEqual(range.shortLabel, "12-14 → 12-20")
    }

    func testSundayStartedWeekOpensSunToSat() {
        let range = ZoneDateRange.current(window: WeeklyWindowConfig(startWeekday: 7), today: day("2026-12-16"))
        XCTAssertEqual(range, ZoneDateRange(start: day("2026-12-13"), end: day("2026-12-19")))
    }

    func testPreviousWeekTwiceMovesBack14DaysAndNextUndoesIt() {
        let start = ZoneDateRange(start: day("2026-12-14"), end: day("2026-12-20"))
        let twice = start.previous().previous()
        XCTAssertEqual(twice, ZoneDateRange(start: day("2026-11-30"), end: day("2026-12-06")))
        XCTAssertEqual(twice.next().next(), start)
    }

    func testRollingWindowStepsByItsLength() {
        let window = WeeklyWindowConfig(mode: .rollingDays, rollingDays: 10)
        let range = ZoneDateRange.current(window: window, today: day("2026-12-20"))
        XCTAssertEqual(range, ZoneDateRange(start: day("2026-12-11"), end: day("2026-12-20")))
        XCTAssertEqual(range.previous(), ZoneDateRange(start: day("2026-12-01"), end: day("2026-12-10")))
    }

    func testNextIsOfferedOnlyWhenTheRangeEndsBeforeToday() {
        let week = ZoneDateRange(start: day("2026-12-14"), end: day("2026-12-20"))
        XCTAssertFalse(week.canStepForward(today: day("2026-12-16")))
        XCTAssertFalse(week.canStepForward(today: day("2026-12-20")))
        XCTAssertTrue(week.canStepForward(today: day("2026-12-21")))
        XCTAssertTrue(week.previous().canStepForward(today: day("2026-12-16")))
    }

    func testCustomRangeWithEndBeforeStartIsClampedToTheStart() {
        let range = ZoneDateRange(start: day("2026-12-10"), end: day("2026-12-01"))
        XCTAssertEqual(range.end, day("2026-12-10"))
        XCTAssertEqual(range.dayCount, 1)
    }

    // MARK: - T1 target line

    func testSevenDayRangeUsesTheWeeklyTargetsAsTheyAre() {
        let week = ZoneDateRange(start: day("2026-12-14"), end: day("2026-12-20"))
        XCTAssertEqual(ZoneDetailModel.build(focus: .zone2, range: week, rows: []).targetMinutes, 150)
        XCTAssertEqual(ZoneDetailModel.build(focus: .zone4And5, range: week, rows: []).targetMinutes, 50)
    }

    func testCustomTenDayRangeScalesTheTargetAndRoundsToAWholeMinute() {
        let custom = ZoneDateRange(start: day("2026-12-01"), end: day("2026-12-10"))
        XCTAssertEqual(ZoneDetailModel.build(focus: .zone2, range: custom, rows: []).targetMinutes, 214)
        XCTAssertEqual(ZoneDetailModel.build(focus: .zone4And5, range: custom, rows: []).targetMinutes, 71)
    }

    // MARK: - T1 header, badge, line

    func testCumulativeLineTargetMetHeaderAndBadge() {
        let week = ZoneDateRange(start: day("2026-12-14"), end: day("2026-12-20"))
        let rows = [row("a", "2026-12-15", 79), row("b", "2026-12-17", 41), row("c", "2026-12-19", 32)]
        let model = ZoneDetailModel.build(focus: .zone4And5, range: week, rows: rows)

        XCTAssertEqual(model.linePoints.map(\.day.string), ["2026-12-14", "2026-12-15", "2026-12-17", "2026-12-19", "2026-12-20"])
        XCTAssertEqual(model.linePoints.map(\.runningTotal), [0, 79, 120, 152, 152])
        XCTAssertEqual(model.linePoints.map(\.isSession), [false, true, true, true, false])
        XCTAssertEqual(model.totalMinutes, 152)
        XCTAssertEqual(model.header, "152 of 50 min · 12-14 → 12-20")
        XCTAssertTrue(model.targetMet)
    }

    func testZone2HeaderWithExactExampleFromThePlan() {
        let week = ZoneDateRange(start: day("2026-12-14"), end: day("2026-12-20"))
        let rows = [row("a", "2026-12-15", 79), row("b", "2026-12-17", 41), row("c", "2026-12-19", 32)]
        let model = ZoneDetailModel.build(focus: .zone2, range: week, rows: rows)
        XCTAssertEqual(model.header, "152 of 150 min · 12-14 → 12-20")
        XCTAssertTrue(model.targetMet)
    }

    func testBelowTargetShowsNoBadge() {
        let week = ZoneDateRange(start: day("2026-12-14"), end: day("2026-12-20"))
        let model = ZoneDetailModel.build(focus: .zone2, range: week, rows: [row("a", "2026-12-15", 100)])
        XCTAssertEqual(model.header, "100 of 150 min · 12-14 → 12-20")
        XCTAssertFalse(model.targetMet)
    }

    func testTwoSessionsOnTheSameDayGetTheirOwnDot() {
        let week = ZoneDateRange(start: day("2026-12-14"), end: day("2026-12-20"))
        let rows = [row("a", "2026-12-20", 10), row("b", "2026-12-20", 5)]
        let model = ZoneDetailModel.build(focus: .zone2, range: week, rows: rows)
        XCTAssertEqual(model.linePoints.map(\.day.string), ["2026-12-14", "2026-12-20", "2026-12-20"])
        XCTAssertEqual(model.linePoints.map(\.runningTotal), [0, 10, 15])
    }

    func testEmptyRangeKeepsTheFrameWithAFlatLineAndTheMessage() {
        let week = ZoneDateRange(start: day("2026-12-14"), end: day("2026-12-20"))
        let zone45 = ZoneDetailModel.build(focus: .zone4And5, range: week, rows: [])
        XCTAssertEqual(zone45.linePoints.map(\.day.string), ["2026-12-14", "2026-12-20"])
        XCTAssertEqual(zone45.linePoints.map(\.runningTotal), [0, 0])
        XCTAssertTrue(zone45.isEmpty)
        XCTAssertFalse(zone45.targetMet)
        XCTAssertEqual(zone45.emptyMessage, "No Zone 4–5 minutes logged in this range")
        XCTAssertEqual(ZoneDetailModel.build(focus: .zone2, range: week, rows: []).emptyMessage, "No Zone 2 minutes logged in this range")
    }

    // MARK: - T2 stacked bar and legend

    private let week = ZoneDateRange(start: ISODate("2026-12-14")!, end: ISODate("2026-12-20")!)

    func testSharesRoundToWholePercentAndLegendReadsInCategoryOrder() {
        let rows = [
            row("a", "2026-12-15", 79),
            row("b", "2026-12-17", 41, name: "Outside workouts", category: .outsideWorkouts),
            row("c", "2026-12-19", 32, name: "Post-Meal Walk", category: .postMealWalk)
        ]
        let model = ZoneDetailModel.build(focus: .zone2, range: week, rows: rows)
        XCTAssertEqual(model.shares.map(\.category), [.strength, .outsideWorkouts, .postMealWalk])
        XCTAssertEqual(model.shares.map(\.percent), [52, 27, 21])
        XCTAssertEqual(model.shares.map(\.minutes), [79, 41, 32])
        XCTAssertEqual(model.legend, ["Strength 52% (79m)", "Outside workouts 27% (41m)", "Post-Meal Walk 21% (32m)"])
    }

    func testSameCategoryRowsAreAddedTogether() {
        let rows = [row("a", "2026-12-15", 10), row("b", "2026-12-16", 20)]
        let model = ZoneDetailModel.build(focus: .zone2, range: week, rows: rows)
        XCTAssertEqual(model.shares.map(\.minutes), [30])
        XCTAssertEqual(model.shares.map(\.percent), [100])
    }

    func testSharesAlwaysAddUpTo100WithTiesGoingToTheEarlierCategory() {
        let rows = [
            row("a", "2026-12-15", 1),
            row("b", "2026-12-16", 1, name: "Outside workouts", category: .outsideWorkouts),
            row("c", "2026-12-17", 1, name: "Cycling", category: .cardio)
        ]
        let model = ZoneDetailModel.build(focus: .zone2, range: week, rows: rows)
        XCTAssertEqual(model.shares.map(\.percent), [34, 33, 33])
        XCTAssertEqual(model.shares.reduce(0) { $0 + $1.percent }, 100)
    }

    func testCardioHasItsOwnVioletColourDifferentFromTheOtherCategories() {
        XCTAssertEqual(ZoneSourceCategory.cardio.colorHex, 0xA78BFA)
        XCTAssertEqual(Set(ZoneSourceCategory.allCases.map(\.colorHex)).count, 4)
    }

    func testAnEmptyRangeHasNoBarAndNoLegend() {
        let model = ZoneDetailModel.build(focus: .zone2, range: week, rows: [])
        XCTAssertTrue(model.shares.isEmpty)
        XCTAssertTrue(model.legend.isEmpty)
    }

    func testBreakdownRowsCarryTheirCategoryFromTheSession() throws {
        let store = try WhoopStore.inMemory()
        let fitnessDb = try Database.inMemory()
        let day = ISODate("2026-11-26")!
        let dayStart = try XCTUnwrap(WhoopSubstrateGates.calendarDayBounds(for: day)).dayStartSec
        func seed(offset: Int64, bpm: Int) throws -> Int64 {
            let start = dayStart + offset
            for s in 0..<600 {
                let ts = start + Int64(s)
                try store.db.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, ?)",
                                     [.int(ts * 1000), .int(ts), .int(ts), .int(Int64(bpm))])
            }
            return start
        }
        let liftStart = try seed(offset: 30_000, bpm: 124)
        let walkStart = try seed(offset: 40_000, bpm: 124)
        let rideStart = try seed(offset: 50_000, bpm: 124)
        _ = try seed(offset: 60_000, bpm: 124)
        let sessions = WorkoutSessionService(fitnessDb: fitnessDb)
        try sessions.startSession(id: "lift", performedOn: day, kind: .lifting, sport: "Strength", startTs: liftStart)
        try sessions.finishSession(id: "lift", endTs: liftStart + 600)
        try sessions.startSession(id: "walk", performedOn: day, kind: .easyCardio, sport: "Post-Meal Walk", startTs: walkStart)
        try sessions.finishSession(id: "walk", endTs: walkStart + 600)
        try sessions.startSession(id: "ride", performedOn: day, kind: .easyCardio, sport: "Cycling", startTs: rideStart)
        try sessions.finishSession(id: "ride", endTs: rideStart + 600)
        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 115, 140, 160, 178], maxHrBpm: 190)

        let result = try WhoopDetailPresenters.zoneBreakdown(whoopDb: store.db, fitnessDb: fitnessDb, from: day, to: day, zones: zones)

        XCTAssertEqual(result.first.map(\.name), ["Outside workouts", "Strength", "Cycling", "Post-Meal Walk"])
        XCTAssertEqual(result.first.map(\.category), [.outsideWorkouts, .strength, .cardio, .postMealWalk])
    }

    // MARK: - T3 session cards

    private let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 120, 140, 160, 178], maxHrBpm: 190)

    func testFillIsScaledToTheLongestSessionInTheRange() {
        let rows = [row("a", "2026-12-15", 79), row("b", "2026-12-17", 41), row("c", "2026-12-19", 32)]
        let cards = ZoneSessionCard.cards(rows: rows, focus: .zone2, zones: zones)
        XCTAssertEqual(cards.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(cards[0].fill, 1.0, accuracy: 0.0001)
        XCTAssertEqual(cards[2].fill, 32.0 / 79.0, accuracy: 0.0001)
        XCTAssertEqual(cards[2].fill, 0.41, accuracy: 0.01)
    }

    func testCardColourIsTheCategoryColour() {
        let rows = [row("a", "2026-12-15", 10), row("b", "2026-12-16", 5, name: "Outside workouts", category: .outsideWorkouts)]
        let cards = ZoneSessionCard.cards(rows: rows, focus: .zone2, zones: zones)
        XCTAssertEqual(cards.map(\.category), [.strength, .outsideWorkouts])
    }

    func testZone2HrTrackPlacesAvgDotAndPeakTickOnTheZoneRange() throws {
        let rows = [row("a", "2026-12-15", 30, avg: 131, peak: 138)]
        let track = try XCTUnwrap(ZoneSessionCard.cards(rows: rows, focus: .zone2, zones: zones).first?.hrTrack)
        XCTAssertEqual(track.label, "120–139 bpm")
        XCTAssertEqual(track.avgPosition, 11.0 / 19.0, accuracy: 0.0001)
        XCTAssertEqual(track.peakPosition, 18.0 / 19.0, accuracy: 0.0001)
        XCTAssertEqual(track.peakPosition, 0.95, accuracy: 0.01)
    }

    func testZone4And5TrackRunsFromTheZone4FloorToMaxHeartRate() throws {
        let rows = [row("a", "2026-12-15", 10, avg: 170, peak: 185)]
        let track = try XCTUnwrap(ZoneSessionCard.cards(rows: rows, focus: .zone4And5, zones: zones).first?.hrTrack)
        XCTAssertEqual(track.label, "160–190 bpm")
        XCTAssertEqual(track.avgPosition, 10.0 / 30.0, accuracy: 0.0001)
        XCTAssertEqual(track.peakPosition, 25.0 / 30.0, accuracy: 0.0001)
    }

    func testValuesOutsideTheZoneStayOnTheTrack() throws {
        let rows = [row("a", "2026-12-15", 30, avg: 110, peak: 150)]
        let track = try XCTUnwrap(ZoneSessionCard.cards(rows: rows, focus: .zone2, zones: zones).first?.hrTrack)
        XCTAssertEqual(track.avgPosition, 0)
        XCTAssertEqual(track.peakPosition, 1)
    }

    func testRowWithoutAvgOrPeakHidesTheTrackButKeepsTheRest() {
        let rows = [row("a", "2026-12-15", 20, name: "Outside workouts", category: .outsideWorkouts)]
        let card = ZoneSessionCard.cards(rows: rows, focus: .zone2, zones: zones).first
        XCTAssertNil(card?.hrTrack)
        XCTAssertEqual(card?.row.minutes, 20)
        XCTAssertEqual(card?.fill, 1.0)
    }
}
