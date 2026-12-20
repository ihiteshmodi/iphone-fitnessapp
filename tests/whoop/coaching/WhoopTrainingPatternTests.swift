import XCTest
@testable import FitnessCore

final class WhoopTrainingPatternTests: XCTestCase {
    private let today = date("2026-12-16")

    /// Seconds since the epoch for `hour:minute` UTC on the given day; only differences matter to the pattern.
    private func ts(_ day: String, _ hour: Int, _ minute: Int = 0) -> Int64 {
        let startOfDay = Int64(ISODateEpoch.startOfDay(date(day)))
        return startOfDay + Int64(hour * 3600 + minute * 60)
    }

    private func session(_ day: String, _ kind: WhoopCardioSessionKind, from: (Int, Int), to: (Int, Int),
                         strain: Double? = nil, zone45Min: Int = 0) -> WhoopTrainingSessionFact {
        WhoopTrainingSessionFact(day: date(day), kind: kind, startTs: ts(day, from.0, from.1), endTs: ts(day, to.0, to.1),
                                 strain: strain, zone4And5Seconds: zone45Min * 60)
    }

    private func pattern(sessions: [WhoopTrainingSessionFact] = [], dayStrain: [String: Double] = [:],
                         heavyLegDays: [String] = [], extraTrainingDays: [String] = [],
                         lastDeloadOn: String? = nil, sleepOnsetSec: Int64? = nil) -> WhoopTrainingPattern {
        let history = WhoopTrainingHistory(
            sessions: sessions,
            dayStrain: Dictionary(uniqueKeysWithValues: dayStrain.map { (date($0.key), $0.value) }),
            heavyLegDays: Set(heavyLegDays.map(date)),
            trainingDays: Set(sessions.map(\.day) + heavyLegDays.map(date) + extraTrainingDays.map(date)),
            lastDeloadOn: lastDeloadOn.map(date)
        )
        return WhoopTrainingPattern.analyze(on: today, history: history, sleepOnsetSec: sleepOnsetSec)
    }

    func testNoSessionsIsNotEnoughDataAndOneTrainingDayStillIsNot() {
        XCTAssertFalse(pattern().hasEnoughTrainingData)
        XCTAssertFalse(pattern(sessions: [session("2026-12-15", .easyCardio, from: (7, 0), to: (7, 40))]).hasEnoughTrainingData)
        XCTAssertTrue(pattern(sessions: [session("2026-12-14", .easyCardio, from: (7, 0), to: (7, 40)),
                                         session("2026-12-15", .easyCardio, from: (7, 0), to: (7, 40))]).hasEnoughTrainingData)
    }

    func testHardDaysOnBackToBackDaysAreFlaggedButHardThenEasyIsNot() {
        let intervals = session("2026-12-14", .intervals, from: (7, 0), to: (7, 45), zone45Min: 12)
        let hardRun = session("2026-12-15", .easyCardio, from: (7, 0), to: (8, 0), strain: 15.2)
        XCTAssertTrue(pattern(sessions: [intervals, hardRun]).backToBackHardDays)

        let easyWalk = session("2026-12-15", .easyCardio, from: (7, 0), to: (7, 40), strain: 6.1)
        XCTAssertFalse(pattern(sessions: [intervals, easyWalk]).backToBackHardDays)
    }

    func testAHardDayFromTheWholeDayStrainCountsEvenWithoutASession() {
        let intervals = session("2026-12-14", .intervals, from: (7, 0), to: (7, 45), zone45Min: 12)
        XCTAssertTrue(pattern(sessions: [intervals], dayStrain: ["2026-12-15": 14.8]).backToBackHardDays)
        XCTAssertFalse(pattern(sessions: [intervals], dayStrain: ["2026-12-15": 12.6]).backToBackHardDays)
    }

    func testSameDayLiftAndRunGapIsMeasuredFromTheRealTimes() {
        let lift = session("2026-12-15", .lifting, from: (6, 30), to: (7, 30))
        let closeRun = session("2026-12-15", .easyCardio, from: (9, 0), to: (9, 40))
        XCTAssertEqual(try XCTUnwrap(pattern(sessions: [lift, closeRun]).sameDayCardioLiftingGapHours), 1.5, accuracy: 0.001)

        let laterRun = session("2026-12-15", .easyCardio, from: (12, 30), to: (13, 10))
        XCTAssertEqual(try XCTUnwrap(pattern(sessions: [lift, laterRun]).sameDayCardioLiftingGapHours), 5.0, accuracy: 0.001)

        XCTAssertNil(pattern(sessions: [lift]).sameDayCardioLiftingGapHours)
    }

    func testIntervalsWithinOneDayOfAHeavyLegDayAreFlagged() {
        let tuesdayIntervals = session("2026-12-15", .intervals, from: (7, 0), to: (7, 45), zone45Min: 12)
        XCTAssertTrue(pattern(sessions: [tuesdayIntervals], heavyLegDays: ["2026-12-14"]).intervalNearHeavyLegDay)

        XCTAssertFalse(pattern(sessions: [tuesdayIntervals], heavyLegDays: ["2026-12-11"]).intervalNearHeavyLegDay, "4 days after the legs")

        XCTAssertFalse(pattern(sessions: [tuesdayIntervals]).intervalNearHeavyLegDay, "no heavy leg day logged")
        let easyWalk = session("2026-12-15", .easyCardio, from: (7, 0), to: (7, 45), strain: 5.0)
        XCTAssertFalse(pattern(sessions: [easyWalk], heavyLegDays: ["2026-12-14"]).intervalNearHeavyLegDay)
    }

    func testHardTrainingToSleepHoursUsesTheLatestHardSessionBeforeSleepOnset() {
        let onset = ts("2026-12-15", 23, 0)
        let evening = session("2026-12-15", .intervals, from: (19, 45), to: (20, 45), zone45Min: 15)
        XCTAssertEqual(try XCTUnwrap(pattern(sessions: [evening], sleepOnsetSec: onset).hardTrainingToSleepHours), 2.25, accuracy: 0.001)

        let easyEvening = session("2026-12-15", .easyCardio, from: (19, 45), to: (20, 45), strain: 5.0)
        XCTAssertNil(pattern(sessions: [easyEvening], sleepOnsetSec: onset).hardTrainingToSleepHours)
        XCTAssertNil(pattern(sessions: [evening]).hardTrainingToSleepHours, "no sleep onset known")
    }

    func testBlockWeekCountsFromTheLastDeloadElseTheFirstTrainingDay() {
        XCTAssertEqual(pattern(extraTrainingDays: ["2026-11-20"], lastDeloadOn: "2026-11-09").trainingBlockWeek, 6)
        XCTAssertEqual(pattern(extraTrainingDays: ["2026-11-18", "2026-12-10"]).trainingBlockWeek, 5)
        XCTAssertEqual(pattern().trainingBlockWeek, 1)
    }

    func testRestDaysAndDaysSinceLongEnduranceComeFromTheSessions() {
        let longRun = session("2026-12-11", .longEndurance, from: (7, 0), to: (9, 0))
        let result = pattern(sessions: [longRun], extraTrainingDays: ["2026-12-14"])
        XCTAssertEqual(result.daysSinceLongEndurance, 5)
        XCTAssertEqual(result.consecutiveCardioRestDays, 4)

        let todayRun = session("2026-12-16", .easyCardio, from: (7, 0), to: (7, 40))
        XCTAssertEqual(pattern(sessions: [longRun, todayRun]).consecutiveCardioRestDays, 0)
        XCTAssertNil(pattern(sessions: [todayRun]).daysSinceLongEndurance)
    }
}

private enum ISODateEpoch {
    static func startOfDay(_ day: ISODate) -> TimeInterval {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let parts = day.string.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!.timeIntervalSince1970
    }
}
