import XCTest
@testable import FitnessCore

final class CalisthenicsDraftTests: XCTestCase {
    private func service() throws -> (CalisthenicsProgressionService, Database) {
        let db = try Database.inMemory()
        let svc = CalisthenicsProgressionService(db)
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("output/calisthenics_pipelines.json")
        _ = try svc.importJSON(try Data(contentsOf: url), preserveProgress: true)
        return (svc, db)
    }

    func testAnEditedSetSurvivesUntilItIsSaved() throws {
        let (svc, _) = try service()

        try svc.saveDraft(nodeId: "pb_01_submax_pullups", step: 1, setValues: [4, 3, 4])

        XCTAssertEqual(try svc.draft(nodeId: "pb_01_submax_pullups", step: 1), [4, 3, 4])
    }

    func testSavingTheSessionClearsTheDraft() throws {
        let (svc, _) = try service()
        try svc.saveDraft(nodeId: "pb_01_submax_pullups", step: 1, setValues: [4, 3, 4])

        _ = try svc.logStepSession(nodeId: "pb_01_submax_pullups", performedOn: date("2026-11-30"), setValues: [4, 3, 4], cleanForm: true)

        XCTAssertNil(try svc.draft(nodeId: "pb_01_submax_pullups", step: 1))
    }

    func testADraftBelongsToOneStepOfOneSkill() throws {
        let (svc, _) = try service()
        try svc.saveDraft(nodeId: "pb_01_submax_pullups", step: 1, setValues: [4, 4, 4])

        XCTAssertNil(try svc.draft(nodeId: "pb_01_submax_pullups", step: 2))
        XCTAssertNil(try svc.draft(nodeId: "cl_01_lsit", step: 1))
    }

    func testANewDraftReplacesTheOldOne() throws {
        let (svc, _) = try service()
        try svc.saveDraft(nodeId: "pb_01_submax_pullups", step: 1, setValues: [4, 4, 4])
        try svc.saveDraft(nodeId: "pb_01_submax_pullups", step: 1, setValues: [2])

        XCTAssertEqual(try svc.draft(nodeId: "pb_01_submax_pullups", step: 1), [2])
    }

    func testAnEmptyDraftIsRefused() throws {
        let (svc, _) = try service()

        XCTAssertThrowsError(try svc.saveDraft(nodeId: "pb_01_submax_pullups", step: 1, setValues: []))
    }

    // MARK: Press and hold

    func testHoldingAStepperRepeatsSlowlyAtFirstThenFaster() {
        XCTAssertEqual(HoldRepeat.delayBeforeFirstRepeat, 0.4, accuracy: 1e-9)
        let intervals = (0..<40).map { HoldRepeat.interval(afterRepeats: $0) }
        XCTAssertEqual(intervals, intervals.sorted(by: >), "never slows down")
        XCTAssertEqual(intervals.first!, 0.18, accuracy: 1e-9)
        XCTAssertEqual(intervals.last!, 0.04, accuracy: 1e-9)
    }

    func testHoldingMinusFromSixtyReachesThirtyWithinAFewSeconds() {
        var value = 60, elapsed = HoldRepeat.delayBeforeFirstRepeat, repeats = 0
        while value > 30 {
            value -= 1
            elapsed += HoldRepeat.interval(afterRepeats: repeats)
            repeats += 1
        }
        XCTAssertLessThan(elapsed, 4.0)
    }
}
