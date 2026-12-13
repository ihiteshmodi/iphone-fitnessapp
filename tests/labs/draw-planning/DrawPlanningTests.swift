import XCTest
@testable import FitnessCore

final class DrawPlanningTests: XCTestCase {
    private let json = #"""
    {"markers": [
     {"id": "ferritin", "name": "Ferritin", "aliases": ["serum ferritin"], "units": [{"unit": "ng/mL", "default": true}],
      "bands": [{"label": "Lab", "kind": "lab", "low": 30, "high": 400, "unit": "ng/mL"},
                {"label": "Optimal", "kind": "optimal", "low": 60, "high": 140, "unit": "ng/mL"}],
      "retest": [{"text": "Out-of-band fixture", "minWeeks": 8, "maxWeeks": 12, "after": "abnormal"},
                 {"text": "Routine fixture", "minWeeks": 26, "maxWeeks": 52, "after": "routine"}]},
     {"id": "glucose", "name": "Glucose", "units": [{"unit": "mg/dL", "default": true}],
      "bands": [{"label": "Optimal", "kind": "optimal", "low": 70, "high": 90, "unit": "mg/dL"}],
      "retest": [{"text": "Routine fixture", "minWeeks": 26, "maxWeeks": 52, "after": "routine"}]},
     {"id": "uric-acid", "name": "Uric acid", "units": [{"unit": "mg/dL", "default": true}]},
     {"id": "tsh", "name": "TSH", "units": [{"unit": "mIU/L", "default": true}]},
     {"id": "tsat", "name": "Transferrin saturation", "units": [{"unit": "%", "default": true}]}
    ],
     "panels": [
      {"id": "sugar", "name": "Sugar", "markers": ["glucose"], "askFor": "fasting", "when": "first"},
      {"id": "iron", "name": "Iron panel", "markers": ["ferritin"], "when": "first"},
      {"id": "chem", "name": "Chemistry", "markers": ["uric-acid"], "askFor": "order uric acid by name", "when": "first"},
      {"id": "ferritin-off", "name": "If ferritin is off", "markers": ["tsat"], "when": "conditional", "trigger": "Odd ferritin: add TSAT", "triggerMarkers": ["ferritin"]},
      {"id": "thyroid-extra", "name": "Thyroid add-on", "markers": ["tsh"], "when": "conditional", "triggerMarkers": ["glucose"]},
      {"id": "rare", "name": "Rare tests", "markers": ["sugar", "anti-ccp", "serum ferritin"], "when": "conditional", "triggerMarkers": ["ferritin"]}
     ],
     "prep": [
      {"id": "biotin", "text": "Stop biotin", "hoursBefore": 72},
      {"id": "iron-pills", "text": "Stop iron pills", "hoursBefore": 96, "markers": ["ferritin"]},
      {"id": "thyroid-only", "text": "Thyroid-only step", "hoursBefore": 24, "markers": ["tsh"]},
      {"id": "fast", "text": "Fast, water only", "hoursBefore": 12}
     ]}
    """#
    private var catalogue: LabCatalogue!
    private var db: Database!
    private var draws: LabDrawService!

    override func setUpWithError() throws {
        catalogue = try LabCatalogue(data: Data(json.utf8))
        db = try Database.inMemory()
        draws = LabDrawService(db, catalogue: catalogue)
    }

    private func planner() -> DrawPlanner { DrawPlanner(catalogue: catalogue, draws: draws, sex: .male) }

    private func result(_ marker: String, _ value: Double, _ unit: String, on day: String) throws {
        try draws.addResult(drawID: try draws.addDraw(LabDrawDraft(date: date(day))), markerID: marker, value: value, unit: unit)
    }

    func testTheFirstOrderIsTheBaselineWithEveryTestNamed() throws {
        let order = try planner().order()

        XCTAssertEqual(order.map(\.panel.id), ["sugar", "iron", "chem"])
        XCTAssertEqual(order.flatMap(\.tests).map(\.name), ["Glucose", "Ferritin", "Uric acid"])
        XCTAssertEqual(order.last?.panel.askFor, "order uric acid by name")
    }

    func testAnOffResultAddsItsConditionalPanel() throws {
        try result("ferritin", 20, "ng/mL", on: "2026-09-01")
        try result("glucose", 80, "mg/dL", on: "2026-09-01")

        let order = try planner().order()

        XCTAssertEqual(order.map(\.panel.id), ["sugar", "iron", "chem", "ferritin-off", "rare"])
        XCTAssertEqual(order[3].reason, "Odd ferritin: add TSAT")
    }

    func testPanelNamesExpandAliasesResolveAndUnknownTestsAreStillNamed() throws {
        try result("ferritin", 20, "ng/mL", on: "2026-09-01")

        let rare = try XCTUnwrap(try planner().order().first { $0.panel.id == "rare" })

        XCTAssertEqual(rare.tests.map(\.name), ["Glucose", "Anti ccp", "Ferritin"])
        XCTAssertEqual(rare.tests.map(\.markerID), ["glucose", nil, "ferritin"])
    }

    func testThePrepTimelineCountsBackFromTheDrawAndSkipsTestsNotOrdered() throws {
        let steps = planner().prepTimeline(drawDate: date("2026-12-10"), drawHour: 8, ordered: ["glucose", "ferritin", "uric-acid"])

        XCTAssertEqual(steps.map(\.step.id), ["iron-pills", "biotin", "fast"])
        XCTAssertEqual(steps.map(\.date.string), ["2026-12-06", "2026-12-07", "2026-12-09"])
    }

    func testRetestTiming() throws {
        try result("ferritin", 20, "ng/mL", on: "2026-09-01")
        try result("glucose", 80, "mg/dL", on: "2026-09-01")

        let due = try planner().retests()

        let ferritin = try XCTUnwrap(due.first { $0.marker.id == "ferritin" })
        XCTAssertEqual(ferritin.from?.string, "2026-10-27")
        XCTAssertEqual(ferritin.until?.string, "2026-11-24")
        XCTAssertEqual(ferritin.rule?.text, "Out-of-band fixture")
        XCTAssertEqual(due.first { $0.marker.id == "glucose" }?.from?.string, "2027-03-02")
        let uric = try XCTUnwrap(due.first { $0.marker.id == "uric-acid" })
        XCTAssertNil(uric.lastDate)
        XCTAssertEqual(uric.note, "Baseline: not tested yet")
    }

    func testPerMarkerDrawNotesReflexCoTestsUpgradesAndSexFilteredChecklist() throws {
        let richJSON = #"""
        {
          "markers": [
            {"id": "free-t3", "name": "Free T3", "units": [{"unit": "pg/mL", "default": true}],
             "bands": [{"label": "Lab", "kind": "lab", "low": 2.3, "high": 4.2, "unit": "pg/mL"},
                       {"label": "Optimal", "kind": "optimal", "low": 3.2, "high": 4.2, "unit": "pg/mL"}],
             "coTests": ["reverse-t3", "ferritin"]},
            {"id": "reverse-t3", "name": "Reverse T3", "units": [{"unit": "ng/dL", "default": true}]},
            {"id": "ferritin", "name": "Ferritin", "units": [{"unit": "ng/mL", "default": true}],
             "bands": [{"label": "Optimal", "kind": "optimal", "low": 80, "high": 150, "unit": "ng/mL"}]},
            {"id": "cortisol", "name": "Cortisol", "units": [{"unit": "ug/dL", "default": true}]},
            {"id": "amh", "name": "AMH", "units": [{"unit": "ng/mL", "default": true}],
             "bands": [{"label": "Optimal", "kind": "optimal", "low": 1.5, "high": 4.0, "unit": "ng/mL", "sex": "female"}]}
          ],
          "panels": [
            {"id": "baseline-male", "name": "Male hormone baseline", "markers": ["free-t3"], "when": "first", "tag": "male",
             "drawNotes": {"free-t3": "Draw 7-10 AM fasted"}},
            {"id": "baseline-upgrades", "name": "Upgrades", "markers": ["cortisol", "amh"], "when": "upgrade",
             "drawNotes": {"cortisol": "Order when stressed", "amh": "Order for ovarian reserve"}}
          ],
          "globalProtocols": {
            "fastingExemptMarkers": [],
            "checklist": {
              "nightBefore": ["Zero alcohol"],
              "morningOf": ["Water only"],
              "postDraw": ["Eat snack"],
              "loggingProtocol": ["Collection time", "Menstrual cycle day (for premenopausal females)"]
            },
            "emergencySymptoms": []
          }
        }
        """#
        let cat = try LabCatalogue(data: Data(richJSON.utf8))
        let localDB = try Database.inMemory()
        let svc = LabDrawService(localDB, catalogue: cat)
        let drawID = try svc.addDraw(LabDrawDraft(date: date("2026-10-01")))
        try svc.addResult(drawID: drawID, markerID: "free-t3", value: 2.0, unit: "pg/mL")
        try svc.addResult(drawID: drawID, markerID: "ferritin", value: 110, unit: "ng/mL")

        let malePlan = DrawPlanner(catalogue: cat, draws: svc, sex: .male)
        let ordered = try malePlan.order()

        let baseline = try XCTUnwrap(ordered.first { $0.panel.id == "baseline-male" })
        XCTAssertEqual(baseline.tests.first?.drawNote, "Draw 7-10 AM fasted")

        let reflex = try XCTUnwrap(ordered.first { $0.panel.id == "reflex-co-tests" })
        XCTAssertEqual(reflex.tests.map(\.markerID), ["reverse-t3"])
        XCTAssertTrue(reflex.reason?.contains("Free T3") ?? false)

        XCTAssertEqual(malePlan.upgrades().map(\.markerID), ["cortisol"])
        XCTAssertEqual(malePlan.checklist()?.loggingProtocol, ["Collection time"])
    }

    func testCoreBloodworkGuideFlagsNeverTestedAndDueCoreTestsAndProvidesWalkthroughSteps() throws {
        let coreJSON = #"""
        {
          "markers": [
            {"id": "hemoglobin", "name": "Hemoglobin", "units": [{"unit": "g/dL", "default": true}]},
            {"id": "wbc", "name": "WBC", "units": [{"unit": "x10^9/L", "default": true}]},
            {"id": "platelets", "name": "Platelets", "units": [{"unit": "x10^9/L", "default": true}]},
            {"id": "glucose", "name": "Glucose", "units": [{"unit": "mg/dL", "default": true}],
             "bands": [{"label": "Optimal", "kind": "optimal", "low": 72, "high": 85, "unit": "mg/dL"}],
             "retest": [{"text": "6-12m", "minMonths": 6, "maxMonths": 12, "after": "routine"}]},
            {"id": "apob", "name": "ApoB", "units": [{"unit": "mg/dL", "default": true}]},
            {"id": "lpa", "name": "Lp(a)", "units": [{"unit": "nmol/L", "default": true}],
             "retest": [{"text": "Once", "minMonths": 120, "after": "routine"}]},
            {"id": "ferritin", "name": "Ferritin", "units": [{"unit": "ng/mL", "default": true}],
             "bands": [{"label": "Optimal", "kind": "optimal", "low": 60, "high": 150, "unit": "ng/mL"}],
             "retest": [{"text": "8-12w", "minWeeks": 8, "maxWeeks": 12, "after": "abnormal"}]},
            {"id": "total-testosterone", "name": "Total Testosterone", "units": [{"unit": "ng/dL", "default": true}]},
            {"id": "progesterone", "name": "Progesterone", "sex": "female", "units": [{"unit": "ng/mL", "default": true}]}
          ],
          "panels": [
            {"id": "baseline-core", "name": "Core adult baseline", "markers": ["hemoglobin", "wbc", "platelets", "glucose", "apob", "ferritin"], "when": "first"},
            {"id": "baseline-male", "name": "Male hormone baseline", "markers": ["total-testosterone"], "when": "first", "tag": "male"},
            {"id": "baseline-female", "name": "Female hormone baseline", "markers": ["progesterone"], "when": "first", "tag": "female"}
          ]
        }
        """#
        let cat = try LabCatalogue(data: Data(coreJSON.utf8))
        let localDB = try Database.inMemory()
        let svc = LabDrawService(localDB, catalogue: cat)
        let d1 = try svc.addDraw(LabDrawDraft(date: date("2026-08-01")))
        try svc.addResult(drawID: d1, markerID: "hemoglobin", value: 15.2, unit: "g/dL")
        try svc.addResult(drawID: d1, markerID: "wbc", value: 5.5, unit: "x10^9/L")
        try svc.addResult(drawID: d1, markerID: "platelets", value: 240, unit: "x10^9/L")
        try svc.addResult(drawID: d1, markerID: "glucose", value: 80, unit: "mg/dL")
        try svc.addResult(drawID: d1, markerID: "ferritin", value: 25, unit: "ng/mL") // low -> due after 8 weeks (2026-09-26)
        try svc.addResult(drawID: d1, markerID: "lpa", value: 18, unit: "nmol/L") // once in a lifetime

        XCTAssertTrue(CoreBloodworkGuide.isCoreMarker("apob", catalogue: cat, sex: .male))
        XCTAssertTrue(CoreBloodworkGuide.isCoreMarker("lpa", catalogue: cat, sex: .male))
        XCTAssertTrue(CoreBloodworkGuide.isCoreMarker("total-testosterone", catalogue: cat, sex: .male))
        XCTAssertFalse(CoreBloodworkGuide.isCoreMarker("progesterone", catalogue: cat, sex: .male))

        let summary = try CoreBloodworkGuide.summarize(catalogue: cat, draws: svc, sex: .male, today: date("2026-11-22"))
        XCTAssertEqual(summary.steps.count, 4)
        XCTAssertTrue(summary.neverTested.map(\.id).contains("apob"))
        XCTAssertTrue(summary.neverTested.map(\.id).contains("total-testosterone"))
        XCTAssertFalse(summary.neverTested.map(\.id).contains("cbc"), "CBC was covered by hemoglobin/wbc/platelets")
        XCTAssertTrue(summary.retestDue.map(\.id).contains("ferritin"), "Low ferritin from 16 weeks ago is due for retest")
        XCTAssertFalse(summary.retestDue.map(\.id).contains("lpa"), "Lp(a) once tested never re-triggers routine retest")
    }
}
