import XCTest
@testable import FitnessCore

final class StoppedSupplementTests: XCTestCase {
    private var db: Database!
    private var library: FoodLibrary!
    private var stops: SupplementStops!
    private var gokshura = 0
    private var cinnamon = 0

    override func setUpWithError() throws {
        db = try Database.inMemory()
        library = FoodLibrary(db)
        stops = SupplementStops(db)
        gokshura = try library.add(FoodDraft(name: "Gokshura", kind: .supplement, unit: "capsule", baseQuantity: 1))
        cinnamon = try library.add(FoodDraft(name: "Cinnamon", kind: .herb, unit: "g", baseQuantity: 1))
    }

    func testAStoppedSupplementIsRememberedWithItsDateAndReason() throws {
        try stops.markStopped(foodID: gokshura, on: date("2026-11-10"), reason: "caused acidity")

        XCTAssertEqual(try stops.stop(for: gokshura), SupplementStop(foodID: gokshura, stoppedOn: date("2026-11-10"), reason: "caused acidity"))
        XCTAssertNil(try stops.stop(for: cinnamon))
    }

    func testTheReasonIsOptional() throws {
        try stops.markStopped(foodID: cinnamon, on: date("2026-11-11"), reason: "   ")

        XCTAssertEqual(try stops.stop(for: cinnamon)?.reason, "")
    }

    func testMarkingAgainKeepsOnlyTheNewerNote() throws {
        try stops.markStopped(foodID: gokshura, on: date("2026-11-10"), reason: "caused acidity")
        try stops.markStopped(foodID: gokshura, on: date("2026-12-01"), reason: "still acidic")

        XCTAssertEqual(try stops.allStops().count, 1)
        XCTAssertEqual(try stops.stop(for: gokshura), SupplementStop(foodID: gokshura, stoppedOn: date("2026-12-01"), reason: "still acidic"))
    }

    func testStartingAgainClearsTheMark() throws {
        try stops.markStopped(foodID: gokshura, on: date("2026-11-10"), reason: "acidity")

        try stops.clear(foodID: gokshura)

        XCTAssertNil(try stops.stop(for: gokshura))
    }

    func testDeletingTheFoodRemovesItsMark() throws {
        try stops.markStopped(foodID: gokshura, on: date("2026-11-10"), reason: "acidity")

        try library.delete(gokshura)

        XCTAssertTrue(try stops.allStops().isEmpty)
    }

    func testTheSheetTextShowsTheSavedReasonOrSaysNoneWasSaved() throws {
        try stops.markStopped(foodID: gokshura, on: date("2026-10-02"), reason: "stomach upset")
        try stops.markStopped(foodID: cinnamon, on: date("2026-10-03"), reason: "")

        XCTAssertEqual(try stops.stop(for: gokshura)?.reasonText, "Reason: stomach upset")
        XCTAssertEqual(try stops.stop(for: cinnamon)?.reasonText, "No reason saved.")
    }

    func testAnUnknownFoodCannotBeMarked() {
        XCTAssertThrowsError(try stops.markStopped(foodID: 9999, on: date("2026-11-10"), reason: "x"))
    }

    func testAllStopsIsKeyedByFoodForBadgesOnAPlan() throws {
        try stops.markStopped(foodID: gokshura, on: date("2026-11-10"), reason: "acidity")
        try stops.markStopped(foodID: cinnamon, on: date("2026-11-12"), reason: "")

        XCTAssertEqual(Set(try stops.allStops().keys), [gokshura, cinnamon])
    }
}
