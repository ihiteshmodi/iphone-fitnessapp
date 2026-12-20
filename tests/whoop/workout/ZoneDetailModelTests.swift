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
}
