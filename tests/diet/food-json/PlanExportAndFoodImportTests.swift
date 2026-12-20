import XCTest
@testable import FitnessCore

/// Scenarios from plan-export-and-food-import.feature.
final class PlanExportAndFoodImportTests: XCTestCase {
    private var db: Database!
    private var library: FoodLibrary!
    private var service: FoodDietJsonService!
    private let day = ISODate("2026-11-30")!
    private var whey = 0, oats = 0, shake = 0, banana = 0

    override func setUpWithError() throws {
        db = try Database.inMemory()
        library = FoodLibrary(db)
        service = FoodDietJsonService(db)
        whey = try library.add(FoodDraft(name: "Whey Isolate", kind: .supplement, unit: "g", baseQuantity: 100, protein: 82, carbs: 6, fat: 2,
                                         price: 2800, packSize: 1000, nutrients: [.leucine: 9.2, .vitaminD3: 400]))
        oats = try library.add(FoodDraft(name: "Rolled Oats", unit: "g", baseQuantity: 100, protein: 13, carbs: 68, fat: 7, fiber: 10))
        shake = try library.add(FoodDraft(name: "Morning Shake", kind: .recipe, unit: "serving", baseQuantity: 1, recipeMakes: 1))
        try library.setIngredients(of: shake, [RecipeLine(foodID: whey, quantity: 35), RecipeLine(foodID: oats, quantity: 60)])
        banana = try library.add(FoodDraft(name: "Banana", unit: "g", baseQuantity: 100, carbs: 23))
        try db.execute("INSERT INTO diet_plans (effective_from) VALUES ('2026-11-01')")
        try db.execute("INSERT INTO diet_plan_items (plan_from, meal, position, food_id, quantity) VALUES ('2026-11-01', 'Morning', 1, ?, 1)", [.int(Int64(shake))])
        try db.execute("INSERT INTO diet_plan_items (plan_from, meal, position, food_id, quantity) VALUES ('2026-11-01', 'Evening', 2, ?, 35)", [.int(Int64(whey))])
    }

    private func object(_ data: Data) throws -> [String: Any] { try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]) }

    func testThePlanExportHoldsOnlyThatPlansFoodsWithAllTheirNutritionAndExactQuantities() throws {
        let json = try object(try service.exportPlanJSON(.active(on: day), exportedOn: day))

        let foods = try XCTUnwrap(json["foods"] as? [[String: Any]])
        XCTAssertEqual(Set(foods.compactMap { $0["name"] as? String }), ["Morning Shake", "Whey Isolate", "Rolled Oats"])
        let wheyJson = try XCTUnwrap(foods.first { ($0["name"] as? String) == "Whey Isolate" })
        for key in ["amino_acids", "vitamins", "minerals", "compounds", "fatty_acids_and_other", "nutrients", "glycemic_load_per_base_qty", "cost_per_base_qty"] {
            XCTAssertNotNil(wheyJson[key], key)
        }
        XCTAssertEqual((wheyJson["amino_acids"] as? [String: Any])?["leucine"] as? Double, 9.2)
        let plan = try XCTUnwrap(json["active_diet_plan"] as? [String: Any])
        let items = try XCTUnwrap(plan["items"] as? [[String: Any]])
        let wheyItem = try XCTUnwrap(items.first { ($0["food_name"] as? String) == "Whey Isolate" })
        XCTAssertEqual(wheyItem["quantity"] as? Double, 35)
        XCTAssertEqual(wheyItem["unit"] as? String, "g")
        XCTAssertEqual(wheyItem["grams"] as? Double, 35)
        XCTAssertNil(json["saved_diets"])
    }

    func testASavedDietExportsTheSameWay() throws {
        try db.execute("INSERT INTO saved_diets (name, saved_on) VALUES ('Cut v2', '2026-11-20')")
        let dietID = db.lastInsertRowID
        try db.execute("INSERT INTO saved_diet_items (diet_id, meal, position, food_id, quantity) VALUES (?, 'Snack', 1, ?, 150)", [.int(Int64(dietID)), .int(Int64(banana))])

        let json = try object(try service.exportPlanJSON(.saved(id: dietID), exportedOn: day))

        XCTAssertEqual((json["foods"] as? [[String: Any]])?.compactMap { $0["name"] as? String }, ["Banana"])
        let saved = try XCTUnwrap((json["saved_diets"] as? [[String: Any]])?.first)
        XCTAssertEqual(saved["name"] as? String, "Cut v2")
        XCTAssertEqual((saved["items"] as? [[String: Any]])?.first?["quantity"] as? Double, 150)
        XCTAssertNil(json["active_diet_plan"])
    }

    func testAnExportedPlanImportsIntoAnotherDatabaseWithItsRecipeIngredients() throws {
        let data = try service.exportPlanJSON(.active(on: day), exportedOn: day)
        let other = try Database.inMemory()

        let result = try FoodDietJsonService(other).importJSON(data, applyActiveDietPlanFrom: day)

        XCTAssertEqual(result.foodsCreated, 3)
        XCTAssertTrue(result.activePlanApplied)
        XCTAssertEqual(try FoodLibrary(other).foods().count, 3)
    }

    private let banana2 = #"{"name": "Banana", "kind": "food", "unit": "g", "base_qty": 100, "carbs": 25}"#

    func testASingleFoodObjectImportsWithoutTouchingTheOtherFoods() throws {
        let before = try library.foods().count
        let single = #"{"name": "Greek Yogurt", "kind": "food", "unit": "g", "base_qty": 100, "protein": 10}"#

        let result = try service.importJSON(Data(single.utf8))

        XCTAssertEqual(result.foodsCreated, 1)
        XCTAssertEqual(try library.foods().count, before + 1)
        XCTAssertEqual(try library.foods().first { $0.draft.name == "Whey Isolate" }?.draft.protein, 82)
    }

    func testAOneElementArrayImportsTheSameWay() throws {
        let result = try service.importJSON(Data("[\(banana2.replacingOccurrences(of: "Banana", with: "Mango"))]".utf8))

        XCTAssertEqual(result.foodsCreated, 1)
        XCTAssertNotNil(try library.foods().first { $0.draft.name == "Mango" })
    }

    func testThePreviewSplitsNewNamesFromExistingOnesIgnoringCase() throws {
        let payload = #"{"foods": [{"name": "banana", "unit": "g"}, {"name": "Papaya", "unit": "g"}]}"#

        let preview = try service.previewFoodImport(Data(payload.utf8))

        XCTAssertEqual(preview.newNames, ["Papaya"])
        XCTAssertEqual(preview.conflictNames, ["banana"])
    }

    func testKeepingCurrentLeavesAnExistingFoodAloneWhileOverrideReplacesIt() throws {
        let data = Data(banana2.utf8)

        let kept = try service.importJSON(data, keepingCurrent: ["banana"])
        XCTAssertEqual(try library.foods().first { $0.draft.name == "Banana" }?.draft.carbs, 23)
        XCTAssertEqual(kept.foodsUpdated, 0)

        let replaced = try service.importJSON(data)
        XCTAssertEqual(try library.foods().first { $0.draft.name == "Banana" }?.draft.carbs, 25)
        XCTAssertEqual(replaced.foodsUpdated, 1)
    }

    // MARK: Blank food template

    private func templateObject() throws -> [String: Any] { try object(try service.exportFoodTemplateJSON()) }

    private func templateFood(_ template: [String: Any]) throws -> [String: Any] {
        try XCTUnwrap((template["foods"] as? [[String: Any]])?.first)
    }

    func testTheBlankTemplateHasOneFoodWithEveryFieldAndAHelpBlockNamingTheRequiredOnes() throws {
        let template = try templateObject()

        let food = try templateFood(template)
        for key in ["name", "kind", "unit", "base_qty", "estimate_grams", "label_calories", "protein", "carbs", "fat", "fiber", "sat_fat", "sodium",
                    "glycemic_index", "glycemic_load_per_base_qty", "price", "pack_size", "pieces_per_pack", "piece_weight", "recipe_makes",
                    "omega3_form", "notes", "amino_acids", "fatty_acids_and_other", "vitamins", "minerals", "compounds", "recipe_ingredients",
                    "calories_per_base_qty", "cost_per_base_qty"] {
            XCTAssertNotNil(food[key], key)
        }
        XCTAssertEqual((template["foods"] as? [Any])?.count, 1)
        let help = try XCTUnwrap(template["_help"] as? [String: Any])
        XCTAssertEqual(help["required"] as? [String], ["name", "unit"])
        let fields = try XCTUnwrap(help["fields"] as? [String: String])
        XCTAssertTrue(try XCTUnwrap(fields["base_qty"]).contains("100"))
        XCTAssertTrue(try XCTUnwrap(fields["glycemic_load_per_base_qty"]).contains("ignored on import"))
    }

    func testEveryFieldOfAnExportedFoodAndEveryNutrientIsInTheTemplate() throws {
        var everything: [Nutrient: Double] = [:]
        for nutrient in Nutrient.allCases { everything[nutrient] = 1 }
        _ = try library.add(FoodDraft(name: "Everything", kind: .supplement, labelCalories: 100, price: 10, packSize: 100, piecesPerPack: 10,
                                      pieceWeight: 1, estimateGrams: 5, nutrients: everything, omega3Form: .algae, glycemicIndex: 50))
        let exported = try object(try service.exportJSON(on: day))
        let exportedFood = try XCTUnwrap((exported["foods"] as? [[String: Any]])?.first { ($0["name"] as? String) == "Everything" })

        let food = try templateFood(try templateObject())

        let expectedKeys = Set(exportedFood.keys).subtracting(["nutrients"]).union(["recipe_ingredients"])
        XCTAssertEqual(Set(food.keys), expectedKeys)
        var listed = Set<String>()
        for section in ["amino_acids", "fatty_acids_and_other", "vitamins", "minerals", "compounds"] {
            let inTemplate = keys(of: food[section])
            XCTAssertEqual(inTemplate, keys(of: exportedFood[section]), section)
            listed.formUnion(inTemplate)
        }
        XCTAssertEqual(listed, Set(Nutrient.allCases.map { $0.rawValue }))
    }

    private func keys(of section: Any?) -> Set<String> {
        guard let dictionary = section as? [String: Any] else { return [] }
        return Set(dictionary.keys)
    }

    func testAFilledInTemplateCreatesTheFoodAndNothingElse() throws {
        var template = try templateObject()
        var food = try templateFood(template)
        food["name"] = "Sample Lentils"
        food["protein"] = 9
        template["foods"] = [food]
        let before = try library.foods().count

        let result = try service.importJSON(try JSONSerialization.data(withJSONObject: template))

        XCTAssertEqual(result.foodsCreated, 1)
        XCTAssertEqual(try library.foods().count, before + 1)
        let lentils = try XCTUnwrap(try library.foods().first { $0.draft.name == "Sample Lentils" })
        XCTAssertEqual(lentils.draft.protein, 9)
        XCTAssertEqual(lentils.draft.unit, "g")
        XCTAssertEqual(lentils.draft.baseQuantity, 100)
    }

    func testTheUnchangedTemplateIsRefusedBecauseTheNameIsMissing() throws {
        let before = try library.foods().count

        XCTAssertThrowsError(try service.importJSON(try service.exportFoodTemplateJSON())) {
            XCTAssertEqual($0 as? ValidationError, ValidationError("Food 1 is missing the required field \"name\""))
        }
        XCTAssertEqual(try library.foods().count, before)
    }

    func testAFoodWithoutARequiredFieldIsRefusedWithTheFieldNameAndNothingIsAdded() throws {
        let before = try library.foods().count
        let cases: [(String, String)] = [
            (#"{"foods": [{"name": "Papaya", "unit": "g"}, {"unit": "g"}]}"#, "Food 2 is missing the required field \"name\""),
            (#"{"foods": [{"name": "Papaya", "unit": "g"}, {"name": "Mango"}]}"#, "Food 2 is missing the required field \"unit\""),
            (#"{"foods": [{"name": "Mango", "unit": "  "}]}"#, "Food 1 is missing the required field \"unit\""),
        ]
        for (json, message) in cases {
            XCTAssertThrowsError(try service.importJSON(Data(json.utf8)), json) { XCTAssertEqual($0 as? ValidationError, ValidationError(message)) }
        }
        XCTAssertEqual(try library.foods().count, before)
    }

    // MARK: Template and agent-filled files, exact error messages

    func testMetadataKeysAreIgnoredAndWholeAndDecimalNumbersAreEquallyFine() throws {
        let file = #"""
        {"_help": {"name": "Required."}, "schema_version": 1, "generated_by": "an agent",
         "foods": [{"name": "Tofu", "unit": "g", "_note": "ignored", "label_calories": 220, "protein": 27.6, "sodium": 140, "fat": 31.0},
                   {"name": "Seitan", "unit": "g", "label_calories": 220.0, "protein": 27, "fat": null}]}
        """#

        let result = try service.importJSON(Data(file.utf8))

        XCTAssertEqual(result.foodsCreated, 2)
        let tofu = try XCTUnwrap(try library.foods().first { $0.draft.name == "Tofu" }).draft
        XCTAssertEqual([tofu.labelCalories, tofu.protein, tofu.sodium, tofu.fat], [220, 27.6, 140, 31])
        let seitan = try XCTUnwrap(try library.foods().first { $0.draft.name == "Seitan" }).draft
        XCTAssertEqual([seitan.labelCalories, seitan.protein, seitan.fat], [220, 27, 0])
    }

    func testAWrongTypeIsRefusedWithItsExactPathAndNothingIsAdded() throws {
        let before = try library.foods().count
        let cases: [(String, String)] = [
            (#"{"foods": [{"name": "Tofu", "unit": "g"}, {"name": "Seitan", "unit": "g", "fat": "lots"}]}"#,
             #"foods[1].fat: expected a number, found text "lots""#),
            (#"{"foods": [{"name": "Tofu", "unit": "g", "protein": true}]}"#, "foods[0].protein: expected a number, found true (yes/no)"),
            (#"{"foods": [{"name": "Tofu", "unit": "g", "base_qty": [100]}]}"#, "foods[0].base_qty: expected a number, found a list"),
            (#"{"foods": [{"name": 5, "unit": "g"}]}"#, "foods[0].name: expected text, found number 5"),
            (#"{"foods": [{"name": "Tofu", "unit": "g", "vitamins": {"vitamin_c": "plenty"}}]}"#, #"foods[0].vitamins.vitamin_c: expected a number, found text "plenty""#),
            (#"{"foods": [{"name": "Tofu", "unit": "g", "minerals": ["iron"]}]}"#, "foods[0].minerals: expected an object, found a list"),
            (#"{"foods": [{"name": "Bowl", "unit": "g", "kind": "recipe", "recipe_ingredients": [{"food_name": "Banana", "quantity": "a lot"}]}]}"#,
             #"foods[0].recipe_ingredients[0].quantity: expected a number, found text "a lot""#),
            (#"{"foods": "none"}"#, #"foods: expected a list, found text "none""#),
            (#"{"foods": [{"name": "Tofu", "unit": "g"}, "Seitan"]}"#, #"foods[1]: expected an object, found text "Seitan""#),
        ]
        for (json, message) in cases {
            XCTAssertThrowsError(try service.importJSON(Data(json.utf8)), json) { XCTAssertEqual($0 as? ValidationError, ValidationError(message), json) }
            XCTAssertThrowsError(try service.previewFoodImport(Data(json.utf8)), json) { XCTAssertEqual($0 as? ValidationError, ValidationError(message), json) }
        }
        XCTAssertEqual(try library.foods().count, before)
    }

    func testTextThatHoldsANumberStillCountsAsANumber() throws {
        let result = try service.importJSON(Data(#"{"foods": [{"name": "Tofu", "unit": "g", "protein": " 27.6 "}]}"#.utf8))

        XCTAssertEqual(result.foodsCreated, 1)
        XCTAssertEqual(try library.foods().first { $0.draft.name == "Tofu" }?.draft.protein, 27.6)
    }

    func testAFileThatIsNotJSONSaysSoWithTheParsersPosition() throws {
        let cases = [#"{"foods": [}"#, "just some words", #"{"foods": [{"name": "Tofu" "unit": "g"}]}"#]
        for text in cases {
            XCTAssertThrowsError(try service.importJSON(Data(text.utf8)), text) {
                let message = ($0 as? ValidationError)?.message ?? ""
                XCTAssertTrue(message.hasPrefix("The file is not valid JSON: "), message)
                XCTAssertTrue(message.contains("line 1") || message.contains("character"), "names where it stopped: \(message)")
            }
        }
    }

    func testAMissingRequiredFieldIsReportedInFileOrderBeforeALaterWrongType() throws {
        let json = #"{"foods": [{"unit": "g"}, {"name": "Seitan", "unit": "g", "fat": "lots"}]}"#

        XCTAssertThrowsError(try service.importJSON(Data(json.utf8))) {
            XCTAssertEqual($0 as? ValidationError, ValidationError("Food 1 is missing the required field \"name\""))
        }
    }
}
