import XCTest
@testable import FitnessCore

/// The exact shape of the export's latest-value fallback, for ai-analysis-export.feature "every marker's newest result".
final class AiExportGoldenTests: XCTestCase {
    private let catalogueJSON = #"""
    {"markers": [
     {"id": "a", "name": "A", "chapter": "X", "units": [{"unit": "u", "default": true}]},
     {"id": "b", "name": "B", "chapter": "X", "units": [{"unit": "u", "default": true}]},
     {"id": "c", "name": "C", "chapter": "X", "units": [{"unit": "u", "default": true}]}
    ]}
    """#

    private func result(_ id: String, _ name: String, _ value: Int) -> String {
        """
        {"marker_id": "\(id)", "name": "\(name)", "value": \(value), "unit": "u", "calculated": false, "status": null,
         "vault_standard_range": {"low": null, "high": null}, "vault_optimal_range": {"low": null, "high": null},
         "lab_printed_range": {"low": null, "high": null}, "range_used_for_status": "none", "vault_low_high_bands": []}
        """
    }

    private func group(_ day: String, results: [String]) -> String {
        let context = ["fasted_hours", "trained_hard_72h", "alcohol_last_5_days", "biotin_stopped", "iron_stopped", "ill_recently",
                       "poor_sleep", "acute_stress", "recent_vaccine_or_surgery", "cycle_day", "cycle_phase", "medications_noted", "note"]
            .map { "\"\($0)\": null" }.joined(separator: ", ")
        return """
        {"date": "\(day)", "time": null, "lab": null, "context": {\(context)}, "as_of_date": "\(day)", "outside_export_window": true,
         "results": [\(results.joined(separator: ","))]}
        """
    }

    func testWithNoDrawInTheRangeEveryMarkersNewestResultIsGroupedByItsDrawDate() throws {
        let db = try Database.inMemory()
        let catalogue = try LabCatalogue(data: Data(catalogueJSON.utf8))
        let draws = LabDrawService(db, catalogue: catalogue)
        let older = try draws.addDraw(LabDrawDraft(date: date("2026-11-28")))
        try draws.addResult(drawID: older, markerID: "a", value: 10, unit: "u")
        try draws.addResult(drawID: older, markerID: "b", value: 4, unit: "u")
        let newer = try draws.addDraw(LabDrawDraft(date: date("2026-12-04")))
        try draws.addResult(drawID: newer, markerID: "c", value: 7, unit: "u")

        let data = try AiAnalysisExportService(db, catalogue: catalogue).json(
            range: .custom(from: date("2026-12-15"), to: date("2026-12-20")), markers: .all,
            sections: AiExportSelection(sections: [.body, .bloodwork]), today: date("2026-12-20"))

        let file = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let expected = """
        {"lab_draws": [\(group("2026-11-28", results: [result("b", "B", 4), result("a", "A", 10)])),
                       \(group("2026-12-04", results: [result("c", "C", 7)]))],
         "lab_patterns": {"note": "No named patterns in the newest results (data up to 2026-12-04)",
                          "as_of_date": "2026-12-04", "outside_export_window": true},
         "lab_discordances": {"note": "No discordances in the newest results (data up to 2026-12-04)",
                              "as_of_date": "2026-12-04", "outside_export_window": true},
         "body_measurements": {"note": "Nothing recorded on or before 2026-12-20"}}
        """
        let golden = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(expected.utf8)) as? [String: Any])
        for (key, value) in golden {
            XCTAssertEqual(file[key] as? NSObject, value as? NSObject, key)
        }
    }
}
