import XCTest
@testable import FitnessCore

final class MarkerStatusTests: XCTestCase {
    private let json = #"""
    {"markers": [
     {"id": "ferritin", "name": "Ferritin", "units": [{"unit": "ng/mL", "default": true}],
      "bands": [
        {"label": "Lab", "kind": "lab", "low": 30, "high": 400, "unit": "ng/mL", "sex": "any"},
        {"label": "Optimal", "kind": "optimal", "low": 60, "high": 140, "unit": "ng/mL", "sex": "any"}]},
     {"id": "banded", "name": "Banded", "units": [{"unit": "u", "default": true}],
      "strata": [{"population": "Adult All", "sex": "any", "unit": "u", "bands": [
        {"tier": "critical_low", "min": null, "max": 10},
        {"tier": "low", "min": 10, "max": 20},
        {"tier": "suboptimal_low", "min": 20, "max": 30},
        {"tier": "optimal", "min": 30, "max": 50},
        {"tier": "borderline_high", "min": 50, "max": 60},
        {"tier": "high", "min": 60, "max": null}]}]},
     {"id": "dhea-s", "name": "DHEA-S", "units": [{"unit": "ug/dL", "default": true}],
      "strata": [{"population": "Male", "sex": "male", "unit": "ug/dL", "standardLow": 30, "standardHigh": 640,
                  "optimalLow": null, "optimalHigh": null, "sweetSpot": "Upper third of age-adjusted range",
        "bands": [
          {"tier": "low", "min": null, "max": null},
          {"tier": "suboptimal_low", "min": null, "max": null},
          {"tier": "optimal", "min": null, "max": null},
          {"tier": "high", "min": null, "max": 700},
          {"tier": "critical_high", "min": 700, "max": null}]}]},
     {"id": "insulin", "name": "Fasting insulin", "units": [{"unit": "u", "default": true}],
      "strata": [{"population": "Adult All", "sex": "any", "unit": "u", "standardLow": 2.6, "standardHigh": 24.9, "optimalLow": 2, "optimalHigh": 5, "bands": [
        {"tier": "optimal", "min": null, "max": 5},
        {"tier": "borderline_high", "min": 7, "max": 10},
        {"tier": "high", "min": 10, "max": 15},
        {"tier": "critical_high", "min": 25, "max": null}]}]},
     {"id": "rf", "name": "Rheumatoid Factor", "needsLabRange": true, "units": [{"unit": "IU/mL", "default": true}]},
     {"id": "urine-nitrites", "name": "Urine nitrites", "units": [],
      "bands": [{"label": "Negative", "kind": "optimal", "values": ["Negative"]},
                {"label": "Positive", "kind": "high", "values": ["Positive"]}]}
    ]}
    """#
    private var catalogue: LabCatalogue!
    private let prefs = LabPreferences(sex: .male, isSexConfirmed: true)

    override func setUpWithError() throws { catalogue = try LabCatalogue(data: Data(json.utf8)) }

    private func status(_ marker: String, _ value: Double, unit: String, labLow: Double? = nil, labHigh: Double? = nil) -> MarkerStatus? {
        let result = LabResult(id: 1, drawID: 1, date: date("2026-10-01"), markerID: marker, value: value, unit: unit,
                               labLow: labLow, labHigh: labHigh, defaultValue: value, defaultUnit: unit)
        return LabReader.read(result: result, marker: catalogue.marker(marker)!, preferences: prefs).markerStatus
    }

    func testFerritinFiveTiers() {
        let rows: [(Double, MarkerStatus)] = [
            (20, .clinicallyLow), (40, .suboptimalLow), (100, .optimal), (200, .suboptimalHigh), (500, .clinicallyHigh)]
        for (value, expected) in rows {
            XCTAssertEqual(status("ferritin", value, unit: "ng/mL"), expected, "ferritin \(value)")
        }
    }

    func testSuboptimalDriftKeepsTheOutsideOptimalFlagButIsNotClinical() throws {
        let result = LabResult(id: 1, drawID: 1, date: date("2026-10-01"), markerID: "ferritin", value: 40, unit: "ng/mL",
                               defaultValue: 40, defaultUnit: "ng/mL")
        let reading = LabReader.read(result: result, marker: try XCTUnwrap(catalogue.marker("ferritin")), preferences: prefs)

        XCTAssertEqual(reading.status, .low)
        XCTAssertEqual(reading.markerStatus, .suboptimalLow)
    }

    func testBandNamesDecideWhenThereIsNoLabRange() {
        let rows: [(Double, MarkerStatus)] = [
            (5, .clinicallyLow), (15, .clinicallyLow), (25, .suboptimalLow), (40, .optimal), (55, .suboptimalHigh), (70, .clinicallyHigh)]
        for (value, expected) in rows {
            XCTAssertEqual(status("banded", value, unit: "u"), expected, "banded \(value)")
        }
    }

    func testABandTheVaultCallsHighIsHighEvenInsideTheLabRange() {
        XCTAssertEqual(status("insulin", 8, unit: "u"), .suboptimalHigh, "borderline_high is only suboptimal")
        XCTAssertEqual(status("insulin", 12, unit: "u"), .clinicallyHigh, "the vault's band is named high")
        XCTAssertEqual(status("insulin", 26, unit: "u"), .clinicallyHigh)
    }

    func testALegacyBandKindLowOrHighIsClinicalToo() throws {
        let cat = try LabCatalogue(data: Data(#"""
        {"markers": [{"id": "m", "name": "M", "units": [{"unit": "u", "default": true}], "bands": [
          {"label": "Lab", "kind": "lab", "low": 30, "high": 400, "unit": "u"},
          {"label": "Optimal", "kind": "optimal", "low": 60, "high": 140, "unit": "u"},
          {"label": "Watch", "kind": "watch", "low": 140, "high": 200, "unit": "u"},
          {"label": "Elevated", "kind": "high", "low": 200, "high": 300, "unit": "u"}]}]}
        """#.utf8))
        let m = try XCTUnwrap(cat.marker("m"))

        XCTAssertEqual(LabReader.read(value: 170, unit: "u", marker: m, sex: .male).markerStatus, .suboptimalHigh)
        XCTAssertEqual(LabReader.read(value: 250, unit: "u", marker: m, sex: .male).markerStatus, .clinicallyHigh)
    }

    func testBandsWithoutNumbersNeverMakeAValueClinicallyLow() {
        XCTAssertNil(status("dhea-s", 120, unit: "ug/dL"))
        XCTAssertEqual(status("dhea-s", 20, unit: "ug/dL"), .clinicallyLow)
        XCTAssertEqual(status("dhea-s", 700, unit: "ug/dL"), .clinicallyHigh)
    }

    func testTheLabsPrintedRangeIsUsedWhenTheVaultHasNone() {
        XCTAssertEqual(status("rf", 45, unit: "IU/mL", labLow: 0, labHigh: 14), .clinicallyHigh)
        XCTAssertEqual(status("rf", 10, unit: "IU/mL", labLow: 0, labHigh: 14), .optimal)
    }

    func testQualitativeResultsMapToOptimalOrClinicallyHigh() {
        func read(_ text: String) -> MarkerStatus? {
            let result = LabResult(id: 1, drawID: 1, date: date("2026-10-01"), markerID: "urine-nitrites", value: 0, textValue: text, unit: "")
            return LabReader.read(result: result, marker: catalogue.marker("urine-nitrites")!, preferences: prefs).markerStatus
        }
        XCTAssertEqual(read("Negative"), .optimal)
        XCTAssertEqual(read("Positive"), .clinicallyHigh)
    }

    func testInTheRealCatalogueAMidRangeValueIsNeverClinical() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("output/labs-catalogue.json")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("output/labs-catalogue.json is not built") }
        let real = try LabCatalogue(data: Data(contentsOf: url))
        var checked = 0
        for marker in real.markers {
            for sex in [LabSex.male, .female] {
                let prefs = LabPreferences(sex: sex, isSexConfirmed: true)
                func read(_ value: Double, _ unit: String) -> LabReading {
                    let result = LabResult(id: 1, drawID: 1, date: date("2026-10-01"), markerID: marker.id, value: value, unit: unit,
                                           defaultValue: value, defaultUnit: unit)
                    return LabReader.read(result: result, marker: marker, preferences: prefs)
                }
                guard let unit = marker.defaultUnit, let stratum = read(1, unit).activeStratum,
                      let low = stratum.standardLow, let high = stratum.standardHigh, high > low else { continue }
                let mid = (low + high) / 2
                // Mid-range is clinical only when the vault itself names a low/high band there.
                let namedByVault = stratum.bands.contains { band in
                    let n = band.tier.lowercased()
                    return (n == "low" || n == "high" || n.hasPrefix("critical")) && (band.min.map { mid >= $0 } ?? true) && (band.max.map { mid <= $0 } ?? true)
                        && !(band.min == nil && band.max == nil)
                }
                if !namedByVault { XCTAssertFalse(read(mid, unit).markerStatus?.isClinical ?? false, "\(marker.id) \(sex) \(stratum.population) at \(mid)") }
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 20)
    }
}
