import XCTest
@testable import FitnessCore

final class RatioTests: XCTestCase {
    private func realCatalogue() throws -> LabCatalogue {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("output/labs-catalogue.json")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("output/labs-catalogue.json is not built") }
        return try LabCatalogue(data: Data(contentsOf: url))
    }

    private func calculated(_ markerID: String, from inputs: [(String, Double, String)], in catalogue: LabCatalogue) throws -> Double? {
        let db = try Database.inMemory()
        let draws = LabDrawService(db, catalogue: catalogue)
        let id = try draws.addDraw(LabDrawDraft(date: date("2026-11-01")))
        for (marker, value, unit) in inputs { try draws.addResult(drawID: id, markerID: marker, value: value, unit: unit) }
        return try draws.results(inDraw: id).first { $0.markerID == markerID }?.value
    }

    func testExpressionsCanTakeALogarithm() {
        XCTAssertEqual(LabExpression.evaluate("log10({a}) + log10(10)", values: ["a": 100]) ?? 0, 3, accuracy: 1e-9)
        XCTAssertNil(LabExpression.evaluate("log10({a})", values: ["a": 0]))
        XCTAssertNil(LabExpression.evaluate("log10({a})", values: [:]))
    }

    func testEachRatioIsWorkedOutFromTheSameDraw() throws {
        let catalogue = try realCatalogue()
        let rows: [(String, [(String, Double, String)], Double)] = [
            ("corrected-calcium", [("calcium", 8.4, "mg/dL"), ("albumin", 3.0, "g/dL")], 9.2),
            ("t-e2", [("total-testosterone", 600, "ng/dL"), ("estradiol", 30, "pg/mL")], 20),
            ("free-androgen-index", [("total-testosterone", 600, "ng/dL"), ("shbg", 30, "nmol/L")], 600 * 0.0347 / 30 * 100),
            ("lh-fsh", [("lh", 4, "mIU/mL"), ("fsh", 3, "mIU/mL")], 4.0 / 3.0),
            ("quicki", [("fasting-insulin", 5, "µIU/mL"), ("glucose", 90, "mg/dL")], 1 / (log10(5.0) + log10(90.0))),
            ("sodium-potassium", [("sodium", 140, "mmol/L"), ("potassium", 4.2, "mmol/L")], 140 / 4.2),
        ]
        for (ratio, inputs, expected) in rows {
            XCTAssertEqual(try calculated(ratio, from: inputs, in: catalogue) ?? .nan, expected, accuracy: 1e-6, ratio)
        }
    }

    func testFreeAndrogenIndexConvertsTestosteroneFromOtherUnitsBeforeUsingTheFactor() throws {
        let catalogue = try realCatalogue()

        XCTAssertEqual(try calculated("free-androgen-index", from: [("total-testosterone", 6.0, "ng/mL"), ("shbg", 30, "nmol/L")], in: catalogue) ?? .nan,
                       69.4, accuracy: 0.01)
    }

    func testNoRatioWithoutAllItsInputs() throws {
        let catalogue = try realCatalogue()

        XCTAssertNil(try calculated("free-androgen-index", from: [("total-testosterone", 600, "ng/dL")], in: catalogue))
    }

    func testEveryRatioCarriesAFullExplanationWithRealRequiredMarkers() throws {
        let catalogue = try realCatalogue()
        let ids = ["corrected-calcium", "t-e2", "free-androgen-index", "lh-fsh", "quicki", "sodium-potassium", "homa-ir", "tg-hdl",
                   "ast-alt", "bun-creatinine", "nlr", "mlr", "tsat", "mentzer", "ft3-rt3", "non-hdl"]
        for id in ids {
            let info = try XCTUnwrap(catalogue.marker(id)?.ratioInfo, id)
            for (field, text) in [("name", info.name), ("formula", info.formula), ("optimalBand", info.optimalBand), ("summary", info.summary),
                                  ("whatItMeasures", info.whatItMeasures), ("high", info.highInterpretation), ("low", info.lowInterpretation),
                                  ("caveats", info.assayAndContextCaveats)] {
                XCTAssertFalse(text.trimmingCharacters(in: .whitespaces).isEmpty, "\(id).\(field)")
            }
            XCTAssertFalse(info.requiredMarkers.isEmpty, id)
            XCTAssertTrue(info.requiredMarkers.allSatisfy { catalogue.marker($0) != nil }, id)
        }
    }

    func testFreeAndrogenIndexOptimalBandFollowsSex() throws {
        let catalogue = try realCatalogue()
        let fai = try XCTUnwrap(catalogue.marker("free-androgen-index"))

        XCTAssertEqual(LabReader.read(value: 69.4, unit: "", marker: fai, sex: .male).status, .optimal)
        XCTAssertEqual(LabReader.read(value: 69.4, unit: "", marker: fai, sex: .female).status, .high)
    }

    func testTheDashboardListsTheComputedRatiosOfTheLatestDraw() throws {
        let catalogue = try realCatalogue()
        let db = try Database.inMemory()
        let draws = LabDrawService(db, catalogue: catalogue)
        let id = try draws.addDraw(LabDrawDraft(date: date("2026-11-01")))
        for (marker, value, unit) in [("total-testosterone", 600.0, "ng/dL"), ("shbg", 30.0, "nmol/L"), ("sodium", 140.0, "mmol/L"), ("potassium", 4.2, "mmol/L"), ("ferritin", 90.0, "ng/mL")] {
            try draws.addResult(drawID: id, markerID: marker, value: value, unit: unit)
        }

        let snapshot = try LabLatestSnapshot.build(catalogue: catalogue, db: db, draws: draws, preferences: LabPreferences(sex: .male, isSexConfirmed: true), genotypes: [])

        XCTAssertEqual(Set(snapshot.ratioRows.map(\.marker.id)), ["free-androgen-index", "sodium-potassium"])
        XCTAssertTrue(snapshot.ratioRows.allSatisfy { $0.marker.ratioInfo != nil })
    }
}
