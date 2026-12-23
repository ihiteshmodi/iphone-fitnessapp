import XCTest
@testable import FitnessCore

/// Scenarios from detected-activity.feature: an auto-detected heart-rate rise asks what you were doing.
final class DetectedActivityTests: XCTestCase {
    private var whoopDb: Database!
    private var fitnessDb: Database!
    private var store: WhoopAnalyticsStore!
    private var service: WorkoutSessionService!
    private let day = ISODate("2026-11-27")!
    private let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 118, 135, 150, 165], maxHrBpm: 185)

    override func setUpWithError() throws {
        whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        fitnessDb = try Database.inMemory()
        store = WhoopAnalyticsStore(whoopDb)
        service = WorkoutSessionService(fitnessDb: fitnessDb)
    }

    private func pendingProposal() throws -> String {
        let span = WhoopDetectedWorkout(dayId: day.string, startSec: 10_300, endSec: 11_600, avgBpm: 118, peakBpm: 131, durationMin: 22,
                                     meanMotionG: nil, rescuedByCardiacOnset: false)
        try WhoopAutoWorkoutDetector.queueProposals([span], into: store, nowSec: 20_000)
        return try XCTUnwrap(try store.activityProposals(status: "pending").first).id
    }

    func testThePickerOffersTheSevenChoicesWithPostMealWalkFirst() {
        XCTAssertEqual(DetectedActivityKind.allCases.map(\.title),
                       ["Post-Meal Walk", "Casual Walk", "Cardio / Run", "Strength", "Cycling", "Sports", "Ignore"])
    }

    func testAPostMealWalkIsSavedButNeverListedAsAWorkout() throws {
        let id = try pendingProposal()

        let walk = try XCTUnwrap(try service.acceptDetectedActivity(proposalId: id, activity: .postMealWalk, analyticsStore: store, zones: zones))

        XCTAssertEqual(walk.sport, "Post-Meal Walk")
        XCTAssertEqual(walk.kind, .easyCardio)
        XCTAssertFalse(walk.countsAsWorkout)
        let history = DailyWorkoutHistoryService(fitnessDb: fitnessDb)
        XCTAssertTrue(try history.sessions(on: day, whoopDb: nil, zones: zones).isEmpty)
        XCTAssertTrue(try history.availableDates().isEmpty)
        XCTAssertEqual(try service.sessions(on: day).count, 1)
    }

    func testAPostMealWalkStillCountsTowardWeeklyZoneMinutes() throws {
        let id = try pendingProposal()
        try service.acceptDetectedActivity(proposalId: id, activity: .postMealWalk, analyticsStore: store, zones: zones)
        try fitnessDb.execute("UPDATE workout_sessions SET zone2_sec = 900, avg_hr = 120, max_hr = 131 WHERE performed_on = ?", [.text(day.string)])

        let totals = try WhoopDetailPresenters.trueWeeklyZoneMinutes(whoopDb: nil, fitnessDb: fitnessDb, endingOn: day, zones: zones)

        XCTAssertEqual(totals.zone2Minutes, 15)
    }

    func testStrengthIsALiftingWorkoutThatAppearsInHistory() throws {
        let id = try pendingProposal()

        let session = try XCTUnwrap(try service.acceptDetectedActivity(proposalId: id, activity: .strength, analyticsStore: store, zones: zones))

        XCTAssertEqual(session.kind, .lifting)
        XCTAssertEqual(session.sport, "Strength")
        XCTAssertTrue(session.countsAsWorkout)
        XCTAssertEqual(try DailyWorkoutHistoryService(fitnessDb: fitnessDb).availableDates(), [day])
    }

    func testIgnoreDiscardsTheProposalAndCreatesNothing() throws {
        let id = try pendingProposal()

        let result = try service.acceptDetectedActivity(proposalId: id, activity: .ignore, analyticsStore: store, zones: zones)

        XCTAssertNil(result)
        XCTAssertTrue(try service.sessions(on: day).isEmpty)
        XCTAssertEqual(try store.activityProposals(status: "discarded").count, 1)
    }

    // MARK: - Heart rate from the strap

    private var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    /// Epoch seconds `minute` minutes after noon on 2026-11-27 (UTC).
    private func at(_ minute: Int) -> Int64 {
        Int64(utc.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 12))!.timeIntervalSince1970) + Int64(minute * 60)
    }

    /// One strap sample a second, alternating between the two values.
    private func strap(_ fromMinute: Int, _ toMinute: Int, _ first: Int, _ second: Int) throws {
        for sec in at(fromMinute)..<at(toMinute) {
            try whoopDb.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, ?)",
                                [.int(sec * 1000), .int(sec), .int(sec), .int(Int64(sec % 2 == 0 ? first : second))])
        }
    }

    private func detected(_ fromMinute: Int, _ toMinute: Int) throws -> String {
        let span = WhoopDetectedWorkout(dayId: day.string, startSec: at(fromMinute), endSec: at(toMinute) - 1, avgBpm: 118, peakBpm: 131,
                                        durationMin: toMinute - fromMinute, meanMotionG: nil, rescuedByCardiacOnset: false)
        try WhoopAutoWorkoutDetector.queueProposals([span], into: store, nowSec: at(toMinute))
        return try XCTUnwrap(try store.activityProposals(status: "pending").first).id
    }

    private func savedSession(_ id: String, _ kind: WhoopCardioSessionKind, _ fromMinute: Int, _ toMinute: Int, avgHr: Int? = nil) throws {
        try service.startSession(id: id, performedOn: day, kind: kind, sport: id, startTs: at(fromMinute))
        try fitnessDb.execute("UPDATE workout_sessions SET end_ts = ?, avg_hr = ? WHERE id = ?",
                              [.int(at(toMinute) - 1), .optional(avgHr), .text(id)])
    }

    private func saved(_ id: String) throws -> WorkoutSessionRecord {
        try XCTUnwrap(try service.sessions(on: day).first { $0.id == id })
    }

    func testAConfirmedWalkKeepsItsHeartRate() throws {
        try strap(0, 20, 108, 134)

        let walk = try XCTUnwrap(try service.acceptDetectedActivity(
            proposalId: try detected(0, 20), activity: .casualWalk, analyticsStore: store, zones: zones))

        XCTAssertEqual(walk.avgHr, 121)
        XCTAssertEqual(walk.maxHr, 134)
        XCTAssertEqual(walk.zoneSeconds, [0, 600, 600, 0, 0, 0])
    }

    func testChangedTimesUseOnlyTheHeartRateInsideThem() throws {
        try strap(0, 10, 160, 160)
        try strap(10, 20, 110, 110)

        let walk = try XCTUnwrap(try service.acceptDetectedActivity(
            proposalId: try detected(0, 20), activity: .casualWalk, analyticsStore: store, zones: zones,
            editedStartTs: at(10), editedEndTs: at(20) - 1))

        XCTAssertEqual(walk.avgHr, 110)
        XCTAssertEqual(walk.maxHr, 110)
    }

    func testWithoutStrapDataTheSessionIsSavedWithoutHeartRate() throws {
        let walk = try XCTUnwrap(try service.acceptDetectedActivity(
            proposalId: try detected(0, 20), activity: .casualWalk, analyticsStore: store, zones: zones))

        XCTAssertNil(walk.avgHr)
        XCTAssertNil(walk.maxHr)
    }

    func testEarlierSessionsGetTheirHeartRateOnce() throws {
        try strap(0, 60, 108, 134)
        try savedSession("walk", .easyCardio, 0, 20)
        try savedSession("measured", .easyCardio, 20, 40, avgHr: 99)
        try savedSession("lifting", .lifting, 40, 60)

        try service.fillMissingHeartRateOnce(whoopDb: whoopDb, zones: zones)

        XCTAssertEqual(try saved("walk").avgHr, 121)
        XCTAssertEqual(try saved("walk").maxHr, 134)
        XCTAssertEqual(try saved("walk").zoneSeconds[2], 600)
        XCTAssertEqual(try saved("measured").avgHr, 99)
        XCTAssertNil(try saved("measured").maxHr)
        XCTAssertNil(try saved("lifting").avgHr)

        try savedSession("later", .easyCardio, 0, 20)
        try service.fillMissingHeartRateOnce(whoopDb: whoopDb, zones: zones)

        XCTAssertNil(try saved("later").avgHr, "the fill-in runs once")
    }

    func testFillingInHeartRateNeverCountsZoneTimeTwice() throws {
        // Every minute averages Zone 1, though half its seconds are in Zone 2.
        try strap(0, 20, 100, 125)
        try savedSession("walk", .easyCardio, 0, 20)
        func zone2Minutes() throws -> Int {
            try WhoopDetailPresenters.zoneBreakdown(whoopDb: whoopDb, fitnessDb: fitnessDb, from: day, to: day, zones: zones, calendar: utc)
                .zone2.map(\.minutes).reduce(0, +)
        }
        let before = try zone2Minutes()

        try service.fillMissingHeartRateOnce(whoopDb: whoopDb, zones: zones)

        XCTAssertEqual(try saved("walk").zoneSeconds[2], 600)
        XCTAssertEqual(try zone2Minutes(), before)
    }

    func testTheZone2LabelShowsTheOwnersZoneAndTheGrayZoneStays() throws {
        var defaults = AppDefaultsSnapshot()
        defaults.manualHrZoneBounds = zones.boundsBpm
        try AppDefaultsStore(fitnessDb).save(defaults)

        let snapshot = try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: day, calendar: utc)

        let general = try XCTUnwrap(snapshot.coaching.evaluationsByMode[.generalHealth])
        XCTAssertEqual(general.zone2Label, "Zone 2 (118–134 bpm)")
        XCTAssertEqual(general.grayZoneCeilingBpm, 140)
        XCTAssertEqual(snapshot.coaching.evaluationsByMode[.reducingRhr]?.grayZoneCeilingBpm, 130)
    }
}
