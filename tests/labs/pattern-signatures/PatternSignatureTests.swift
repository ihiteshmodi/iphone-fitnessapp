import XCTest
@testable import FitnessCore

final class PatternSignatureTests: XCTestCase {
    private static func marker(_ id: String, _ unit: String, bands: String = "[]") -> String {
        #"{"id": "\#(id)", "name": "\#(id)", "units": [{"unit": "\#(unit)", "default": true}], "bands": \#(bands)}"#
    }

    private static func engine(_ slug: String, _ patternID: String, phenotypes: String = "[]") -> String {
        #"""
        {"id": "\#(slug)", "name": "\#(slug)", "computable": false, "engine": {
          "patternID": "\#(patternID)", "slug": "\#(slug)", "section": "", "markersRequired": [], "cofactorMarkers": [],
          "nonBloodInputs": [], "calculatedRatios": [],
          "primarySignature": {"operator": "AND", "minMatches": null, "conditions": []},
          "phenotypes": \#(phenotypes), "progressionStaging": [], "differentialLookAlikes": [], "upstreamCauses": [],
          "confoundingMedications": [],
          "interventions": {"tier1Foundations": [], "tier2Nutrition": [], "tier3Supplements": [], "tier4Peptides": [], "whatNotToDo": []},
          "escalation": {"urgentSameDay": [], "routineSoon": [], "specialists": []}}}
        """#
    }

    private lazy var catalogue: LabCatalogue = {
        let ferritinBands = #"[{"label":"Lab","kind":"lab","low":30,"high":400,"unit":"ng/mL"},{"label":"Optimal","kind":"optimal","low":60,"high":140,"unit":"ng/mL"}]"#
        let tsatBands = #"[{"label":"Lab","kind":"lab","low":15,"high":50,"unit":"%"},{"label":"Optimal","kind":"optimal","low":25,"high":45,"unit":"%"}]"#
        let dheaStratum = #"""
        "strata": [{"population": "Male", "sex": "male", "unit": "ug/dL", "standardLow": 30, "standardHigh": 640, "bands": []}]
        """#
        let glucoseBands = #"[{"label":"Lab","kind":"lab","low":65,"high":99,"unit":"mg/dL"},{"label":"Optimal","kind":"optimal","low":75,"high":90,"unit":"mg/dL"}]"#
        let markers = [
            Self.marker("tsh", "mIU/L"), Self.marker("free-t4", "ng/dL"), Self.marker("free-t3", "pg/mL"),
            Self.marker("reverse-t3", "ng/dL"), Self.marker("cortisol", "ug/dL"),
            #"{"id": "dhea-s", "name": "DHEA-S", "units": [{"unit": "ug/dL", "default": true}], \#(dheaStratum)}"#,
            Self.marker("salivary-cortisol", ""), Self.marker("hs-crp", "mg/L"),
            Self.marker("ferritin", "ng/mL", bands: ferritinBands), Self.marker("tsat", "%", bands: tsatBands),
            Self.marker("glucose", "mg/dL", bands: glucoseBands), Self.marker("hba1c", "%"), Self.marker("alt", "U/L"),
            Self.marker("fasting-insulin", "uIU/mL"), Self.marker("apob", "mg/dL"), Self.marker("lp-a", "nmol/L"),
            Self.marker("blood-pressure", "mmHg"), Self.marker("cac-score", "AU"),
        ].joined(separator: ",")
        let phenotypes = #"""
        [{"name": "Nutrient-Deficient", "rules": [{"target": "ferritin", "condition": "< 70 ng/mL", "scaleFactor": 1}], "interpretation": ""}]
        """#
        let patterns = [
            Self.engine("thyroid-conversion", "02.14.01", phenotypes: phenotypes),
            Self.engine("hpa-axis-dysregulation", "02.14.02"), Self.engine("inflammation-cascade", "02.14.03"),
            Self.engine("iron-and-inflammation", "02.14.04"), Self.engine("metabolic-dysfunction-cluster", "02.14.05"),
            Self.engine("your-heart-risk-putting-the-markers-together", "02.15.01"),
        ].joined(separator: ",")
        return try! LabCatalogue(data: Data(#"{"markers": [\#(markers)], "patterns": [\#(patterns)]}"#.utf8))
    }()

    private let today = date("2026-11-20")

    private struct Entry { let id: String; let value: Double; let unit: String; var text: String? = nil; var second: Double? = nil }

    private func result(_ n: Int, _ e: Entry, on day: ISODate? = nil) -> LabResult {
        LabResult(id: n, drawID: n, date: day ?? today, markerID: e.id, value: e.value, textValue: e.text, secondaryValue: e.second,
                  unit: e.unit, defaultValue: e.value, defaultUnit: e.unit)
    }

    private func fired(_ entries: [Entry], earlier: [Entry] = [], earlierDaysAgo: Int = 28,
                       prefs: LabPreferences = LabPreferences(sex: .male, isSexConfirmed: true)) -> Set<String> {
        var latest: [String: LabResult] = [:]
        for (i, e) in entries.enumerated() { latest[e.id] = result(i + 1, e) }
        var history: [String: [LabResult]] = [:]
        for e in entries { history[e.id] = [latest[e.id]!] }
        for (i, e) in earlier.enumerated() {
            history[e.id, default: []].append(result(100 + i, e, on: today.adding(days: -earlierDaysAgo)))
        }
        let matches = LabPatternEvaluator.evaluateLatest(resultsByMarker: latest, drawsByID: [:], fallbackDate: today,
                                                         catalogue: catalogue, preferences: prefs, history: history)
        return Set(matches.map(\.id))
    }

    private func thyroid(_ tsh: Double, _ ft4: Double, _ ft3: Double, _ rt3: Double) -> [Entry] {
        [Entry(id: "tsh", value: tsh, unit: "mIU/L"), Entry(id: "free-t4", value: ft4, unit: "ng/dL"),
         Entry(id: "free-t3", value: ft3, unit: "pg/mL"), Entry(id: "reverse-t3", value: rt3, unit: "ng/dL")]
    }

    func testThyroidConversionNeedsAllFiveNumbers() {
        let rows: [(Double, Double, Double, Double, Bool)] = [
            (1.8, 1.2, 2.8, 19, true), (1.8, 1.2, 3.1, 19, false), (1.8, 1.2, 2.9, 18, false), (3.0, 1.2, 2.8, 19, false), (1.8, 1.2, 2.0, 14, false)]
        for (tsh, ft4, ft3, rt3, expected) in rows {
            XCTAssertEqual(fired(thyroid(tsh, ft4, ft3, rt3)).contains("thyroid-conversion"), expected, "\(tsh) \(ft4) \(ft3) \(rt3)")
        }
    }

    func testHPAAxisMatchesOneOfItsFourSignatures() {
        let flat = "Flattened", reversed = "Reversed"
        let rows: [(Double, Double, String?, Bool)] = [
            (21, 300, nil, true), (22, 40, nil, true), (19, 300, nil, false), (8, 35, flat, true), (8, 35, nil, false), (12, 300, reversed, true)]
        for (cortisol, dhea, diurnal, expected) in rows {
            var entries = [Entry(id: "cortisol", value: cortisol, unit: "ug/dL"), Entry(id: "dhea-s", value: dhea, unit: "ug/dL")]
            if let diurnal { entries.append(Entry(id: "salivary-cortisol", value: 0, unit: "", text: diurnal)) }
            XCTAssertEqual(fired(entries).contains("hpa-axis-dysregulation"), expected, "cortisol \(cortisol) dhea \(dhea) \(diurnal ?? "-")")
        }
    }

    func testInflammationCascadeNeedsSustainedCRPHighNormalFerritinAndNormalTSAT() {
        let rows: [(Double, Double?, Double, Double, Bool)] = [
            (2.0, 1.8, 180, 30, true), (2.0, nil, 180, 30, false), (2.0, 1.8, 100, 30, false), (2.0, 1.8, 180, 55, false), (0.8, 1.8, 180, 30, false)]
        for (crp, prior, ferritin, tsat, expected) in rows {
            let now = [Entry(id: "hs-crp", value: crp, unit: "mg/L"), Entry(id: "ferritin", value: ferritin, unit: "ng/mL"),
                       Entry(id: "tsat", value: tsat, unit: "%")]
            let before = prior.map { [Entry(id: "hs-crp", value: $0, unit: "mg/L")] } ?? []
            XCTAssertEqual(fired(now, earlier: before).contains("inflammation-cascade"), expected, "crp \(crp) prior \(String(describing: prior)) ferritin \(ferritin) tsat \(tsat)")
        }
    }

    func testSustainedMeansTheVaultsTwoToFourWeeksApart() {
        let now = [Entry(id: "hs-crp", value: 2.0, unit: "mg/L"), Entry(id: "ferritin", value: 180, unit: "ng/mL"), Entry(id: "tsat", value: 30, unit: "%")]
        let before = [Entry(id: "hs-crp", value: 1.8, unit: "mg/L")]

        XCTAssertTrue(fired(now, earlier: before, earlierDaysAgo: 14).contains("inflammation-cascade"))
        XCTAssertTrue(fired(now, earlier: before, earlierDaysAgo: 28).contains("inflammation-cascade"))
        XCTAssertFalse(fired(now, earlier: before, earlierDaysAgo: 10).contains("inflammation-cascade"))
        XCTAssertFalse(fired(now, earlier: before, earlierDaysAgo: 56).contains("inflammation-cascade"))
    }

    func testIronAndInflammationNeedsLowOrElevatedFerritin() {
        let man = LabPreferences(sex: .male, isSexConfirmed: true)
        let athlete = LabPreferences(sex: .male, isSexConfirmed: true, isEnduranceAthlete: true)
        let woman = LabPreferences(sex: .female, isSexConfirmed: true)
        let rows: [(Double, LabPreferences, Bool)] = [(28, man, true), (40, man, false), (40, athlete, true), (210, man, true), (190, man, false), (160, woman, true)]
        for (ferritin, prefs, expected) in rows {
            XCTAssertEqual(fired([Entry(id: "ferritin", value: ferritin, unit: "ng/mL")], prefs: prefs).contains("iron-and-inflammation"), expected,
                           "ferritin \(ferritin) \(prefs.sex) athlete \(prefs.isEnduranceAthlete)")
        }
    }

    func testMetabolicClusterNeedsTwoOfFiveCriteria() {
        func e(_ id: String, _ v: Double, _ u: String) -> Entry { Entry(id: id, value: v, unit: u) }
        let rows: [([Entry], Bool)] = [
            ([e("glucose", 96, "mg/dL"), e("hba1c", 5.5, "%")], true),
            ([e("glucose", 96, "mg/dL")], false),
            ([e("glucose", 90, "mg/dL"), e("fasting-insulin", 8, "uIU/mL"), e("alt", 26, "U/L")], true),
            ([e("glucose", 92, "mg/dL"), e("hba1c", 5.3, "%")], false),
        ]
        for (entries, expected) in rows {
            XCTAssertEqual(fired(entries).contains("metabolic-dysfunction-cluster"), expected, "\(entries.map { "\($0.id) \($0.value)" })")
        }
    }

    func testHeartRiskNeedsAtLeastOneRisk() {
        let heart = "your-heart-risk-putting-the-markers-together"
        let rows: [([Entry], Bool, Bool)] = [
            ([Entry(id: "apob", value: 100, unit: "mg/dL")], false, true),
            ([Entry(id: "apob", value: 95, unit: "mg/dL")], false, false),
            ([Entry(id: "lp-a", value: 125, unit: "nmol/L")], false, true),
            ([Entry(id: "lp-a", value: 120, unit: "nmol/L")], false, false),
            ([Entry(id: "lp-a", value: 50, unit: "mg/dL")], false, true),
            ([Entry(id: "hs-crp", value: 1.0, unit: "mg/L")], false, true),
            ([Entry(id: "blood-pressure", value: 124, unit: "mmHg", second: 76)], false, true),
            ([Entry(id: "apob", value: 90, unit: "mg/dL")], true, true),
            ([Entry(id: "cac-score", value: 1, unit: "AU")], false, true),
            ([Entry(id: "apob", value: 90, unit: "mg/dL"), Entry(id: "hs-crp", value: 0.5, unit: "mg/L")], false, false),
        ]
        for (entries, smoker, expected) in rows {
            let prefs = LabPreferences(sex: .male, isSexConfirmed: true, isSmoker: smoker)
            XCTAssertEqual(fired(entries, prefs: prefs).contains(heart), expected, "\(entries.map { "\($0.id) \($0.value)" }) smoker \(smoker)")
        }
    }

    func testAPhenotypeAloneNeverRaisesThePattern() {
        let entries = thyroid(3.2, 1.2, 1.5, 20) + [Entry(id: "ferritin", value: 60, unit: "ng/mL")]
        XCTAssertFalse(fired(entries).contains("thyroid-conversion"))
    }

    func testAFiredPatternStillListsItsMatchingPhenotypes() {
        var latest: [String: LabResult] = [:]
        for (i, e) in (thyroid(1.8, 1.2, 2.8, 19) + [Entry(id: "ferritin", value: 60, unit: "ng/mL")]).enumerated() { latest[e.id] = result(i + 1, e) }
        let match = LabPatternEvaluator.evaluateLatest(resultsByMarker: latest, drawsByID: [:], fallbackDate: today, catalogue: catalogue,
                                                       preferences: LabPreferences(sex: .male), history: [:]).first { $0.id == "thyroid-conversion" }
        XCTAssertEqual(match?.matchedPhenotypes.map(\.name), ["Nutrient-Deficient"])
    }

    func testEveryNumberTheRulesCiteIsInTheVaultsSignatureText() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("output/labs-catalogue.json")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("output/labs-catalogue.json is not built") }
        let real = try LabCatalogue(data: Data(contentsOf: url))
        let engines = real.patterns.compactMap(\.engine)
        XCTAssertEqual(Set(engines.map(\.slug)), Set(LabPatternSignatureRules.citedNumbers.keys))
        for engine in engines {
            let text = engine.primarySignature.conditions.map(\.state).joined(separator: " ")
            for number in LabPatternSignatureRules.citedNumbers[engine.slug] ?? [] {
                XCTAssertTrue(text.contains(number), "\(engine.slug): \(number) is not in the vault's signature text")
            }
        }
    }
}
