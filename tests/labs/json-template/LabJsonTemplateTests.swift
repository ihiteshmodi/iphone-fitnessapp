import XCTest
@testable import FitnessCore

final class LabJsonTemplateTests: XCTestCase {
    func testExportTemplateAndIdempotentImportCoversPrepNumericLodPairedQualitativeAndGenetics() throws {
        let db = try Database.inMemory()
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let catalogueData = try Data(contentsOf: root.appendingPathComponent("output/labs-catalogue.json"))
        let catalogue = try LabCatalogue(data: catalogueData)
        let service = LabJsonTemplateService(db: db, catalogue: catalogue)

        let templateData = try service.exportTemplateJSON(includeExistingDraws: false)
        let templateObj = try XCTUnwrap(try JSONSerialization.jsonObject(with: templateData) as? [String: Any])
        XCTAssertNotNil(templateObj["instructions_for_ai"])
        let markerGuide = try XCTUnwrap(templateObj["marker_guide"] as? [[String: Any]])
        XCTAssertGreaterThan(markerGuide.count, 50)
        let geneGuide = try XCTUnwrap(templateObj["gene_guide"] as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(geneGuide.count, 20)

        let mthfr = try XCTUnwrap(catalogue.gene("mthfr"))
        let mthfrVariant = try XCTUnwrap(mthfr.genotypes?.first?.genotype)

        let filledPayload = """
        {
          "schema_version": 1,
          "draws": [
            {
              "draw_date": "2026-11-20",
              "draw_time": "08:15",
              "lab": "Thyrocare",
              "fasted_hours": 12.5,
              "trained_72h": false,
              "alcohol_5d": false,
              "biotin_stopped": true,
              "iron_stopped": true,
              "ill_recently": false,
              "poor_sleep": false,
              "acute_stress": false,
              "recent_vaccine_or_surgery": false,
              "meds_noted": "None",
              "note": "AI imported panel",
              "results": [
                {
                  "marker_id": "apob",
                  "value": 74.0,
                  "unit": "mg/dL",
                  "lab_low": 40.0,
                  "lab_high": 100.0
                },
                {
                  "marker_id": "hscrp",
                  "value": 0.2,
                  "value_operator": "<",
                  "unit": "mg/L"
                },
                {
                  "marker_id": "blood-pressure",
                  "value": 116.0,
                  "secondary_value": 74.0,
                  "unit": "mmHg"
                }
              ]
            }
          ],
          "genotypes": [
            {
              "gene_id": "mthfr",
              "genotype": "\(mthfrVariant)",
              "custom_genotype": "C677T homozygous",
              "entered_on": "2026-11-20",
              "lab": "MapMyGenome",
              "note": "Whole exome"
            }
          ],
          "custom_genes": [
            {
              "id": "comt",
              "name": "COMT",
              "variant": "rs4680",
              "genotype": "Met/Met",
              "entered_on": "2026-11-20",
              "lab": "MapMyGenome",
              "note": "Catecholamine clearance"
            }
          ]
        }
        """

        let firstSummary = try service.importFilledJSON(Data(filledPayload.utf8))
        XCTAssertEqual(firstSummary.drawsCreated, 1)
        XCTAssertEqual(firstSummary.resultsImported, 3)
        XCTAssertEqual(firstSummary.genotypesImported, 1)
        XCTAssertEqual(firstSummary.customGenesImported, 1)

        // Importing a second time with an updated ApoB value updates in place without duplicating draws or results!
        let updatedPayload = filledPayload.replacingOccurrences(of: "\"value\": 74.0", with: "\"value\": 71.5")
        let secondSummary = try service.importFilledJSON(Data(updatedPayload.utf8))
        XCTAssertEqual(secondSummary.drawsCreated, 0)
        XCTAssertEqual(secondSummary.drawsUpdated, 1)

        let draws = LabDrawService(db, catalogue: catalogue)
        let allDraws = try draws.draws()
        XCTAssertEqual(allDraws.count, 1)
        let results = try draws.results(inDraw: allDraws[0].id).filter { !$0.isCalculated }
        XCTAssertEqual(results.count, 3)
        XCTAssertEqual(try XCTUnwrap(results.first(where: { $0.markerID == "apob" })?.value), 71.5, accuracy: 1e-6)
        XCTAssertEqual(results.first(where: { $0.markerID == "hs-crp" })?.valueOperator, .belowLimit)
        XCTAssertEqual(results.first(where: { $0.markerID == "blood-pressure" })?.secondaryValue, 74.0)
    }

    func testBlankTemplateExportsEveryMarkerWithIncludedFalseNullValuesAndFirstAttemptImportIntoChosenProfile() throws {
        let db = try Database.inMemory()
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let catalogueData = try Data(contentsOf: root.appendingPathComponent("output/labs-catalogue.json"))
        let catalogue = try LabCatalogue(data: catalogueData)
        XCTAssertGreaterThanOrEqual(catalogue.markers.count, 193)

        let profiles = LabProfileService(db)
        let hitesh = try profiles.activeProfile()
        XCTAssertEqual(hitesh.name, "Hitesh")

        // Add 1 draw on Hitesh's profile
        let draws = LabDrawService(db, catalogue: catalogue)
        let hiteshDraw = try draws.addDraw(LabDrawDraft(date: ISODate("2026-11-01")!, lab: "HiteshLab"))
        _ = try draws.addResult(drawID: hiteshDraw, markerID: "apob", value: 68.0, unit: "mg/dL")

        // Create second profile ("Wife")
        let wife = try profiles.createProfile(name: "Wife", sex: .female, birthDate: ISODate("1995-04-12"))

        let service = LabJsonTemplateService(db: db, catalogue: catalogue)
        let templateData = try service.exportTemplateJSON(includeExistingDraws: false)
        let templateObj = try XCTUnwrap(try JSONSerialization.jsonObject(with: templateData) as? [String: Any])
        let templateDraws = try XCTUnwrap(templateObj["draws"] as? [[String: Any]])
        let templateResults = try XCTUnwrap(templateDraws.first?["results"] as? [[String: Any]])

        // Must include every catalogue marker with marker_id, name, unit, description, included=false, value=NSNull!
        XCTAssertEqual(templateResults.count, catalogue.markers.count)
        let apobRow = try XCTUnwrap(templateResults.first(where: { ($0["marker_id"] as? String) == "apob" }))
        XCTAssertEqual(apobRow["included"] as? Bool, false)
        XCTAssertTrue(apobRow["value"] is NSNull)
        XCTAssertNotNil(apobRow["name"] as? String)
        XCTAssertNotNil(apobRow["description"] as? String)
        XCTAssertEqual(apobRow["unit"] as? String, "mg/dL")

        // Simulate an LLM filling out the template wrapped in markdown fences with trailing commas,
        // string numbers ("<0.3"), case-variant units ("mg/dl"), and leaving remaining markers included:false, value:null
        let aiFilled = """
        ```json
        {
          "schema_version": 1,
          "draws": [
            {
              "draw_date": "2026-11-28",
              "lab": "Orange Health",
              "results": [
                { "marker_id": "apob", "name": "ApoB", "unit": "mg/dl", "included": true, "value": 81.0 },
                { "marker_id": "hs-crp", "name": "hs-CRP", "unit": "mg/L", "included": false, "value": "<0.3" },
                { "marker_id": "ferritin", "name": "Ferritin", "unit": "ng/mL", "included": false, "value": null },
              ]
            }
          ]
        }
        ```
        """

        let summary = try service.importFilledJSON(Data(aiFilled.utf8), intoProfileID: wife.id)
        XCTAssertEqual(summary.drawsCreated, 1)
        XCTAssertEqual(summary.resultsImported, 2, "apob + hs-crp imported, null ferritin skipped")

        // Hitesh's profile still has only Hitesh's draw (68.0 mg/dL), untouched!
        XCTAssertEqual(try draws.draws().count, 1)
        XCTAssertEqual(try draws.draws().first?.draft.lab, "HiteshLab")

        // Switching active profile to Wife shows Wife's draw (81.0 mg/dL & <0.3 mg/L) and Female sex/birthDate!
        try profiles.setActiveProfile(wife.id)
        XCTAssertEqual(try LabSettings(db).load().sex, .female)
        XCTAssertEqual(try LabSettings(db).load().birthDate, ISODate("1995-04-12"))
        let wifeDraws = try draws.draws()
        XCTAssertEqual(wifeDraws.count, 1)
        XCTAssertEqual(wifeDraws.first?.draft.lab, "Orange Health")
        let wifeResults = try draws.results(inDraw: wifeDraws[0].id).filter { !$0.isCalculated }
        XCTAssertEqual(wifeResults.count, 2)
        XCTAssertEqual(wifeResults.first(where: { $0.markerID == "hs-crp" })?.valueOperator, .belowLimit)
    }
}
