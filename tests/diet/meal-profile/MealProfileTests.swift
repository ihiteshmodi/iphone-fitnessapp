import XCTest
@testable import FitnessCore

final class MealProfileTests: XCTestCase {
    func testGlycemicIndexImporterRecipeGLRealMealFilterAndDescendingFoodDrillDown() throws {
        let db = try Database.inMemory()
        let foods = FoodLibrary(db)
        let plans = DietPlanService(db)
        let diet = DietDayService(db)
        let start = date("2026-11-20")

        let psyllium = try foods.add(FoodDraft(name: "Psyllium Husk", kind: .supplement, unit: "g", baseQuantity: 1))
        let salt = try foods.add(FoodDraft(name: "Himalayan Salt", kind: .supplement, unit: "g", baseQuantity: 1))
        let soy = try foods.add(FoodDraft(name: "Soy chunks", kind: .food, unit: "g", baseQuantity: 100,
                                          protein: 52, carbs: 33, fat: 1, fiber: 13,
                                          nutrients: [.leucine: 3.868, .histidine: 1.281, .methionine: 0.64],
                                          glycemicIndex: 15))
        let oats = try foods.add(FoodDraft(name: "Rolled Oats", kind: .food, unit: "g", baseQuantity: 100,
                                           protein: 12, carbs: 68.5, fat: 9.5, fiber: 10,
                                           nutrients: [.leucine: 0.98, .histidine: 0.27, .methionine: 0.22]))
        let malto = try foods.add(FoodDraft(name: "Maltodextrin", kind: .supplement, unit: "g", baseQuantity: 100,
                                            carbs: 95, glycemicIndex: 105))
        let dlMeth = try foods.add(FoodDraft(name: "DL-Methionine", kind: .supplement, unit: "g", baseQuantity: 1,
                                             nutrients: [.methionine: 1.0]))

        // Apply GI via NutrientImporter CSV
        let csvRes = try NutrientImporter(db).apply("name,key,amount\nRolled Oats,glycemic_index,55\n")
        XCTAssertEqual(csvRes.applied, 1)
        XCTAssertEqual(try foods.food(oats)?.draft.glycemicIndex, 55)

        // Recipe combining Soy (150g), Oats (30g), Maltodextrin (30g)
        let shake = try foods.add(FoodDraft(name: "Maintenance Shake", kind: .recipe, unit: "unit", baseQuantity: 1, recipeMakes: 1))
        try foods.setIngredients(of: shake, [
            RecipeLine(foodID: soy, quantity: 150),
            RecipeLine(foodID: oats, quantity: 30),
            RecipeLine(foodID: malto, quantity: 30)
        ])

        try plans.addItem(foodID: psyllium, quantity: 1.2, meal: "Morning", from: start)
        try plans.addItem(foodID: salt, quantity: 2.0, meal: "During workout", from: start)
        try plans.addItem(foodID: shake, quantity: 1.0, meal: "Brunch", from: start)
        try plans.addItem(foodID: dlMeth, quantity: 2.5, meal: "Brunch", from: start)

        try diet.setMealEaten(true, meal: "Brunch", on: start)
        let day = try diet.day(start)

        // 1. Only Brunch is a real meal; Morning & During workout are hidden
        let morning = try XCTUnwrap(day.meals.first { $0.name == "Morning" })
        let workout = try XCTUnwrap(day.meals.first { $0.name == "During workout" })
        let brunch = try XCTUnwrap(day.meals.first { $0.name == "Brunch" })
        XCTAssertFalse(morning.isRealMeal)
        XCTAssertFalse(workout.isRealMeal)
        XCTAssertTrue(brunch.isRealMeal)

        // 2. DailyTargetsView rows exclude amino acids and show 0 instead of nil
        let dailyRows = DailyTargetReport.dailyRows(day.eatenProfile)
        XCTAssertFalse(dailyRows.contains { $0.nutrient.group == .aminoAcids })
        let vitKRow = try XCTUnwrap(dailyRows.first { $0.nutrient == .vitaminK })
        XCTAssertEqual(vitKRow.amount, 0)

        // 3. MealProfileEvaluator computes total GL (Soy: 15 * 30 / 100 = 4.5; Oats: 55 * 17.55 / 100 = 9.6525; Malto: 105 * 28.5 / 100 = 29.925 -> 44.0775)
        let book = try foods.book()
        let report = try MealProfileEvaluator.evaluate(meal: brunch, book: book)
        XCTAssertEqual(report.totalGlycemicLoad, 44.0775, accuracy: 0.001)
        XCTAssertEqual(report.glycemicBand, .high)

        // 4. GL contributors sorted descending with % share
        XCTAssertEqual(report.glycemicContributors.map(\.foodName), ["Maltodextrin", "Rolled Oats", "Soy chunks"])
        XCTAssertEqual(report.glycemicContributors.first?.amount ?? 0, 29.925, accuracy: 0.001)
        XCTAssertEqual(report.glycemicContributors.reduce(0) { $0 + $1.percent }, 100.0, accuracy: 0.1)

        // 5. Per-meal amino acids & descending food drill-down
        let leucineRow = try XCTUnwrap(report.aminoRows.first { $0.nutrient == .leucine })
        XCTAssertEqual(leucineRow.target, 2.9)
        XCTAssertEqual(leucineRow.amount, 1.5 * 3.868 + 0.3 * 0.98, accuracy: 0.001)
        XCTAssertTrue(leucineRow.isMet)
        XCTAssertEqual(leucineRow.contributors.map(\.foodName), ["Soy chunks", "Rolled Oats"])
        XCTAssertGreaterThan(leucineRow.contributors[0].percent, leucineRow.contributors[1].percent)

        let methRow = try XCTUnwrap(report.aminoRows.first { $0.nutrient == .methionine })
        XCTAssertEqual(methRow.contributors.first?.foodName, "DL-Methionine")
    }

    func testDailyTargetsContributorsRecipeProfileAndPlannedModeEvaluation() throws {
        let db = try Database.inMemory()
        let foods = FoodLibrary(db)
        let plans = DietPlanService(db)
        let diet = DietDayService(db)
        let start = date("2026-11-20")

        let soy = try foods.add(FoodDraft(name: "Soy chunks", kind: .food, unit: "g", baseQuantity: 100,
                                          protein: 52, carbs: 33, fat: 1, fiber: 13,
                                          nutrients: [.leucine: 3.868, .choline: 120, .iron: 9],
                                          glycemicIndex: 15))
        let oats = try foods.add(FoodDraft(name: "Rolled Oats", kind: .food, unit: "g", baseQuantity: 100,
                                           protein: 12, carbs: 68.5, fat: 9.5, fiber: 10,
                                           nutrients: [.leucine: 0.98, .choline: 40, .iron: 4],
                                           glycemicIndex: 55))
        let multi = try foods.add(FoodDraft(name: "Becadexamine", kind: .supplement, unit: "unit", baseQuantity: 1,
                                            nutrients: [.vitaminD: 10]))
        let d3Cap = try foods.add(FoodDraft(name: "D3 5000IU", kind: .supplement, unit: "unit", baseQuantity: 1,
                                            nutrients: [.vitaminD3: 5000]))

        let shake = try foods.add(FoodDraft(name: "Protein Bowl", kind: .recipe, unit: "unit", baseQuantity: 1, recipeMakes: 1))
        try foods.setIngredients(of: shake, [
            RecipeLine(foodID: soy, quantity: 100),
            RecipeLine(foodID: oats, quantity: 50),
        ])

        try plans.addItem(foodID: shake, quantity: 1, meal: "Brunch", from: start)
        try plans.addItem(foodID: multi, quantity: 1, meal: "Brunch", from: start)
        try plans.addItem(foodID: d3Cap, quantity: 1, meal: "Brunch", from: start)
        try plans.addItem(foodID: soy, quantity: 100, meal: "Dinner", from: start)

        // Tick ONLY Brunch (not Dinner) and add an extra 40 g Oats
        try diet.setMealEaten(true, meal: "Brunch", on: start)
        _ = try diet.addExtra(foodID: oats, .amount(40), on: start)

        let day = try diet.day(start)
        let book = try foods.book()

        // F7: Today eaten DailyTargetsBreakdownEvaluator
        let eatenTargets = try DailyTargetsBreakdownEvaluator.evaluate(day: day, book: book, plannedMode: false)
        XCTAssertEqual(eatenTargets.fiberAmount, 13 + 5 + 4, accuracy: 0.001)
        XCTAssertEqual(eatenTargets.fiberContributors.map(\.foodName), ["Soy chunks", "Rolled Oats", "Rolled Oats"])
        XCTAssertEqual(eatenTargets.fiberContributors[0].sourceLabel, "Brunch")

        let vitD = try XCTUnwrap(eatenTargets.nutrientRows.first { $0.row.nutrient == .vitaminD })
        XCTAssertEqual(vitD.row.amount ?? 0, 135.0, accuracy: 0.001)
        XCTAssertEqual(vitD.contributors.map(\.foodName), ["D3 5000IU", "Becadexamine"])
        XCTAssertEqual(vitD.contributors[0].vitaminDIU ?? 0, 5000, accuracy: 0.1)
        XCTAssertEqual(vitD.contributors[1].vitaminDIU ?? 0, 400, accuracy: 0.1)

        // F8: Recipe profile breakdown (GL + Amino Acids + Daily Targets)
        let recipeReport = try DailyTargetsBreakdownEvaluator.evaluateRecipe(recipeID: shake, quantity: 1, book: book)
        XCTAssertEqual(recipeReport.mealProfile.totalGlycemicLoad, 15 * 20 / 100.0 + 55 * 29.25 / 100.0, accuracy: 0.01)
        XCTAssertEqual(recipeReport.dailyTargets.fiberAmount, 18.0, accuracy: 0.001)
        let recipeCholine = try XCTUnwrap(recipeReport.dailyTargets.nutrientRows.first { $0.row.nutrient == .choline })
        XCTAssertEqual(recipeCholine.row.amount ?? 0, 140.0, accuracy: 0.001)
        XCTAssertEqual(recipeCholine.contributors.map(\.foodName), ["Soy chunks", "Rolled Oats"])

        // F9: Diet Plan live feedback — plannedMode sums Brunch + Dinner even though Dinner is unticked today;
        // and forcePlanned on a partially-ticked meal evaluates the full planned meal.
        try diet.setEaten(false, meal: "Brunch", foodID: shake, on: start)
        let partialDay = try diet.day(start)
        let partialBrunch = try XCTUnwrap(partialDay.meals.first { $0.name == "Brunch" })
        let fullPlannedMeal = try MealProfileEvaluator.evaluate(meal: partialBrunch, book: book, forcePlanned: true)
        XCTAssertTrue(fullPlannedMeal.isPlannedPreview)
        XCTAssertGreaterThan(fullPlannedMeal.totalGlycemicLoad, 15.0, "Includes unticked Protein Bowl in planned mode")

        let plannedTargets = try DailyTargetsBreakdownEvaluator.evaluate(day: partialDay, book: book, plannedMode: true)
        let plannedIron = try XCTUnwrap(plannedTargets.nutrientRows.first { $0.row.nutrient == .iron })
        XCTAssertEqual(plannedIron.row.amount ?? 0, 9 + 2 + 9, accuracy: 0.001, "Brunch bowl (11 mg) + Dinner soy (9 mg) = 20 mg")
    }

    private func assertAmounts(_ contributors: [DailyTargetContributor], _ expected: [Double], line: UInt = #line) {
        XCTAssertEqual(contributors.count, expected.count, line: line)
        for (contributor, amount) in zip(contributors, expected) {
            XCTAssertEqual(contributor.amount, amount, accuracy: 0.001, contributor.foodName, line: line)
        }
    }

    func testProteinCarbsAndFatRowsListGramsPerFoodPlannedFoodsFirstExtrasLastAndAddUpToTheTotal() throws {
        let db = try Database.inMemory()
        let foods = FoodLibrary(db)
        let plans = DietPlanService(db)
        let diet = DietDayService(db)
        let start = date("2026-11-20")

        let soy = try foods.add(FoodDraft(name: "Soy chunks", kind: .food, unit: "g", baseQuantity: 100, protein: 52, carbs: 33, fat: 1, fiber: 13))
        let oats = try foods.add(FoodDraft(name: "Rolled Oats", kind: .food, unit: "g", baseQuantity: 100, protein: 12, carbs: 68.5, fat: 9.5, fiber: 10))
        let bowl = try foods.add(FoodDraft(name: "Protein Bowl", kind: .recipe, unit: "unit", baseQuantity: 1, recipeMakes: 1))
        try foods.setIngredients(of: bowl, [RecipeLine(foodID: soy, quantity: 100), RecipeLine(foodID: oats, quantity: 50)])
        try plans.addItem(foodID: bowl, quantity: 1, meal: "Brunch", from: start)
        try plans.addItem(foodID: soy, quantity: 100, meal: "Dinner", from: start)
        try diet.setMealEaten(true, meal: "Brunch", on: start)
        _ = try diet.addExtra(foodID: oats, .amount(40), on: start)
        let book = try foods.book()

        let eaten = try DailyTargetsBreakdownEvaluator.evaluate(day: try diet.day(start), book: book, plannedMode: false)
        XCTAssertEqual(eaten.macroRows.map(\.title), ["Protein", "Carbohydrates", "Fat"])
        let protein = try XCTUnwrap(eaten.macroRows.first { $0.id == "protein" })
        XCTAssertEqual(protein.amount, 62.8, accuracy: 0.001)
        XCTAssertEqual(protein.contributors.map(\.foodName), ["Soy chunks", "Rolled Oats", "Rolled Oats"])
        XCTAssertEqual(protein.contributors.map(\.sourceLabel), ["Brunch", "Brunch", "Extras"])
        assertAmounts(protein.contributors, [52, 6, 4.8])
        let carbs = try XCTUnwrap(eaten.macroRows.first { $0.id == "carbs" })
        XCTAssertEqual(carbs.amount, 94.65, accuracy: 0.001)
        assertAmounts(carbs.contributors, [34.25, 33, 27.4])
        let fat = try XCTUnwrap(eaten.macroRows.first { $0.id == "fat" })
        XCTAssertEqual(fat.amount, 9.55, accuracy: 0.001)
        XCTAssertEqual(fat.contributors.map(\.sourceLabel), ["Brunch", "Brunch", "Extras"], "planned foods first, extras last")
        XCTAssertEqual(fat.contributors.map(\.foodName), ["Rolled Oats", "Soy chunks", "Rolled Oats"])
        for row in eaten.macroRows {
            XCTAssertEqual(row.contributors.reduce(0) { $0 + $1.amount }, row.amount, accuracy: 0.001, "\(row.title) rows add up to the total")
        }

        let planned = try DailyTargetsBreakdownEvaluator.evaluate(day: try diet.day(start), book: book, plannedMode: true)
        let plannedProtein = try XCTUnwrap(planned.macroRows.first { $0.id == "protein" })
        XCTAssertEqual(plannedProtein.amount, 52 + 6 + 52, accuracy: 0.001, "Brunch bowl (58 g) + Dinner soy (52 g); extras are not planned")

        let recipe = try DailyTargetsBreakdownEvaluator.evaluateRecipe(recipeID: bowl, quantity: 1, book: book)
        let recipeProtein = try XCTUnwrap(recipe.dailyTargets.macroRows.first { $0.id == "protein" })
        XCTAssertEqual(recipeProtein.amount, 58, accuracy: 0.001)
        XCTAssertEqual(recipeProtein.contributors.map(\.foodName), ["Soy chunks", "Rolled Oats"])
    }

    func testMacroRowsShowZeroAndNoContributorsWhenNothingIsEaten() throws {
        let db = try Database.inMemory()
        let foods = FoodLibrary(db)
        let plans = DietPlanService(db)
        let diet = DietDayService(db)
        let start = date("2026-11-20")
        let soy = try foods.add(FoodDraft(name: "Soy chunks", kind: .food, unit: "g", baseQuantity: 100, protein: 52, carbs: 33, fat: 1))
        try plans.addItem(foodID: soy, quantity: 100, meal: "Dinner", from: start)

        let report = try DailyTargetsBreakdownEvaluator.evaluate(day: try diet.day(start), book: try foods.book(), plannedMode: false)

        XCTAssertEqual(report.macroRows.map(\.amount), [0, 0, 0])
        XCTAssertTrue(report.macroRows.allSatisfy { $0.contributors.isEmpty })
    }

    func testRecipeAndDailyFiberTargetsUseProportional14GramsPer1000CaloriesWithoutHardcoded28gFloor() throws {
        let db = try Database.inMemory()
        let foods = FoodLibrary(db)
        let plans = DietPlanService(db)
        let diet = DietDayService(db)
        let start = date("2026-11-20")

        let rice = try foods.add(FoodDraft(name: "Rice", kind: .food, unit: "g", baseQuantity: 100, fiber: 4, labelCalories: 500))
        let bowl = try foods.add(FoodDraft(name: "Half Bowl", kind: .recipe, unit: "unit", baseQuantity: 1, recipeMakes: 1))
        try foods.setIngredients(of: bowl, [RecipeLine(foodID: rice, quantity: 100)]) // 500 kcal -> 7.0 g fiber target!

        let book = try foods.book()
        let recipeReport = try DailyTargetsBreakdownEvaluator.evaluateRecipe(recipeID: bowl, quantity: 1, book: book)
        XCTAssertEqual(recipeReport.dailyTargets.fiberTarget, 7.0, accuracy: 0.05, "500 kcal recipe must target 7g fiber (14g/1,000 kcal), never 28g")

        // Plan 3.6 bowls = 1,800 kcal planned day -> daily fiber target = 25.2 g even when 0 items are ticked yet!
        try plans.addItem(foodID: bowl, quantity: 3.6, meal: "Dinner", from: start)
        let day = try diet.day(start)
        let dailyReport = try DailyTargetsBreakdownEvaluator.evaluate(day: day, book: book, plannedMode: false)
        XCTAssertEqual(dailyReport.fiberTarget, 25.2, accuracy: 0.1, "Daily fiber target compares against planned daily calories × 14 / 1,000")
    }
}
