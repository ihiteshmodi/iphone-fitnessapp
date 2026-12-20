import XCTest
@testable import FitnessCore

final class LabChangesTests: XCTestCase {
    private let json = #"""
    {"markers": [
     {"id": "ldl", "name": "LDL", "chapter": "Lipids", "units": [{"unit": "mg/dL", "default": true}],
      "bands": [{"label": "Lab", "kind": "lab", "low": null, "high": 190, "unit": "mg/dL", "sex": "any"},
                {"label": "Optimal", "kind": "optimal", "low": null, "high": 100, "unit": "mg/dL", "sex": "any"}]},
     {"id": "ferritin", "name": "Ferritin", "chapter": "Iron Panel", "units": [{"unit": "ng/mL", "default": true}],
      "bands": [{"label": "Lab", "kind": "lab", "low": 30, "high": 400, "unit": "ng/mL", "sex": "any"},
                {"label": "Optimal", "kind": "optimal", "low": 60, "high": 140, "unit": "ng/mL", "sex": "any"}]}
    ]}
    """#
    private var db: Database!
    private var catalogue: LabCatalogue!
    private var draws: LabDrawService!
    private let prefs = LabPreferences(sex: .male, showDrugNotes: false)

    override func setUpWithError() throws {
        db = try Database.inMemory()
        catalogue = try LabCatalogue(data: Data(json.utf8))
        draws = LabDrawService(db, catalogue: catalogue)
    }

    private func draw(_ day: String, _ values: [String: Double]) throws {
        let id = try draws.addDraw(LabDrawDraft(date: date(day)))
        for (marker, value) in values {
            try draws.addResult(drawID: id, markerID: marker, value: value, unit: marker == "ldl" ? "mg/dL" : "ng/mL")
        }
    }

    private func changes(_ range: LabChangeRange) throws -> LabChanges {
        try LabChanges.build(range: range, catalogue: catalogue, draws: draws, preferences: prefs)
    }

    func testOptimalThenNotOptimalIsDeteriorated() throws {
        try draw("2026-08-10", ["ldl": 90])
        try draw("2026-11-14", ["ldl": 130])

        let result = try changes(.overall)

        let ldl = try XCTUnwrap(result.deteriorated.first)
        XCTAssertEqual([ldl.marker.id, ldl.firstStatus.title, ldl.lastStatus.title], ["ldl", "Optimal", "Suboptimal"])
        XCTAssertEqual([ldl.first.value, ldl.last.value], [90, 130])
        XCTAssertEqual([ldl.first.date, ldl.last.date], [date("2026-08-10"), date("2026-11-14")])
        XCTAssertEqual(result.deteriorated.count, 1)
        XCTAssertTrue(result.improved.isEmpty)
    }

    func testLabLowThenOptimalIsImproved() throws {
        try draw("2026-08-10", ["ferritin": 20])
        try draw("2026-11-14", ["ferritin": 80])

        let result = try changes(.overall)

        let ferritin = try XCTUnwrap(result.improved.first)
        XCTAssertEqual([ferritin.marker.id, ferritin.firstStatus.title, ferritin.lastStatus.title], ["ferritin", "Lab Low", "Optimal"])
        XCTAssertEqual([ferritin.first.value, ferritin.last.value], [20, 80])
        XCTAssertTrue(result.deteriorated.isEmpty)
    }

    func testGoingOutOfTheLabRangeUsesLabHighAndLabLow() throws {
        try draw("2026-08-10", ["ldl": 90, "ferritin": 80])
        try draw("2026-11-14", ["ldl": 200, "ferritin": 20])

        let words = try changes(.overall).deteriorated.map { "\($0.marker.id) \($0.firstStatus.title)>\($0.lastStatus.title)" }

        XCTAssertEqual(Set(words), ["ldl Optimal>Lab High", "ferritin Optimal>Lab Low"])
    }

    func testAMarkerTestedOnceIsNotListed() throws {
        try draw("2026-08-10", ["ferritin": 20])

        let result = try changes(.overall)

        XCTAssertTrue(result.deteriorated.isEmpty && result.improved.isEmpty)
    }

    func testUnchangedStatusIsNotListed() throws {
        try draw("2026-08-10", ["ldl": 85, "ferritin": 20])
        try draw("2026-11-14", ["ldl": 95, "ferritin": 45])

        let result = try changes(.overall)

        XCTAssertTrue(result.deteriorated.isEmpty && result.improved.isEmpty)
    }

    func testOverallComparesOnlyTheFirstAndTheLatest() throws {
        try draw("2026-08-10", ["ldl": 90])
        try draw("2026-09-12", ["ldl": 130])
        try draw("2026-11-14", ["ldl": 90])

        let result = try changes(.overall)

        XCTAssertTrue(result.deteriorated.isEmpty && result.improved.isEmpty)
        XCTAssertEqual(result.from, date("2026-08-10"))
        XCTAssertEqual(result.to, date("2026-11-14"))
        XCTAssertEqual(result.drawCount, 3)
    }

    func testSinceLastDrawComparesOnlyTheLatestTwoDraws() throws {
        try draw("2026-08-10", ["ldl": 90, "ferritin": 20])
        try draw("2026-09-12", ["ldl": 90, "ferritin": 80])
        try draw("2026-11-14", ["ldl": 130, "ferritin": 80])

        let last = try changes(.lastDraw)

        let ldl = try XCTUnwrap(last.deteriorated.first)
        XCTAssertEqual([ldl.first.date, ldl.last.date], [date("2026-09-12"), date("2026-11-14")])
        XCTAssertEqual(last.deteriorated.count, 1)
        XCTAssertTrue(last.improved.isEmpty, "ferritin did not change between the last two draws")
        XCTAssertEqual(try changes(.overall).improved.map(\.marker.id), ["ferritin"])
    }

    func testSinceLastNDrawsGoesBackNDrawsFromTheLatest() throws {
        for (day, value) in [("2026-05-02", 20.0), ("2026-08-10", 80), ("2026-09-12", 80), ("2026-11-14", 20)] {
            try draw(day, ["ferritin": value])
        }

        let two = try changes(.lastDraws(2))
        let three = try changes(.lastDraws(3))
        let tooMany = try changes(.lastDraws(10))

        let ferritin = try XCTUnwrap(two.deteriorated.first)
        XCTAssertEqual([ferritin.first.date, ferritin.last.date], [date("2026-08-10"), date("2026-11-14")])
        XCTAssertTrue(three.deteriorated.isEmpty && three.improved.isEmpty, "Lab Low at both ends")
        XCTAssertEqual(tooMany.drawCount, 4)
        XCTAssertEqual(try changes(.lastDraws(1)), try changes(.lastDraw))
    }

    func testAMarkerWithFewerThanTwoDrawsInTheRangeIsNotListed() throws {
        try draw("2026-05-02", ["ferritin": 20])
        try draw("2026-11-14", ["ferritin": 80])
        try draw("2026-12-01", ["ldl": 90])

        let result = try changes(.lastDraw)

        XCTAssertTrue(result.deteriorated.isEmpty && result.improved.isEmpty)
        XCTAssertEqual(try changes(.overall).improved.map(\.marker.id), ["ferritin"])
    }

    func testCustomDatesUseOnlyTheDrawsInsideThem() throws {
        for (day, value) in [("2026-05-02", 20.0), ("2026-08-10", 80), ("2026-11-14", 20)] {
            try draw(day, ["ferritin": value])
        }

        let late = try changes(.custom(from: date("2026-08-01"), to: date("2026-11-30")))
        let early = try changes(.custom(from: date("2026-05-01"), to: date("2026-08-31")))

        let ferritin = try XCTUnwrap(late.deteriorated.first)
        XCTAssertEqual([ferritin.first.date, ferritin.last.date], [date("2026-08-10"), date("2026-11-14")])
        XCTAssertEqual(early.improved.map(\.marker.id), ["ferritin"])
        XCTAssertEqual([late.from, late.to], [date("2026-08-10"), date("2026-11-14")])
    }

    func testCustomDatesThatEndBeforeTheyStartListNothing() throws {
        try draw("2026-08-10", ["ferritin": 20])
        try draw("2026-11-14", ["ferritin": 80])

        let result = try changes(.custom(from: date("2026-11-30"), to: date("2026-08-01")))

        XCTAssertTrue(result.deteriorated.isEmpty && result.improved.isEmpty)
        XCTAssertEqual(result.drawCount, 0)
    }

    func testNoDrawsYet() throws {
        let result = try changes(.overall)

        XCTAssertTrue(result.deteriorated.isEmpty && result.improved.isEmpty)
        XCTAssertNil(result.from)
    }

    func testEachChangeCarriesThePointsAndZonesForItsGraph() throws {
        try draw("2026-08-10", ["ferritin": 20])
        try draw("2026-09-12", ["ferritin": 45])
        try draw("2026-11-14", ["ferritin": 80])

        let ferritin = try XCTUnwrap(try changes(.overall).improved.first)

        XCTAssertEqual(ferritin.points, [TrendPoint(date: date("2026-08-10"), value: 20), TrendPoint(date: date("2026-09-12"), value: 45),
                                         TrendPoint(date: date("2026-11-14"), value: 80)])
        let bands = LabTrendBands.build(marker: ferritin.marker, sex: .male, reading: ferritin.lastReading)
        XCTAssertEqual(bands.map(\.kind), [.clinical, .suboptimal, .optimal, .suboptimal, .clinical])
    }
}
