import XCTest
@testable import FitnessCore

final class RatioCutoffTests: XCTestCase {
    private typealias Row = (id: String, value: Double, expected: MarkerStatus)

    func testEveryRatiosZonesAndBoundaries() {
        let rows: [Row] = [
            ("homa-ir", 0.9, .optimal), ("homa-ir", 1.0, .suboptimalHigh), ("homa-ir", 2.5, .suboptimalHigh), ("homa-ir", 2.6, .clinicallyHigh),
            ("tg-hdl", 1.4, .optimal), ("tg-hdl", 1.5, .suboptimalHigh), ("tg-hdl", 3.0, .suboptimalHigh), ("tg-hdl", 3.1, .clinicallyHigh),
            // Free T3:rT3 is stored times 100 (0.20 is 20).
            ("ft3-rt3", 21, .optimal), ("ft3-rt3", 20, .suboptimalLow), ("ft3-rt3", 15, .suboptimalLow), ("ft3-rt3", 14.9, .clinicallyLow),
            ("nlr", 0.73, .suboptimalLow), ("nlr", 1.0, .optimal), ("nlr", 2.0, .optimal), ("nlr", 2.1, .suboptimalHigh), ("nlr", 3.0, .suboptimalHigh), ("nlr", 3.1, .clinicallyHigh),
            ("mlr", 0.09, .suboptimalLow), ("mlr", 0.1, .optimal), ("mlr", 0.3, .optimal), ("mlr", 0.35, .suboptimalHigh), ("mlr", 0.41, .clinicallyHigh),
            ("tsat", 19.9, .clinicallyLow), ("tsat", 20, .suboptimalLow), ("tsat", 25, .optimal), ("tsat", 35, .optimal), ("tsat", 45, .suboptimalHigh), ("tsat", 46, .clinicallyHigh),
            ("bun-creatinine", 9, .suboptimalLow), ("bun-creatinine", 10, .optimal), ("bun-creatinine", 20, .optimal), ("bun-creatinine", 20.44, .suboptimalHigh), ("bun-creatinine", 26, .clinicallyHigh),
            ("ast-alt", 0.7, .optimal), ("ast-alt", 1.0, .optimal), ("ast-alt", 1.5, .suboptimalHigh), ("ast-alt", 2.1, .clinicallyHigh),
            ("corrected-calcium", 8.4, .clinicallyLow), ("corrected-calcium", 8.8, .suboptimalLow), ("corrected-calcium", 9.5, .optimal), ("corrected-calcium", 10.3, .suboptimalHigh), ("corrected-calcium", 10.6, .clinicallyHigh),
            ("t-e2", 11, .clinicallyLow), ("t-e2", 15, .suboptimalLow), ("t-e2", 25, .optimal), ("t-e2", 31.14, .suboptimalHigh), ("t-e2", 46, .clinicallyHigh),
            ("quicki", 0.29, .clinicallyLow), ("quicki", 0.32, .suboptimalLow), ("quicki", 0.40, .optimal), ("quicki", 0.46, .suboptimalHigh),
            ("lh-fsh", 0.2, .clinicallyLow), ("lh-fsh", 0.4, .suboptimalLow), ("lh-fsh", 1.0, .optimal), ("lh-fsh", 2.2, .suboptimalHigh), ("lh-fsh", 2.6, .clinicallyHigh),
            ("sodium-potassium", 24, .clinicallyLow), ("sodium-potassium", 27, .suboptimalLow), ("sodium-potassium", 30, .optimal), ("sodium-potassium", 35, .suboptimalHigh), ("sodium-potassium", 39, .clinicallyHigh),
        ]
        for row in rows {
            XCTAssertEqual(LabRatioCutoffs.status(markerID: row.id, value: row.value, sex: .male), row.expected, "\(row.id) \(row.value)")
        }
    }

    func testTheFreeAndrogenIndexIsSexSpecific() {
        XCTAssertEqual(LabRatioCutoffs.status(markerID: "free-androgen-index", value: 50, sex: .male), .optimal)
        XCTAssertEqual(LabRatioCutoffs.status(markerID: "free-androgen-index", value: 30, sex: .male), .suboptimalLow)
        XCTAssertEqual(LabRatioCutoffs.status(markerID: "free-androgen-index", value: 24, sex: .male), .clinicallyLow)
        XCTAssertEqual(LabRatioCutoffs.status(markerID: "free-androgen-index", value: 130, sex: .male), .clinicallyHigh)
        XCTAssertEqual(LabRatioCutoffs.status(markerID: "free-androgen-index", value: 3, sex: .female), .optimal)
        XCTAssertEqual(LabRatioCutoffs.status(markerID: "free-androgen-index", value: 6, sex: .female), .suboptimalHigh)
        XCTAssertEqual(LabRatioCutoffs.status(markerID: "free-androgen-index", value: 9, sex: .female), .clinicallyHigh)
    }

    func testOtherMarkersHaveNoOwnerCutoffs() {
        XCTAssertNil(LabRatioCutoffs.status(markerID: "ferritin", value: 50, sex: .male))
    }

    func testTheReaderUsesTheCutoffsInsteadOfLeavingARatioWithoutAVerdict() throws {
        let json = #"{"markers": [{"id": "homa-ir", "name": "HOMA-IR", "computed": true, "units": [{"unit": "ratio", "default": true}]}]}"#
        let marker = try XCTUnwrap(try LabCatalogue(data: Data(json.utf8)).marker("homa-ir"))

        XCTAssertEqual(LabReader.read(value: 1.17, unit: "ratio", marker: marker, sex: .male).markerStatus, .suboptimalHigh)
        XCTAssertEqual(LabReader.read(value: 3.0, unit: "ratio", marker: marker, sex: .male).markerStatus, .clinicallyHigh)
        XCTAssertEqual(LabReader.read(value: 0.8, unit: "ratio", marker: marker, sex: .male).markerStatus, .optimal)
    }

    func testTrendBandsOfARatioFollowTheCutoffs() {
        let zones = LabRatioCutoffs.trendBands(markerID: "homa-ir", sex: .male)

        XCTAssertEqual(zones, [LabTrendBand(kind: .optimal, low: nil, high: 1.0), LabTrendBand(kind: .suboptimal, low: 1.0, high: 2.5),
                               LabTrendBand(kind: .clinical, low: 2.5, high: nil)])
    }
}
