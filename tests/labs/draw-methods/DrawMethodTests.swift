import XCTest
@testable import FitnessCore

final class DrawMethodTests: XCTestCase {
    private let json = #"""
    {"markers": [
     {"id": "estradiol", "name": "Estradiol", "units": [{"unit": "pg/mL", "default": true}],
      "specimens": [{"matrix": "Serum",
        "preferredAssay": "Ultrasensitive LC-MS/MS required for males, postmenopausal females, and fertility contexts; standard immunoassay generally adequate for cycling premenopausal females",
        "targetPopulation": "Adult males (TRT monitoring, gynecomastia); premenopausal females (fertility, cycle monitoring); perimenopausal and postmenopausal females",
        "assayPitfall": "Standard E2 immunoassays cross-react with estrone. Biotin can distort the result. Ultrasensitive LC-MS/MS is required for males."}]},
     {"id": "free-testosterone", "name": "Free Testosterone", "units": [{"unit": "pg/mL", "default": true}],
      "specimens": [{"matrix": "Serum", "preferredAssay": "Equilibrium Dialysis (ED) with Mass Spectrometry (gold standard)",
        "targetPopulation": "Adult males (hypogonadism evaluation, TRT monitoring); adult females (androgen excess, PCOS)",
        "assayPitfall": "Direct analog immunoassay is notoriously unreliable."}]},
     {"id": "acth", "name": "ACTH", "units": [{"unit": "pg/mL", "default": true}],
      "specimens": [{"matrix": "Plasma", "preferredAssay": "Chilled EDTA immunoassay", "targetPopulation": "Adult All",
        "assayPitfall": "Must be collected in a chilled EDTA tube, kept on ice, centrifuged within 30 minutes and plasma frozen."}]},
     {"id": "hs-crp", "name": "hs-CRP", "units": [{"unit": "mg/L", "default": true}],
      "specimens": [{"matrix": "Serum", "preferredAssay": "High-sensitivity immunoturbidimetric or nephelometric method",
        "targetPopulation": "Adult All", "assayPitfall": "Standard CRP cannot resolve values below about 5 mg/L."}]},
     {"id": "folate", "name": "Folate", "units": [{"unit": "ng/mL", "default": true}],
      "specimens": [
        {"matrix": "Serum", "preferredAssay": "Serum folate immunoassay", "targetPopulation": "Adult All", "assayPitfall": "Reflects recent intake."},
        {"matrix": "RBC", "preferredAssay": "RBC folate assay", "targetPopulation": "Adult All", "assayPitfall": "Reflects stores over 2 to 3 months."}]},
     {"id": "ferritin", "name": "Ferritin", "units": [{"unit": "ng/mL", "default": true}],
      "specimens": [{"matrix": "Serum", "preferredAssay": "Immunoassay (chemiluminescent immunoassay or ELISA)",
        "targetPopulation": "Adult All", "assayPitfall": "Acute phase reactant."}]},
     {"id": "prostate-note", "name": "Male only", "units": [],
      "specimens": [{"matrix": "Serum", "preferredAssay": "Immunoassay", "targetPopulation": "Adult Male", "assayPitfall": ""}]}
    ]}
    """#
    private var catalogue: LabCatalogue!
    private let man = LabAssayContext(sex: .male)
    private let cycling = LabAssayContext(sex: .female, reproductiveStatus: .premenopausal)

    override func setUpWithError() throws { catalogue = try LabCatalogue(data: Data(json.utf8)) }

    private func advice(_ id: String, _ context: LabAssayContext) -> [LabAssayAdvice] {
        LabAssayAdvisor.advice(for: catalogue.marker(id)!, context: context)
    }

    func testMaleEstradiolRequiresUltrasensitiveLCMSMS() throws {
        let first = try XCTUnwrap(advice("estradiol", man).first)

        XCTAssertEqual(first.level, .required)
        XCTAssertTrue(first.preferredAssay.contains("LC-MS/MS"))
        XCTAssertTrue(LabAssayAdvisor.isSpecialDraw(catalogue.marker("estradiol")!, context: man))
    }

    func testACyclingWomansEstradiolIsOrdinary() throws {
        XCTAssertEqual(advice("estradiol", cycling).first?.level, .standard)
        XCTAssertFalse(LabAssayAdvisor.isSpecialDraw(catalogue.marker("estradiol")!, context: cycling))
    }

    func testAPostmenopausalWomansEstradiolRequiresLCMSMSToo() {
        XCTAssertEqual(advice("estradiol", LabAssayContext(sex: .female, reproductiveStatus: .postmenopausal)).first?.level, .required)
    }

    func testFreeTestosteroneIsPreferredNotRequiredForBothSexes() {
        for context in [man, cycling] {
            let first = advice("free-testosterone", context).first
            XCTAssertEqual(first?.level, .preferred)
            XCTAssertTrue(first?.preferredAssay.contains("Equilibrium Dialysis") ?? false)
        }
    }

    func testACTHRequiresAChilledTube() {
        XCTAssertEqual(advice("acth", man).first?.level, .required)
        XCTAssertTrue(advice("acth", man).first?.assayPitfall.contains("on ice") ?? false)
    }

    func testHighSensitivityCRPAndRBCFolateAreSpecialAndRBCComesFirst() {
        XCTAssertTrue(LabAssayAdvisor.isSpecialDraw(catalogue.marker("hs-crp")!, context: man))
        XCTAssertEqual(advice("folate", man).map(\.matrix), ["RBC", "Serum"])
        XCTAssertEqual(advice("folate", man).map(\.level), [.preferred, .standard])
        XCTAssertFalse(LabAssayAdvisor.isSpecialDraw(catalogue.marker("ferritin")!, context: man))
    }

    func testMethodsWrittenForTheOtherSexAreHidden() {
        XCTAssertEqual(advice("prostate-note", man).count, 1)
        XCTAssertTrue(advice("prostate-note", cycling).isEmpty)
    }

    func testTRTAndBiotinAddNotesOnTheMethodsTheyBelongTo() throws {
        let context = LabAssayContext(sex: .male, onTRTOrHRT: true, usesBiotin: true)
        let notes = try XCTUnwrap(advice("estradiol", context).first).contextNotes

        XCTAssertTrue(notes.contains { $0.contains("TRT") }, "\(notes)")
        XCTAssertTrue(notes.contains { $0.lowercased().contains("biotin") }, "\(notes)")
        XCTAssertTrue(try XCTUnwrap(advice("estradiol", man).first).contextNotes.isEmpty)
    }

    func testTheDrawPlannerCarriesTheMethodOnEachTest() throws {
        let db = try Database.inMemory()
        let planner = DrawPlanner(catalogue: catalogue, draws: LabDrawService(db, catalogue: catalogue), sex: .male, assayContext: man)

        let test = try XCTUnwrap(planner.tests(for: ["estradiol", "ferritin"]).first { $0.markerID == "estradiol" })

        XCTAssertEqual(test.assay.first?.level, .required)
        XCTAssertTrue(test.assay.first?.preferredAssay.contains("LC-MS/MS") ?? false)
    }

    func testEveryRealMarkerThatHasMethodsKeepsAllOfThem() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("output/labs-catalogue.json")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("output/labs-catalogue.json is not built") }
        let real = try LabCatalogue(data: Data(contentsOf: url))
        let estradiol = try XCTUnwrap(real.marker("estradiol"))

        XCTAssertEqual(LabAssayAdvisor.advice(for: estradiol, context: man).first?.level, .required)
        XCTAssertEqual(LabAssayAdvisor.advice(for: try XCTUnwrap(real.marker("acth")), context: man).first?.level, .required)
        XCTAssertGreaterThan(real.markers.filter { !$0.specimens.isEmpty }.count, 100)
        for id in ["estradiol", "free-testosterone", "acth", "hs-crp", "rbc-magnesium"] {
            XCTAssertTrue(LabAssayAdvisor.isSpecialDraw(try XCTUnwrap(real.marker(id)), context: man), id)
        }
        XCTAssertFalse(LabAssayAdvisor.isSpecialDraw(try XCTUnwrap(real.marker("ferritin")), context: man))
        let special = real.markers.filter { LabAssayAdvisor.isSpecialDraw($0, context: man) }.map(\.id)
        XCTAssertLessThan(special.count, 40, "a flag on everything flags nothing: \(special)")
    }
}
