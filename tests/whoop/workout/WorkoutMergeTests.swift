import XCTest
@testable import FitnessCore

/// Scenarios from workout-merge.feature: two sessions less than 10 minutes apart are offered as one workout.
final class WorkoutMergeTests: XCTestCase {
    private var db: Database!
    private var service: WorkoutSessionService!
    private let day = ISODate("2026-11-27")!
    private let zones = WhoopTrainingZones(source: "manual", boundsBpm: [110, 130, 150, 170, 185], maxHrBpm: 195)
    private let ten: Int64 = 36_000

    override func setUpWithError() throws {
        db = try Database.inMemory()
        service = WorkoutSessionService(fitnessDb: db)
    }

    @discardableResult
    private func session(_ id: String, from start: Int64, to end: Int64, on date: ISODate? = nil) throws -> WorkoutSessionRecord {
        try service.startSession(id: id, performedOn: date ?? day, startTs: start)
        return try service.finishSession(id: id, endTs: end).session
    }

    func testTheSecondSessionOffersTheOneBeforeItWhenTheGapIsUnderTenMinutes() throws {
        let first = try session("a", from: ten, to: ten + 180)
        let second = try session("b", from: ten + 240, to: ten + 3_600)

        let candidate = WorkoutSessionService.mergeCandidate(for: second, among: [first, second])

        XCTAssertEqual(candidate?.id, "a")
    }

    func testAGapOfExactlyTenMinutesOrMoreIsNotSplit() throws {
        let first = try session("a", from: ten, to: ten + 180)
        let second = try session("b", from: ten + 780, to: ten + 3_600)

        XCTAssertNil(WorkoutSessionService.mergeCandidate(for: second, among: [first, second]))
    }

    func testUnfinishedAndOtherDaySessionsAreNeverCandidates() throws {
        let first = try session("a", from: ten, to: ten + 180)
        let running = try service.startSession(id: "b", performedOn: day, startTs: ten + 240).session
        let otherDay = try session("c", from: ten + 100, to: ten + 200, on: ISODate("2026-11-26")!)

        XCTAssertNil(WorkoutSessionService.mergeCandidate(for: running, among: [first, running]))
        XCTAssertNil(WorkoutSessionService.mergeCandidate(for: first, among: [first, otherDay]))
    }

    func testAPostMealWalkIsNeverMergedIntoAWorkout() throws {
        let workout = try session("a", from: ten, to: ten + 3_000)
        try service.startSession(id: "w", performedOn: day, kind: .easyCardio, sport: DetectedActivityKind.postMealWalk.sport, startTs: ten + 3_060)
        let walk = try service.finishSession(id: "w", endTs: ten + 3_900).session

        XCTAssertNil(WorkoutSessionService.mergeCandidate(for: walk, among: [workout, walk]))
        XCTAssertNil(WorkoutSessionService.mergeCandidate(for: workout, among: [workout, walk]))
    }

    func testMergingKeepsTheFirstSessionSpansBothAndMovesTheExerciseLogs() throws {
        try session("a", from: ten, to: ten + 180)
        try session("b", from: ten + 240, to: ten + 3_600)
        let logger = LogSets(db)
        try logger.logSets(.named("Squat", muscle: "Legs"), on: day, sets: [SetEntry(weightKg: 100, reps: 5, loggedAtTs: ten + 100)], sessionId: "a")
        try logger.logSets(.named("Row", muscle: "Back"), on: day, sets: [SetEntry(weightKg: 70, reps: 10, loggedAtTs: ten + 900)], sessionId: "b")
        let samples = (ten...(ten + 3_600)).map { (tsSec: $0, bpm: 140) }

        let merged = try service.mergeSessions(firstId: "a", secondId: "b", hrSamples: samples, zones: zones, rhr: 52, isFemale: false)

        XCTAssertEqual(merged.id, "a")
        XCTAssertEqual(merged.startTs, ten)
        XCTAssertEqual(merged.endTs, ten + 3_600)
        XCTAssertEqual(try service.sessions(on: day).map(\.id), ["a"])
        XCTAssertEqual(merged.zoneSeconds.reduce(0, +), 3_601)
        XCTAssertNotNil(merged.strain)
        let history = try DailyWorkoutHistoryService(fitnessDb: db).sessions(on: day, whoopDb: nil, zones: zones)
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history[0].exercises.map(\.exerciseName), ["Squat", "Row"])
        XCTAssertEqual(history[0].exercises.map(\.number), [1, 2])
    }

    func testMergingWithoutHeartRateAddsTheZoneTimeOfBothSessions() throws {
        try session("a", from: ten, to: ten + 180)
        try session("b", from: ten + 240, to: ten + 3_600)
        try db.execute("UPDATE workout_sessions SET zone2_sec = 100, avg_hr = 120, max_hr = 150, strain = 4 WHERE id = 'a'")
        try db.execute("UPDATE workout_sessions SET zone2_sec = 300, avg_hr = 140, max_hr = 171, strain = 9 WHERE id = 'b'")

        let merged = try service.mergeSessions(firstId: "a", secondId: "b")

        XCTAssertEqual(merged.zoneSeconds[2], 400)
        XCTAssertEqual(merged.maxHr, 171)
    }

    func testSessionsMoreThanTenMinutesApartCannotBeMerged() throws {
        try session("a", from: ten, to: ten + 180)
        try session("b", from: ten + 900, to: ten + 3_600)

        XCTAssertThrowsError(try service.mergeSessions(firstId: "a", secondId: "b"))
        XCTAssertEqual(try service.sessions(on: day).count, 2)
    }
}
