import XCTest
@testable import FitnessCore

final class WhoopAlarmReconcilerTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }()

    /// Mon-Fri 06:30, weekend off.
    private var weekdays: [WhoopAlarmDaySchedule] {
        (1...7).map { WhoopAlarmDaySchedule(weekday: $0, hour: 6, minute: 30, enabled: $0 <= 5) }
    }

    private func epoch(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Int64 {
        Int64(calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!.timeIntervalSince1970)
    }

    // 2026-12-11 is a Friday.
    func testFridayNightTheNextAlarmIsMonday() throws {
        let next = try XCTUnwrap(WhoopAlarmReconciler.nextOccurrence(schedules: weekdays, afterWallSec: epoch(2026, 12, 11, 21, 0), calendar: calendar))

        XCTAssertEqual(next.wallEpochSec, epoch(2026, 12, 14, 6, 30))
        XCTAssertEqual(next.schedule.weekday, 1)
    }

    func testBeforeThisMorningsAlarmItIsTodays() throws {
        let next = try XCTUnwrap(WhoopAlarmReconciler.nextOccurrence(schedules: weekdays, afterWallSec: epoch(2026, 12, 8, 5, 0), calendar: calendar))

        XCTAssertEqual(next.wallEpochSec, epoch(2026, 12, 8, 6, 30))
    }

    func testAfterTodaysAlarmTimeItIsTomorrows() throws {
        let next = try XCTUnwrap(WhoopAlarmReconciler.nextOccurrence(schedules: weekdays, afterWallSec: epoch(2026, 12, 8, 6, 30), calendar: calendar))

        XCTAssertEqual(next.wallEpochSec, epoch(2026, 12, 9, 6, 30))
    }

    func testNoEnabledScheduleMeansNoNextAlarm() {
        let off = weekdays.map { var s = $0; s.enabled = false; return s }

        XCTAssertNil(WhoopAlarmReconciler.nextOccurrence(schedules: off, afterWallSec: epoch(2026, 12, 8, 5, 0), calendar: calendar))
    }

    private let now = Int64(1_796_000_000)

    private func decide(armed: Int64?, active: Bool?, drift: Double = 0, schedules: [WhoopAlarmDaySchedule]? = nil,
                        nowWall: Int64? = nil) -> WhoopAlarmReconcileDecision {
        WhoopAlarmReconciler.decide(schedules: schedules ?? weekdays, nowWallSec: nowWall ?? epoch(2026, 12, 8, 5, 0), calendar: calendar,
                                    strapClockDriftSec: drift, strapArmedEpochSec: armed, strapAlarmActive: active)
    }

    func testTheStrapHoldingTheRightTimeNeedsNothing() {
        XCTAssertEqual(decide(armed: epoch(2026, 12, 8, 6, 30), active: true), .alreadyCorrect)
    }

    func testAStrapAlarmOnTheWrongDayIsRearmedToTheExactNextOccurrence() {
        let decision = decide(armed: epoch(2026, 12, 9, 6, 30), active: true)

        guard case .rearm(let wall, _) = decision else { return XCTFail("\(decision)") }
        XCTAssertEqual(wall, epoch(2026, 12, 8, 6, 30))
    }

    func testADisarmedStrapAfterTheAlarmRangIsRearmed() {
        guard case .rearm(let wall, _) = decide(armed: nil, active: false) else { return XCTFail() }
        XCTAssertEqual(wall, epoch(2026, 12, 8, 6, 30))
    }

    func testAStrapClockBehindThePhoneIsComparedInTheStrapsOwnClock() {
        // The strap's clock is 90 s behind: its 06:30 is 06:31:30 on the phone, i.e. strap epoch = wall - 90.
        XCTAssertEqual(decide(armed: epoch(2026, 12, 8, 6, 30) - 90, active: true, drift: 90), .alreadyCorrect)
        XCTAssertEqual(decide(armed: epoch(2026, 12, 8, 6, 30) - 90 + 59, active: true, drift: 90), .alreadyCorrect)
        guard case .rearm = decide(armed: epoch(2026, 12, 8, 6, 30) - 90 + 120, active: true, drift: 90) else { return XCTFail() }
    }

    func testBeforeTheStrapHasAnsweredTheAppMustAsk() {
        XCTAssertEqual(decide(armed: nil, active: nil), .needsRead)
    }

    func testWithEveryAlarmOffAnArmedStrapIsDisarmedAndAnIdleOneLeftAlone() {
        let off = weekdays.map { var s = $0; s.enabled = false; return s }

        XCTAssertEqual(decide(armed: epoch(2026, 12, 8, 6, 30), active: true, schedules: off), .disarm)
        XCTAssertEqual(decide(armed: nil, active: false, schedules: off), .nothingScheduled)
    }

    func testAfterFridaysAlarmItRearmsForMonday() {
        guard case .rearm(let wall, let schedule) = decide(armed: nil, active: false, nowWall: epoch(2026, 12, 11, 7, 0)) else { return XCTFail() }
        XCTAssertEqual(wall, epoch(2026, 12, 14, 6, 30))
        XCTAssertEqual(schedule.weekday, 1)
    }
}
