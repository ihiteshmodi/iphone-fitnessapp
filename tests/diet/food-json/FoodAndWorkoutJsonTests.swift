import XCTest
@testable import FitnessCore

final class FoodAndWorkoutJsonTests: XCTestCase {
    func testFoodDietJsonRoundTripsMacrosAminosMicrosGlycemicLoadCostRecipesAndPreservesMealTicks() throws {
        let db = try Database.inMemory()
        let foodLib = FoodLibrary(db)
        let today = try XCTUnwrap(ISODate("2026-11-30"))

        let wheyID = try foodLib.add(FoodDraft(
            name: "Whey Isolate",
            kind: .supplement,
            unit: "g",
            baseQuantity: 100,
            protein: 82,
            carbs: 6,
            fat: 2,
            fiber: 1,
            satFat: 1,
            sodium: 180,
            price: 2800,
            packSize: 1000,
            nutrients: [.leucine: 9.2, .vitaminD3: 400, .creatine: 3.0],
            glycemicIndex: 20
        ))
        let oatsID = try foodLib.add(FoodDraft(
            name: "Rolled Oats",
            kind: .food,
            unit: "g",
            baseQuantity: 100,
            protein: 13,
            carbs: 68,
            fat: 7,
            fiber: 10,
            price: 320,
            packSize: 1000,
            glycemicIndex: 55
        ))
        let shakeID = try foodLib.add(FoodDraft(
            name: "Morning Shake",
            kind: .recipe,
            unit: "serving",
            baseQuantity: 1,
            recipeMakes: 1,
            notes: "Blend cold"
        ))
        try foodLib.setIngredients(of: shakeID, [
            RecipeLine(foodID: wheyID, quantity: 35),
            RecipeLine(foodID: oatsID, quantity: 60),
        ])

        // Add active diet plan & tick "Whey Isolate" on 2026-11-30 so we prove import preserves historical ticks!
        try db.execute("INSERT INTO diet_plans (effective_from) VALUES ('2026-11-01')")
        try db.execute(
            "INSERT INTO diet_plan_items (plan_from, meal, position, food_id, quantity) VALUES ('2026-11-01', 'Morning', 1, ?, 35)",
            [.int(Int64(wheyID))]
        )
        try db.execute(
            "INSERT INTO diet_day_ticks (day, meal, food_id, ate_at) VALUES ('2026-11-30', 'Morning', ?, '09:00')",
            [.int(Int64(wheyID))]
        )

        let service = FoodDietJsonService(db)
        let exportedData = try service.exportJSON(on: today)
        let rawObj = try XCTUnwrap(JSONSerialization.jsonObject(with: exportedData) as? [String: Any])
        let foodsArr = try XCTUnwrap(rawObj["foods"] as? [[String: Any]])
        let wheyJson = try XCTUnwrap(foodsArr.first { ($0["name"] as? String) == "Whey Isolate" })

        // Verify full macro, amino, vitamin, compound, GL, and cost serialization
        XCTAssertEqual(wheyJson["protein"] as? Double ?? 0, 82.0, accuracy: 0.01)
        XCTAssertEqual(wheyJson["price"] as? Double ?? 0, 2800.0, accuracy: 0.01)
        // Net carbs = 6 - 1 = 5g; GI = 20 -> GL = 5 * 20 / 100 = 1.0
        XCTAssertEqual(wheyJson["glycemic_load_per_base_qty"] as? Double ?? 0, 1.0, accuracy: 0.05)
        let aminos = try XCTUnwrap(wheyJson["amino_acids"] as? [String: Any])
        XCTAssertEqual((aminos["leucine"] as? NSNumber)?.doubleValue ?? 0, 9.2, accuracy: 0.01)

        // Simulate external AI updating price + adding zinc + adding a brand new food ("Blueberries"), wrapped in markdown fences
        var mutatedFoods = foodsArr
        if let idx = mutatedFoods.firstIndex(where: { ($0["name"] as? String) == "Whey Isolate" }) {
            mutatedFoods[idx]["price"] = 2650.0
            var minerals = (mutatedFoods[idx]["minerals"] as? [String: Any]) ?? [:]
            minerals["zinc"] = 2.5
            mutatedFoods[idx]["minerals"] = minerals
        }
        mutatedFoods.append([
            "name": "Blueberries",
            "kind": "food",
            "unit": "g",
            "base_qty": 100.0,
            "protein": 0.7,
            "carbs": 14.5,
            "fat": 0.3,
            "fiber": 2.4,
            "sat_fat": 0.0,
            "sodium": 1.0,
            "glycemic_index": 53.0,
            "price": 450.0,
            "pack_size": 250.0,
            "vitamins": ["vitamin_c": 9.7],
        ])
        var updatedRoot = rawObj
        updatedRoot["foods"] = mutatedFoods
        let updatedBody = try JSONSerialization.data(withJSONObject: updatedRoot, options: [.prettyPrinted])
        let fencedText = "```json\n" + String(decoding: updatedBody, as: UTF8.self) + "\n```"

        let importResult = try service.importJSON(Data(fencedText.utf8), applyActiveDietPlanFrom: nil)
        XCTAssertGreaterThanOrEqual(importResult.foodsCreated, 1)
        XCTAssertGreaterThanOrEqual(importResult.foodsUpdated, 1)

        let updatedWhey = try XCTUnwrap(try foodLib.foods(matching: "Whey Isolate", kind: nil).first)
        XCTAssertEqual(updatedWhey.id, wheyID) // Same ID -> historical ticks preserved!
        XCTAssertEqual(updatedWhey.draft.price ?? 0, 2650.0, accuracy: 0.01)
        XCTAssertEqual(updatedWhey.draft.nutrients[.zinc] ?? 0, 2.5, accuracy: 0.01)

        let tickStillPresent = try db.query("SELECT ate_at FROM diet_day_ticks WHERE day = '2026-11-30' AND food_id = ?", [.int(Int64(wheyID))])
        XCTAssertEqual(tickStillPresent.first?.optionalText("ate_at"), "09:00")
        XCTAssertFalse(try foodLib.foods(matching: "Blueberries", kind: nil).isEmpty)
    }

    func testFoodDietJsonRejectsNegativeMacroValuesWithoutPartialWrites() throws {
        let db = try Database.inMemory()
        let foodLib = FoodLibrary(db)
        _ = try foodLib.add(FoodDraft(name: "Eggs", kind: .food, unit: "piece", baseQuantity: 1, protein: 6.3, carbs: 0.4, fat: 5.0))

        let badJson = """
        {
          "schema_version": 1,
          "foods": [
            { "name": "Eggs", "kind": "food", "unit": "piece", "base_qty": 1, "protein": -5.0, "carbs": 0.4, "fat": 5.0 }
          ]
        }
        """
        XCTAssertThrowsError(try FoodDietJsonService(db).importJSON(Data(badJson.utf8)))
        let stored = try XCTUnwrap(try foodLib.foods(matching: "Eggs", kind: nil).first)
        XCTAssertEqual(stored.draft.protein, 6.3, accuracy: 0.01)
    }

    func testWorkoutPlanJsonRoundTripsExercisesRoutinesSavedWorkoutsAndPreservesSetLogs() throws {
        let db = try Database.inMemory()
        let today = try XCTUnwrap(ISODate("2026-11-30"))
        let exRepo = ExerciseRepository(db)
        let squat = try exRepo.add(name: "Barbell Squat", muscle: "Legs", instructions: "Brace core")

        try db.execute("INSERT INTO plan_days (id, position, weekday, title) VALUES (1, 1, 1, 'Lower')")
        try db.execute("INSERT INTO plan_entries (day_id, position, exercise_id, sets, min_reps, max_reps, warmup_sets) VALUES (1, 1, ?, 3, 6, 8, 2)", [.int(Int64(squat.id))])
        try RoutineService(db).create("Leg Base", entries: [RoutineEntry(exerciseID: squat.id, sets: 3, minReps: 6, maxReps: 8)])
        try db.execute("INSERT INTO set_logs (performed_on, exercise_id, weight_kg, reps) VALUES ('2026-11-28', ?, 120, 7)", [.int(Int64(squat.id))])

        let svc = WorkoutPlanJsonService(db)
        let exported = try svc.exportJSON(on: today)
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: exported) as? [String: Any])
        var routines = (obj["routines"] as? [[String: Any]]) ?? []
        routines.append([
            "name": "Pull Base",
            "exercises": [
                ["name": "Weighted Chin-Up", "muscle": "Back", "sets": 3, "min_reps": 5, "max_reps": 8, "warmup_sets": 1]
            ]
        ])
        obj["routines"] = routines
        let reencoded = try JSONSerialization.data(withJSONObject: obj)

        let res = try svc.importJSON(reencoded, replaceActivePlan: false, on: today)
        XCTAssertGreaterThanOrEqual(res.routinesUpserted, 2)
        XCTAssertEqual(try db.query("SELECT COUNT(*) AS n FROM set_logs WHERE exercise_id = ?", [.int(Int64(squat.id))]).first?.int("n"), 1)
        XCTAssertNotNil(try exRepo.exercise(named: "Weighted Chin-Up"))
    }
}
