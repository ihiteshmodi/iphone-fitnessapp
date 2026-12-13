import XCTest
@testable import FitnessCore

final class TrendBandTests: XCTestCase {
    private let json = #"""
    {"markers": [
     {"id": "ferritin", "name": "Ferritin", "units": [{"unit": "ng/mL", "default": true}],
      "bands": [
        {"label": "Lab", "kind": "lab", "low": 30, "high": 400, "unit": "ng/mL", "sex": "any"},
        {"label": "Optimal", "kind": "optimal", "low": 60, "high": 140, "unit": "ng/mL", "sex": "any"}]},
     {"id": "triglycerides", "name": "Triglycerides", "units": [{"unit": "mg/dL", "default": true}],
      "bands": [
        {"label": "Lab", "kind": "lab", "low": null, "high": 150, "unit": "mg/dL", "sex": "any"},
        {"label": "Optimal", "kind": "optimal", "low": null, "high": 100, "unit": "mg/dL", "sex": "any"}]},
     {"id": "optimal-only", "name": "Optimal only", "units": [{"unit": "u", "default": true}],
      "bands": [{"label": "Optimal", "kind": "optimal", "low": 10, "high": 20, "unit": "u", "sex": "any"}]},
     {"id": "by-sex", "name": "By sex", "units": [{"unit": "u", "default": true}],
      "bands": [
        {"label": "Optimal", "kind": "optimal", "low": 35, "high": 90, "unit": "u", "sex": "male"},
        {"label": "Optimal", "kind": "optimal", "low": 0.5, "high": 5, "unit": "u", "sex": "female"}]},
     {"id": "alt", "name": "ALT", "units": [{"unit": "U/L", "default": true}],
      "strata": [{"population": "Male", "sex": "male", "unit": "U/L", "standardLow": 7, "standardHigh": 56, "optimalLow": 17, "optimalHigh": 25, "bands": [
        {"tier": "optimal", "min": null, "max": 17}, {"tier": "optimal", "min": 17, "max": 25},
        {"tier": "borderline_high", "min": 25, "max": 40}, {"tier": "high", "min": 40, "max": 100}]}]},
     {"id": "no-ranges", "name": "No ranges", "units": [{"unit": "u", "default": true}], "bands": []}
    ]}
    """#
    private var catalogue: LabCatalogue!

    override func setUpWithError() throws { catalogue = try LabCatalogue(data: Data(json.utf8)) }

    private func bands(_ id: String, sex: LabSex = .male) -> [LabTrendBand] {
        LabTrendBands.build(marker: catalogue.marker(id)!, sex: sex, reading: nil)
    }

    func testFiveZonesForAMarkerWithBothLimits() {
        XCTAssertEqual(bands("ferritin"), [
            LabTrendBand(kind: .clinical, low: nil, high: 30), LabTrendBand(kind: .suboptimal, low: 30, high: 60),
            LabTrendBand(kind: .optimal, low: 60, high: 140), LabTrendBand(kind: .suboptimal, low: 140, high: 400),
            LabTrendBand(kind: .clinical, low: 400, high: nil)])
    }

    func testBandsTheVaultTagsOptimalAreGreenToo() throws {
        let marker = try XCTUnwrap(catalogue.marker("alt"))
        let reading = LabReader.read(value: 20, unit: "U/L", marker: marker, sex: .male)

        XCTAssertEqual(LabTrendBands.build(marker: marker, sex: .male, reading: reading), [
            LabTrendBand(kind: .clinical, low: nil, high: 7), LabTrendBand(kind: .optimal, low: 7, high: 25),
            LabTrendBand(kind: .suboptimal, low: 25, high: 56), LabTrendBand(kind: .clinical, low: 56, high: nil)])
    }

    func testAMarkerWithOnlyAnUpperLimit() {
        XCTAssertEqual(bands("triglycerides"), [
            LabTrendBand(kind: .optimal, low: nil, high: 100), LabTrendBand(kind: .suboptimal, low: 100, high: 150),
            LabTrendBand(kind: .clinical, low: 150, high: nil)])
    }

    func testWithoutALabRangeNothingIsRed() {
        XCTAssertEqual(bands("optimal-only"), [
            LabTrendBand(kind: .suboptimal, low: nil, high: 10), LabTrendBand(kind: .optimal, low: 10, high: 20),
            LabTrendBand(kind: .suboptimal, low: 20, high: nil)])
    }

    func testTheOptimalBandFollowsSex() {
        XCTAssertEqual(bands("by-sex", sex: .male).first { $0.kind == .optimal }, LabTrendBand(kind: .optimal, low: 35, high: 90))
        XCTAssertEqual(bands("by-sex", sex: .female).first { $0.kind == .optimal }, LabTrendBand(kind: .optimal, low: 0.5, high: 5))
    }

    func testNoRangesMeansNoBands() {
        XCTAssertTrue(bands("no-ranges").isEmpty)
    }

    func testTheRealCatalogueGivesTheFreeAndrogenIndexItsOwnBandPerSex() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("output/labs-catalogue.json")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("output/labs-catalogue.json is not built") }
        let fai = try XCTUnwrap(LabCatalogue(data: Data(contentsOf: url)).marker("free-androgen-index"))

        XCTAssertEqual(LabTrendBands.build(marker: fai, sex: .male, reading: nil).first { $0.kind == .optimal }, LabTrendBand(kind: .optimal, low: 35, high: 90))
        XCTAssertEqual(LabTrendBands.build(marker: fai, sex: .female, reading: nil).first { $0.kind == .optimal }, LabTrendBand(kind: .optimal, low: 0.5, high: 5))
    }
}
