import XCTest
@testable import FitnessCore

final class DailyTargetsMacrosTests: XCTestCase {
    private struct Setup {
        let db: Database
        let foods: FoodLibrary
        let plans: DietPlanService
        let diet: DietDayService
        let powder: Int
        let oats: Int
        let day = date("2026-11-20")
    }

    private func setup(withPlan: Bool = true) throws -> Setup {
        let db = try Database.inMemory()
        let foods = FoodLibrary(db)
        let plans = DietPlanService(db)
        let powder = try foods.add(FoodDraft(name: "Protein Powder", kind: .food, unit: "g", baseQuantity: 100, protein: 50, carbs: 10, fat: 5))
        let oats = try foods.add(FoodDraft(name: "Rolled Oats", kind: .food, unit: "g", baseQuantity: 100, protein: 12, carbs: 68.5, fat: 9.5))
        let s = Setup(db: db, foods: foods, plans: plans, diet: DietDayService(db), powder: powder, oats: oats)
        if withPlan {
            try plans.addItem(foodID: powder, quantity: 300, meal: "Brunch", from: s.day)
            try plans.addItem(foodID: oats, quantity: 50, meal: "Brunch", from: s.day)
            try plans.addItem(foodID: powder, quantity: 102, meal: "Dinner", from: s.day)
        }
        return s
    }

    private func report(_ s: Setup, plannedMode: Bool = false) throws -> DailyTargetsBreakdownReport {
        try DailyTargetsBreakdownEvaluator.evaluate(day: try s.diet.day(s.day), book: try s.foods.book(), plannedMode: plannedMode)
    }

    private func row(_ report: DailyTargetsBreakdownReport, _ id: String) throws -> DailyMacroBreakdownRow {
        try XCTUnwrap(report.macroRows.first { $0.id == id })
    }

    func testEachRowIsEatenOverThePlansPlannedGrams() throws {
        let s = try setup()
        try s.diet.setMealEaten(true, meal: "Brunch", on: s.day)
        let r = try report(s)

        XCTAssertEqual(try row(r, "protein").amount, 156, accuracy: 0.001)
        XCTAssertEqual(try row(r, "protein").target ?? 0, 207, accuracy: 0.001)
        XCTAssertEqual(try row(r, "carbs").amount, 64.25, accuracy: 0.001)
        XCTAssertEqual(try row(r, "carbs").target ?? 0, 74.45, accuracy: 0.001)
        XCTAssertEqual(try row(r, "fat").amount, 19.75, accuracy: 0.001)
        XCTAssertEqual(try row(r, "fat").target ?? 0, 24.85, accuracy: 0.001)
    }

    func testExtrasAddToEatenListLastAndLeaveTheTargetAlone() throws {
        let s = try setup()
        try s.diet.setMealEaten(true, meal: "Brunch", on: s.day)
        _ = try s.diet.addExtra(foodID: s.powder, .amount(36), on: s.day)
        let protein = try row(try report(s), "protein")

        XCTAssertEqual(protein.amount, 174, accuracy: 0.001)
        XCTAssertEqual(protein.target ?? 0, 207, accuracy: 0.001)
        XCTAssertEqual(protein.contributors.map(\.sourceLabel), ["Brunch", "Brunch", "Extras"])
        XCTAssertEqual(protein.contributors.map(\.amount), [150, 6, 18])
    }

    func testFatCarriesItsCalorieBracketAndTheOthersDoNot() throws {
        let s = try setup()
        let r = try report(s)

        XCTAssertEqual(try row(r, "fat").bracket?.caption, "bracket 30–52 g (20–35% of calories)")
        XCTAssertNil(try row(r, "protein").bracket)
        XCTAssertNil(try row(r, "carbs").bracket)
    }

    func testPlannedDailyTargetsAreFullBars() throws {
        let s = try setup()
        for id in ["protein", "carbs", "fat"] {
            let planned = try row(try report(s, plannedMode: true), id)
            XCTAssertEqual(planned.amount, try XCTUnwrap(planned.target), accuracy: 0.001, id)
        }
    }

    func testAPlanWithNoFatHasNoFatTarget() throws {
        let s = try setup(withPlan: false)
        let lean = try s.foods.add(FoodDraft(name: "Egg White", kind: .food, unit: "g", baseQuantity: 100, protein: 11, carbs: 1, fat: 0))
        try s.plans.addItem(foodID: lean, quantity: 100, meal: "Brunch", from: s.day)
        let r = try report(s)

        XCTAssertNil(try row(r, "fat").target)
        XCTAssertNotNil(try row(r, "protein").target)
    }

    func testNoPlanOrARecipeKeepsGramsOnly() throws {
        let s = try setup(withPlan: false)
        _ = try s.diet.addExtra(foodID: s.powder, .amount(36), on: s.day)
        for macro in try report(s).macroRows {
            XCTAssertNil(macro.target, macro.title)
            XCTAssertNil(macro.bracket, macro.title)
        }

        let bowl = try s.foods.add(FoodDraft(name: "Bowl", kind: .recipe, unit: "unit", baseQuantity: 1, recipeMakes: 1))
        try s.foods.setIngredients(of: bowl, [RecipeLine(foodID: s.powder, quantity: 100)])
        let recipe = try DailyTargetsBreakdownEvaluator.evaluateRecipe(recipeID: bowl, quantity: 1, book: try s.foods.book())
        for macro in recipe.dailyTargets.macroRows {
            XCTAssertNil(macro.target, macro.title)
            XCTAssertNil(macro.bracket, macro.title)
        }
    }
}
