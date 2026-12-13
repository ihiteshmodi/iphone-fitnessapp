import XCTest
@testable import FitnessCore

/// Scenarios from detected-activity.feature: an auto-detected heart-rate rise asks what you were doing.
final class DetectedActivityTests: XCTestCase {
    private var whoopDb: Database!
    private var fitnessDb: Database!
    private var store: WhoopAnalyticsStore!
    private var service: WorkoutSessionService!
    private let day = ISODate("2026-11-27")!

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

        let walk = try XCTUnwrap(try service.acceptDetectedActivity(proposalId: id, activity: .postMealWalk, analyticsStore: store))

        XCTAssertEqual(walk.sport, "Post-Meal Walk")
        XCTAssertEqual(walk.kind, .easyCardio)
        XCTAssertFalse(walk.countsAsWorkout)
        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 115, 140, 160, 178], maxHrBpm: 190)
        let history = DailyWorkoutHistoryService(fitnessDb: fitnessDb)
        XCTAssertTrue(try history.sessions(on: day, whoopDb: nil, zones: zones).isEmpty)
        XCTAssertTrue(try history.availableDates().isEmpty)
        XCTAssertEqual(try service.sessions(on: day).count, 1)
    }

    func testAPostMealWalkStillCountsTowardWeeklyZoneMinutes() throws {
        let id = try pendingProposal()
        try service.acceptDetectedActivity(proposalId: id, activity: .postMealWalk, analyticsStore: store)
        try fitnessDb.execute("UPDATE workout_sessions SET zone2_sec = 900, avg_hr = 120, max_hr = 131 WHERE performed_on = ?", [.text(day.string)])
        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 115, 140, 160, 178], maxHrBpm: 190)

        let totals = try WhoopDetailPresenters.trueWeeklyZoneMinutes(whoopDb: nil, fitnessDb: fitnessDb, endingOn: day, zones: zones)

        XCTAssertEqual(totals.zone2Minutes, 15)
    }

    func testStrengthIsALiftingWorkoutThatAppearsInHistory() throws {
        let id = try pendingProposal()

        let session = try XCTUnwrap(try service.acceptDetectedActivity(proposalId: id, activity: .strength, analyticsStore: store))

        XCTAssertEqual(session.kind, .lifting)
        XCTAssertEqual(session.sport, "Strength")
        XCTAssertTrue(session.countsAsWorkout)
        XCTAssertEqual(try DailyWorkoutHistoryService(fitnessDb: fitnessDb).availableDates(), [day])
    }

    func testIgnoreDiscardsTheProposalAndCreatesNothing() throws {
        let id = try pendingProposal()

        let result = try service.acceptDetectedActivity(proposalId: id, activity: .ignore, analyticsStore: store)

        XCTAssertNil(result)
        XCTAssertTrue(try service.sessions(on: day).isEmpty)
        XCTAssertEqual(try store.activityProposals(status: "discarded").count, 1)
    }
}
