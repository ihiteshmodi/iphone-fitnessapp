import XCTest
@testable import FitnessCore

/// Scenarios from ai-analysis-export.feature. Today is 2026-10-20.
final class AiAnalysisExportTests: XCTestCase {
    private let today = ISODate("2026-10-20")!
    private var db: Database!
    private var whey = 0, oats = 0, banana = 0
    private let labJSON = #"""
    {"markers": [
     {"id": "ldl-c", "name": "LDL-C", "chapter": "Lipids", "units": [{"unit": "mg/dL", "default": true}],
      "bands": [{"label": "Lab", "kind": "lab", "low": null, "high": 100, "unit": "mg/dL"},
                {"label": "Optimal", "kind": "optimal", "low": null, "high": 70, "unit": "mg/dL"}]},
     {"id": "glucose", "name": "Glucose", "chapter": "Metabolic", "units": [{"unit": "mg/dL", "default": true}],
      "bands": [{"label": "Lab", "kind": "lab", "low": 65, "high": 99, "unit": "mg/dL"},
                {"label": "Optimal", "kind": "optimal", "low": 70, "high": 90, "unit": "mg/dL"}]},
     {"id": "a", "name": "A", "chapter": "X", "units": [{"unit": "u", "default": true}]},
     {"id": "b", "name": "B", "chapter": "X", "units": [{"unit": "u", "default": true}]},
     {"id": "a-b", "name": "A minus B", "chapter": "X", "computed": true, "units": [{"unit": "u", "default": true}],
      "formula": {"expr": "{a} - {b}", "inputs": {"a": "u", "b": "u"}}}
    ]}
    """#

    override func setUpWithError() throws {
        db = try Database.inMemory()
        let library = FoodLibrary(db)
        whey = try library.add(FoodDraft(name: "Whey Isolate", kind: .supplement, unit: "g", baseQuantity: 100, protein: 82, carbs: 6, fat: 2))
        oats = try library.add(FoodDraft(name: "Rolled Oats", unit: "g", baseQuantity: 100, protein: 13, carbs: 68, fat: 7, fiber: 10))
        banana = try library.add(FoodDraft(name: "Banana", unit: "g", baseQuantity: 100, carbs: 23))
        let plans = DietPlanService(db)
        try plans.addItem(foodID: oats, quantity: 60, meal: "Morning", from: date("2026-08-01"))
        try plans.addItem(foodID: whey, quantity: 30, meal: "Morning", from: date("2026-08-01"))
        try plans.changeItem(meal: "Morning", foodID: oats, from: date("2026-10-01"), quantity: 80)
        try plans.removeItem(meal: "Morning", foodID: whey, from: date("2026-10-01"))
        try plans.addItem(foodID: banana, quantity: 100, meal: "Snack", from: date("2026-10-01"))
        try SupplementStops(db).markStopped(foodID: whey, on: date("2026-10-01"), reason: "bloating")
        try DietDayService(db).setMealEaten(true, meal: "Morning", on: date("2026-10-05"))
        let log = LogBodyMetrics(db)
        try log.logWeight(kg: 81.2, on: date("2026-06-01"))
        try log.logWeight(kg: 80.4, on: date("2026-09-10"))
        try log.logWeight(kg: 79.9, on: date("2026-10-10"))
    }

    private func catalogue() throws -> LabCatalogue { try LabCatalogue(data: Data(labJSON.utf8)) }

    private func addDraws() throws {
        let cat = try catalogue()
        let draws = LabDrawService(db, catalogue: cat)
        let old = try draws.addDraw(LabDrawDraft(date: date("2026-04-01"), fastedHours: 10))
        try draws.addResult(drawID: old, markerID: "ldl-c", value: 90, unit: "mg/dL", labHigh: 100)
        let recent = try draws.addDraw(LabDrawDraft(date: date("2026-09-15"), time: "08:00", fastedHours: 12, alcohol5d: true, biotinStopped: false, illRecently: false))
        try draws.addResult(drawID: recent, markerID: "ldl-c", value: 130, unit: "mg/dL")
        try draws.addResult(drawID: recent, markerID: "glucose", value: 85, unit: "mg/dL")
        try draws.addResult(drawID: recent, markerID: "a", value: 10, unit: "u")
        try draws.addResult(drawID: recent, markerID: "b", value: 4, unit: "u")
    }

    private func export(_ range: AiExportRange = .months(3), markers: AiMarkerSelection = .all, withLabs: Bool = true) throws -> [String: Any] {
        let service = AiAnalysisExportService(db, catalogue: withLabs ? try catalogue() : nil)
        let data = try service.json(range: range, markers: markers, today: today)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func array(_ json: [String: Any], _ key: String) throws -> [[String: Any]] { try XCTUnwrap(json[key] as? [[String: Any]], key) }

    func testRangesResolveToTheirSpans() {
        let planStart = ISODate("2026-10-01")
        XCTAssertEqual(AiExportRange.currentPlan.resolve(today: today, planStart: planStart, firstDataDay: nil).from, date("2026-10-01"))
        XCTAssertEqual(AiExportRange.months(3).resolve(today: today, planStart: planStart, firstDataDay: nil).from, date("2026-07-20"))
        XCTAssertEqual(AiExportRange.months(12).resolve(today: today, planStart: planStart, firstDataDay: nil).from, date("2025-10-20"))
        XCTAssertEqual(AiExportRange.allTime.resolve(today: today, planStart: planStart, firstDataDay: date("2026-04-01")).from, date("2026-04-01"))
        let custom = AiExportRange.custom(from: date("2026-09-01"), to: date("2026-09-30")).resolve(today: today, planStart: planStart, firstDataDay: nil)
        XCTAssertEqual([custom.from, custom.to], [date("2026-09-01"), date("2026-09-30")])
    }

    func testTheGuideComesFirstDescribesEverySectionAndGivesNoAnalysisInstructions() throws {
        try addDraws()

        let json = try export()

        let guide = try XCTUnwrap(json["guide"] as? [String: Any])
        let sections = try XCTUnwrap(guide["sections"] as? [String: String])
        XCTAssertEqual(Set(sections.keys), Set(json.keys).subtracting(["guide", "meta"]))
        XCTAssertTrue(sections.values.allSatisfy { !$0.isEmpty })
        let range = try XCTUnwrap(guide["range"] as? [String: Any])
        XCTAssertEqual(range["from"] as? String, "2026-07-20")
        XCTAssertEqual(range["to"] as? String, "2026-10-20")
        let text = String(decoding: try JSONSerialization.data(withJSONObject: guide), as: UTF8.self).lowercased()
        for banned in ["you should", "analyse", "analyze", "recommend", "interpret"] { XCTAssertFalse(text.contains(banned), banned) }
    }

    func testALabPrintedRangeIsReportedSeparatelyAndOnlyDecidesWhenTheVaultHasNone() throws {
        let cat = try catalogue()
        let draws = LabDrawService(db, catalogue: cat)
        let draw = try draws.addDraw(LabDrawDraft(date: date("2026-09-15")))
        try draws.addResult(drawID: draw, markerID: "a", value: 10, unit: "u", labLow: 2, labHigh: 8)

        let a = try XCTUnwrap(try array(try export(), "lab_draws").first?["results"] as? [[String: Any]])
        let row = try XCTUnwrap(a.first { ($0["marker_id"] as? String) == "a" })

        XCTAssertEqual((row["lab_printed_range"] as? [String: Any])?["high"] as? Double, 8)
        XCTAssertEqual(row["range_used_for_status"] as? String, "lab_printed_range")
        XCTAssertEqual(row["status"] as? String, "clinicallyHigh")
    }

    func testTheGuideExplainsEachRangeFieldAndEachStatus() throws {
        try addDraws()

        let guide = try XCTUnwrap(try export()["guide"] as? [String: Any])
        let fields = try XCTUnwrap(guide["result_fields"] as? [String: String])

        for key in ["vault_standard_range", "vault_optimal_range", "lab_printed_range", "range_used_for_status", "vault_low_high_bands", "status"] {
            XCTAssertFalse((fields[key] ?? "").isEmpty, key)
        }
    }

    func testTheFileStartsWithTheGuide() throws {
        let data = try AiAnalysisExportService(db, catalogue: nil).json(range: .months(3), markers: .all, today: today)
        let text = String(decoding: data, as: UTF8.self)

        XCTAssertLessThan(try XCTUnwrap(text.range(of: "\"guide\"")).lowerBound, try XCTUnwrap(text.range(of: "\"diet_plan_versions\"")).lowerBound)
    }

    func testBothPlanVersionsAreListedForThreeMonthsButOnlyTheCurrentOneForCurrentPlan() throws {
        XCTAssertEqual(try array(try export(.months(3)), "diet_plan_versions").map { $0["effective_from"] as? String }, ["2026-08-01", "2026-10-01"])
        XCTAssertEqual(try array(try export(.currentPlan), "diet_plan_versions").map { $0["effective_from"] as? String }, ["2026-10-01"])
    }

    func testTheChangeListSaysWhatWasAddedRemovedAndResized() throws {
        let change = try XCTUnwrap(try array(try export(.months(3)), "diet_version_changes").last)

        XCTAssertEqual(change["from_version"] as? String, "2026-08-01")
        XCTAssertEqual(change["to_version"] as? String, "2026-10-01")
        XCTAssertEqual((change["added"] as? [[String: Any]])?.compactMap { $0["food"] as? String }, ["Banana"])
        XCTAssertEqual((change["removed"] as? [[String: Any]])?.compactMap { $0["food"] as? String }, ["Whey Isolate"])
        let changed = try XCTUnwrap((change["quantity_changed"] as? [[String: Any]])?.first)
        XCTAssertEqual(changed["food"] as? String, "Rolled Oats")
        XCTAssertEqual(changed["from"] as? Double, 60)
        XCTAssertEqual(changed["to"] as? Double, 80)
    }

    func testEachDayShowsPlannedAgainstEatenAndWhatWasEaten() throws {
        let days = try array(try export(.months(3)), "daily_intake")
        let fifth = try XCTUnwrap(days.first { ($0["date"] as? String) == "2026-10-05" })

        let planned = try XCTUnwrap(fifth["planned"] as? [String: Any])
        let eaten = try XCTUnwrap(fifth["eaten"] as? [String: Any])
        XCTAssertGreaterThan(try XCTUnwrap(planned["calories"] as? Double), 0)
        XCTAssertGreaterThan(try XCTUnwrap(eaten["calories"] as? Double), 0)
        XCTAssertEqual(fifth["logged"] as? Bool, true)
        XCTAssertTrue((fifth["items_eaten"] as? [[String: Any]])?.contains { ($0["food"] as? String) == "Rolled Oats" } ?? false)
        XCTAssertEqual(days.first { ($0["date"] as? String) == "2026-10-06" }?["logged"] as? Bool, false)
    }

    func testAStoppedSupplementIsListedWithItsDateAndReason() throws {
        let whey = try XCTUnwrap(try array(try export(.months(3)), "supplements").first { ($0["name"] as? String) == "Whey Isolate" })

        XCTAssertEqual(whey["status"] as? String, "stopped")
        XCTAssertEqual(whey["stopped_on"] as? String, "2026-10-01")
        XCTAssertEqual(whey["reason"] as? String, "bloating")
    }

    func testOnlyWeighInsInsideTheRangeAreListed() throws {
        let weights = try array(try export(.months(3)), "body_weight")

        XCTAssertEqual(weights.map { $0["date"] as? String }, ["2026-09-10", "2026-10-10"])
        XCTAssertEqual(weights.map { $0["kg"] as? Double }, [80.4, 79.9])
    }

    func testDrawsInRangeCarryTheirContextAndEveryResultWithStatusAndLabRange() throws {
        try addDraws()

        let draws = try array(try export(.months(3)), "lab_draws")

        XCTAssertEqual(draws.map { $0["date"] as? String }, ["2026-09-15"])
        let draw = try XCTUnwrap(draws.first)
        let context = try XCTUnwrap(draw["context"] as? [String: Any])
        XCTAssertEqual(context["fasted_hours"] as? Double, 12)
        XCTAssertEqual(context["alcohol_last_5_days"] as? Bool, true)
        XCTAssertEqual(context["biotin_stopped"] as? Bool, false)
        let results = try XCTUnwrap(draw["results"] as? [[String: Any]])
        let ldl = try XCTUnwrap(results.first { ($0["marker_id"] as? String) == "ldl-c" })
        XCTAssertEqual(ldl["status"] as? String, "clinicallyHigh")
        XCTAssertEqual((ldl["vault_optimal_range"] as? [String: Any])?["high"] as? Double, 70)
        XCTAssertEqual((ldl["vault_standard_range"] as? [String: Any])?["high"] as? Double, 100)
        XCTAssertEqual(ldl["range_used_for_status"] as? String, "vault_standard_range")
        XCTAssertNil(ldl["lab_range"], "the lab's own range has its own clearly named field")
        XCTAssertEqual((ldl["lab_printed_range"] as? [String: Any])?["high"] as? NSNull, NSNull())
        let ratio = try XCTUnwrap(results.first { ($0["marker_id"] as? String) == "a-b" })
        XCTAssertEqual(ratio["calculated"] as? Bool, true)
        XCTAssertEqual(ratio["value"] as? Double, 6)
    }

    func testTheMarkerPickerNarrowsToOutOfOptimalOrHandPickedMarkers() throws {
        try addDraws()

        let outOfOptimal = try array(try export(.allTime, markers: .outOfOptimal), "lab_draws")
        let picked = try array(try export(.allTime, markers: .handPicked(["glucose"])), "lab_draws")

        let ids = Set(outOfOptimal.flatMap { ($0["results"] as? [[String: Any]]) ?? [] }.compactMap { $0["marker_id"] as? String })
        XCTAssertEqual(ids, ["ldl-c"])
        XCTAssertEqual(outOfOptimal.count, 2, "LDL-C keeps its older draw so the trend stays visible")
        XCTAssertEqual(Set(picked.flatMap { ($0["results"] as? [[String: Any]]) ?? [] }.compactMap { $0["marker_id"] as? String }), ["glucose"])
    }

    func testWithoutTheLabsCatalogueTheBloodworkSectionsAreLeftOut() throws {
        let json = try export(withLabs: false)

        XCTAssertNil(json["lab_draws"])
        XCTAssertNil(json["lab_patterns"])
        XCTAssertNotNil(json["diet_plan_versions"])
    }

    func testPatternsAreListedWhenBloodworkIsIncluded() throws {
        try addDraws()

        let json = try export()

        XCTAssertNotNil(json["lab_patterns"] as? [String: Any])
    }

    // MARK: Baseline snapshot when nothing is inside the range

    private func custom(_ from: String, _ to: String) -> AiExportRange { .custom(from: date(from), to: date(to)) }

    func testWithNoDrawInTheRangeTheLatestDrawBeforeItsEndIsGivenAndTagged() throws {
        try addDraws()

        let draws = try array(try export(custom("2026-10-01", "2026-10-20")), "lab_draws")

        XCTAssertEqual(draws.map { $0["date"] as? String }, ["2026-09-15"])
        XCTAssertEqual(draws.first?["as_of_date"] as? String, "2026-09-15")
        XCTAssertEqual(draws.first?["outside_export_window"] as? Bool, true)
        XCTAssertFalse(((draws.first?["results"] as? [[String: Any]]) ?? []).isEmpty)
    }

    func testDrawsInsideTheRangeAreTheOnlyOnesListedAndCarryNoTags() throws {
        try addDraws()

        let draws = try array(try export(custom("2026-09-01", "2026-10-20")), "lab_draws")

        XCTAssertEqual(draws.map { $0["date"] as? String }, ["2026-09-15"])
        XCTAssertNil(draws.first?["as_of_date"])
        XCTAssertNil(draws.first?["outside_export_window"])
    }

    func testADrawOnlyAfterTheEndDateLeavesTheSectionsEmptyAndUntagged() throws {
        try addDraws()

        let json = try export(custom("2026-03-01", "2026-03-31"))

        XCTAssertEqual(try array(json, "lab_draws").count, 0)
        let patterns = try XCTUnwrap(json["lab_patterns"] as? [String: Any])
        XCTAssertNil(patterns["as_of_date"])
        XCTAssertNil(patterns["outside_export_window"])
        XCTAssertEqual((patterns["discordances"] as? [Any])?.count, 0)
    }

    func testPatternsFollowTheSameRuleAndAreCutOffAtTheEndDate() throws {
        try addDraws()

        let outside = try XCTUnwrap(try export(custom("2026-10-01", "2026-10-20"))["lab_patterns"] as? [String: Any])
        let inside = try XCTUnwrap(try export(custom("2026-09-01", "2026-10-20"))["lab_patterns"] as? [String: Any])
        let beforeAnyDraw = try XCTUnwrap(try export(custom("2026-03-01", "2026-03-31"))["lab_patterns"] as? [String: Any])

        XCTAssertEqual(outside["as_of_date"] as? String, "2026-09-15")
        XCTAssertEqual(outside["outside_export_window"] as? Bool, true)
        XCTAssertNil(inside["as_of_date"])
        XCTAssertNil(beforeAnyDraw["as_of_date"])
    }

    func testTheGuideExplainsTheTwoBaselineTags() throws {
        let guide = try XCTUnwrap(try export()["guide"] as? [String: Any])
        let fields = try XCTUnwrap(guide["result_fields"] as? [String: String])

        XCTAssertFalse((fields["as_of_date"] ?? "").isEmpty)
        XCTAssertFalse((fields["outside_export_window"] ?? "").isEmpty)
    }
}
