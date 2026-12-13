import XCTest
@testable import FitnessCore

final class DailyDietTests: XCTestCase {
    private var db: Database!
    private var library: FoodLibrary!
    private var plans: DietPlanService!
    private var diet: DietDayService!
    private var oats = 0
    private var shake = 0
    private var supplement = 0
    private var biscuits = 0

    override func setUpWithError() throws {
        db = try Database.inMemory()
        library = FoodLibrary(db)
        plans = DietPlanService(db)
        diet = DietDayService(db)
        oats = try library.add(FoodDraft(name: "Oats", baseQuantity: 50, protein: 7, carbs: 30, fat: 4, labelCalories: 200, price: 5, packSize: 50))
        shake = try library.add(FoodDraft(name: "Shake", unit: "unit", baseQuantity: 1, protein: 60, carbs: 90, fat: 12, labelCalories: 800, price: 60, packSize: 1))
        supplement = try library.add(FoodDraft(name: "Supplement", kind: .supplement, unit: "capsule", baseQuantity: 1, labelCalories: 0, price: 2, packSize: 1))
        biscuits = try library.add(FoodDraft(name: "Tea biscuits", kind: .packaged, protein: 7, carbs: 70, fat: 18, labelCalories: 480,
                                             price: 26.25, packSize: 250, piecesPerPack: 35))
        let start = date("2026-10-01")
        try plans.addItem(foodID: oats, quantity: 50, meal: "Morning", from: start)
        try plans.addItem(foodID: shake, quantity: 1, meal: "Brunch", from: start)
        try plans.addItem(foodID: supplement, quantity: 1, meal: "Brunch", from: start)
    }

    private func day(_ text: String) throws -> DietDay { try diet.day(date(text)) }

    /// Nothing counts until it is ticked, so most examples start from a fully ticked day.
    private func eatEverything(on text: String) throws {
        for meal in ["Morning", "Brunch"] { try diet.setMealEaten(true, meal: meal, on: date(text)) }
    }

    // MARK: Totals

    func testNothingCountsUntilItIsTicked() throws {
        let d = try day("2026-10-05")

        XCTAssertEqual(d.total, Nutrition.zero)
        XCTAssertEqual(d.planned.calories, 1000, accuracy: 0.001)
        XCTAssertEqual([d.eatenCount, d.plannedCount], [0, 3])
        XCTAssertTrue(d.meals.flatMap(\.lines).allSatisfy { $0.state == .notEaten })
        XCTAssertEqual(d.meals.map(\.name), ["Morning", "Brunch"])
    }

    func testTheWholePlanTickedAddsUpEverything() throws {
        try eatEverything(on: "2026-10-05")
        let d = try day("2026-10-05")

        XCTAssertEqual(d.total.calories, 1000, accuracy: 0.001)
        XCTAssertEqual(d.total.protein, 67, accuracy: 0.001)
        XCTAssertEqual(d.total.carbs, 120, accuracy: 0.001)
        XCTAssertEqual(d.total.fat, 16, accuracy: 0.001)
        XCTAssertEqual(d.eatenCount, 3)
    }

    func testTickingAnItemCountsItForThatDayOnly() throws {
        try diet.setEaten(true, meal: "Brunch", foodID: shake, on: date("2026-10-05"))

        XCTAssertEqual(try day("2026-10-05").total.calories, 800, accuracy: 0.001)
        XCTAssertEqual(try day("2026-10-05").eatenCount, 1)
        XCTAssertEqual(try day("2026-10-06").total.calories, 0, accuracy: 0.001)

        try diet.setEaten(false, meal: "Brunch", foodID: shake, on: date("2026-10-05"))
        XCTAssertEqual(try day("2026-10-05").total.calories, 0, accuracy: 0.001)
    }

    func testAWholeMealIsTickedAndUntickedInOneGo() throws {
        try diet.setMealEaten(true, meal: "Brunch", on: date("2026-10-05"))
        var d = try day("2026-10-05")

        XCTAssertEqual(d.total.calories, 800, accuracy: 0.001)
        XCTAssertEqual(d.meals.map(\.tickState), [.none, .all])
        XCTAssertEqual(d.meals[1].eatenCalories, 800, accuracy: 0.001)
        XCTAssertEqual(d.meals[1].plannedCalories, 800, accuracy: 0.001)

        try diet.setEaten(false, meal: "Brunch", foodID: supplement, on: date("2026-10-05"))
        d = try day("2026-10-05")
        XCTAssertEqual(d.meals[1].tickState, .some)

        try diet.setMealEaten(false, meal: "Brunch", on: date("2026-10-05"))
        d = try day("2026-10-05")
        XCTAssertEqual(d.meals[1].tickState, .none)
        XCTAssertEqual(d.total.calories, 0, accuracy: 0.001)
    }

    func testTickingAMealLeavesOutItemsThatAreOffTheirCycle() throws {
        try plans.changeItem(meal: "Brunch", foodID: supplement, from: date("2026-10-01"),
                             cycle: try .weeks(on: 1, off: 1, firstMonday: date("2026-10-05")))

        try diet.setMealEaten(true, meal: "Brunch", on: date("2026-10-12"))
        let brunch = try XCTUnwrap(try day("2026-10-12").meals.last)

        XCTAssertEqual(brunch.tickState, .all)
        XCTAssertEqual(brunch.lines.map(\.state), [.eaten, .offCycle(backOn: date("2026-10-19"))])
        XCTAssertEqual(try day("2026-10-12").eatenCount, 1)

        try plans.changeItem(meal: "Brunch", foodID: supplement, from: date("2026-10-12"), cycle: .daily)
        let later = try XCTUnwrap(try day("2026-10-12").meals.last)
        XCTAssertEqual(later.lines.map(\.state), [.eaten, .notEaten], "no tick was stored for the item that was off")
    }

    func testAMealWithNothingToTickIsNotTickable() throws {
        try plans.changeItem(meal: "Brunch", foodID: shake, from: date("2026-10-01"),
                             cycle: try .weeks(on: 1, off: 1, firstMonday: date("2026-10-05")))
        try plans.changeItem(meal: "Brunch", foodID: supplement, from: date("2026-10-01"),
                             cycle: try .weeks(on: 1, off: 1, firstMonday: date("2026-10-05")))

        let brunch = try XCTUnwrap(try day("2026-10-12").meals.last)

        XCTAssertFalse(brunch.canTick)
        XCTAssertEqual(brunch.tickState, .none)
    }

    func testTickingAMealThatIsNotInThePlanIsRejected() throws {
        XCTAssertThrowsError(try diet.setMealEaten(true, meal: "Dinner", on: date("2026-10-05"))) {
            XCTAssertEqual($0 as? ValidationError, ValidationError("That meal is not in the plan"))
        }
    }

    func testTickingSomethingNotInThePlanIsRejected() throws {
        XCTAssertThrowsError(try diet.setEaten(true, meal: "Dinner", foodID: shake, on: date("2026-10-05"))) {
            XCTAssertEqual($0 as? ValidationError, ValidationError("That item is not in the plan"))
        }
    }

    func testAnItemThatIsOffItsCycleIsLeftOutWithoutATick() throws {
        try plans.changeItem(meal: "Brunch", foodID: supplement, from: date("2026-10-01"),
                             cycle: try .weeks(on: 1, off: 1, firstMonday: date("2026-10-05")))

        try eatEverything(on: "2026-10-12")
        let off = try XCTUnwrap(try day("2026-10-12").meals.flatMap(\.lines).first { $0.foodID == supplement })

        XCTAssertEqual(off.state, .offCycle(backOn: date("2026-10-19")))
        XCTAssertEqual(try day("2026-10-12").cost, Cost(amount: 65, isComplete: true), "the supplement's 2 is not counted")
        XCTAssertEqual(try day("2026-10-12").plannedCount, 2, "an item that is off its cycle is not part of the day's plan")
    }

    func testAnOnDayOfACycleShowsWhereItIsInTheCycle() throws {
        try plans.changeItem(meal: "Brunch", foodID: supplement, from: date("2026-10-01"),
                             cycle: try .weeks(on: 2, off: 1, firstMonday: date("2026-10-05")))

        try diet.setEaten(true, meal: "Brunch", foodID: supplement, on: date("2026-10-08"))
        let line = try XCTUnwrap(try day("2026-10-08").meals.flatMap(\.lines).first { $0.foodID == supplement })

        XCTAssertEqual(line.state, .eaten)
        XCTAssertEqual(line.cycle, CycleState(isOn: true, dayInPhase: 4, phaseLength: 14, nextChange: date("2026-10-19")))
    }

    func testPlannedTotalsLeaveOutItemsThatAreOffThatDay() throws {
        try plans.addItem(foodID: library.add(FoodDraft(name: "Cycled", labelCalories: 100)), quantity: 100, meal: "Dinner",
                          cycle: try .weeks(on: 1, off: 1, firstMonday: date("2026-10-05")), from: date("2026-10-01"))

        XCTAssertEqual(try day("2026-10-05").planned.calories, 1100, accuracy: 0.001)
        XCTAssertEqual(try day("2026-10-12").planned.calories, 1000, accuracy: 0.001)
    }

    // MARK: Extras

    func testExtrasAreAddedOnTopOfWhatIsTicked() throws {
        try eatEverything(on: "2026-10-05")
        try diet.addExtra(foodID: biscuits, .pieces(4), on: date("2026-10-05"))

        let d = try day("2026-10-05")

        XCTAssertEqual(d.total.calories, 1137.14, accuracy: 0.01)
        XCTAssertEqual(d.extras.count, 1)
        XCTAssertEqual(d.extras[0].name, "Tea biscuits")
        XCTAssertEqual(d.extras[0].amount, 28.5714, accuracy: 0.001)
        XCTAssertEqual(d.extras[0].pieces ?? 0, 4, accuracy: 0.0001)
        XCTAssertEqual(d.extras[0].nutrition.protein, 2, accuracy: 0.01)
    }

    func testAnExtraCanBeChangedOrRemoved() throws {
        try eatEverything(on: "2026-10-05")
        let id = try diet.addExtra(foodID: biscuits, .pieces(4), on: date("2026-10-05"))

        try diet.updateExtra(id, .pieces(2))
        XCTAssertEqual(try day("2026-10-05").extras[0].amount, 14.2857, accuracy: 0.001)

        try diet.removeExtra(id)
        XCTAssertEqual(try day("2026-10-05").total.calories, 1000, accuracy: 0.001)
        XCTAssertTrue(try day("2026-10-05").extras.isEmpty)
    }

    // MARK: Editing an extra

    func testAnExtraReopensInPiecesAtTheCountItWasEnteredWithAndOneMorePieceIsOneChange() throws {
        let id = try diet.addExtra(foodID: biscuits, .pieces(3), on: date("2026-10-05"))
        let before = try XCTUnwrap(try day("2026-10-05").extras.first)

        let entry = try XCTUnwrap(try diet.entry(of: id))
        XCTAssertEqual(entry.mode, .pieces)
        XCTAssertEqual(entry.value, 3, accuracy: 0.0001)
        XCTAssertEqual(entry.foodID, biscuits)
        XCTAssertEqual(entry.date, date("2026-10-05"))

        try diet.updateExtra(id, .pieces(entry.value + 1))
        let after = try XCTUnwrap(try day("2026-10-05").extras.first)

        XCTAssertEqual(after.id, before.id)
        XCTAssertEqual(after.foodID, biscuits)
        XCTAssertEqual(after.amount, 28.5714, accuracy: 0.001)
        XCTAssertEqual(after.pieces ?? 0, 4, accuracy: 0.0001)
        XCTAssertEqual(after.nutrition.calories, 137.14, accuracy: 0.01)
        XCTAssertEqual(try day("2026-10-05").extras.count, 1, "the extra was changed, not added again")
    }

    func testAnExtraThatIsNotAWholeNumberOfPiecesReopensInGrams() throws {
        let id = try diet.addExtra(foodID: biscuits, .amount(30), on: date("2026-10-05"))

        let entry = try XCTUnwrap(try diet.entry(of: id))

        XCTAssertEqual(entry.mode, .amount, "30 g is 4.2 pieces, so grams is the honest way to show it")
        XCTAssertEqual(entry.value, 30, accuracy: 0.0001)
    }

    func testAFoodWithoutAPieceSizeReopensInItsOwnUnit() throws {
        let rice = try library.add(FoodDraft(name: "Loose rice", price: 60, packSize: 1000))
        let id = try diet.addExtra(foodID: rice, .amount(30), on: date("2026-10-05"))

        let entry = try XCTUnwrap(try diet.entry(of: id))

        XCTAssertEqual(entry.mode, .amount)
        XCTAssertEqual(entry.value, 30, accuracy: 0.0001)
    }

    func testAnExtraOfAFoodCountedInUnitsReopensInItsOwnCount() throws {
        let oreo = try library.add(FoodDraft(name: "Oreo", unit: "unit", baseQuantity: 1, labelCalories: 39.18, price: 2.09, packSize: 1))
        let id = try diet.addExtra(foodID: oreo, .pieces(2), on: date("2026-10-05"))

        let entry = try XCTUnwrap(try diet.entry(of: id))

        XCTAssertEqual(entry.mode, .amount)
        XCTAssertEqual(entry.value, 2, accuracy: 0.0001)
        try diet.updateExtra(id, .amount(3))
        XCTAssertEqual(try day("2026-10-05").extras[0].nutrition.calories, 117.54, accuracy: 0.001)
    }

    func testAnEditedExtraMustBeAboveZeroAndKeepsItsOldAmountWhenRejected() throws {
        let id = try diet.addExtra(foodID: biscuits, .pieces(3), on: date("2026-10-05"))

        XCTAssertThrowsError(try diet.updateExtra(id, .pieces(0))) {
            XCTAssertEqual($0 as? ValidationError, ValidationError("Enter an amount above 0"))
        }
        XCTAssertEqual(try XCTUnwrap(try day("2026-10-05").extras.first).pieces ?? 0, 3, accuracy: 0.0001)
    }

    func testAnExtraThatWasRemovedCannotBeEdited() throws {
        let id = try diet.addExtra(foodID: biscuits, .pieces(3), on: date("2026-10-05"))
        try diet.removeExtra(id)

        XCTAssertNil(try diet.entry(of: id))
        XCTAssertThrowsError(try diet.updateExtra(id, .pieces(4))) {
            XCTAssertEqual($0 as? ValidationError, ValidationError("That extra is no longer there"))
        }
    }

    func testCostAddsUpTheTickedItemsAndTheExtras() throws {
        try eatEverything(on: "2026-10-05")
        try eatEverything(on: "2026-10-06")
        try diet.addExtra(foodID: biscuits, .pieces(4), on: date("2026-10-05"))

        XCTAssertEqual(try day("2026-10-05").cost.amount, 70, accuracy: 0.01)
        XCTAssertEqual(try day("2026-10-06").cost.amount, 67, accuracy: 0.01)
    }

    func testEditingAFoodRecalculatesTheDaysThatUsedIt() throws {
        try eatEverything(on: "2026-10-05")
        XCTAssertEqual(try day("2026-10-05").total.calories, 1000, accuracy: 0.001)
        var draft = try XCTUnwrap(try library.food(oats)).draft
        draft.labelCalories = 300

        try library.update(oats, draft)

        XCTAssertEqual(try day("2026-10-05").total.calories, 1100, accuracy: 0.001)
    }

    func testADayBeforeThePlanHasNoPlanItemsButCanHaveExtras() throws {
        try diet.addExtra(foodID: biscuits, .pieces(4), on: date("2026-09-20"))

        let d = try day("2026-09-20")

        XCTAssertFalse(d.hasPlan)
        XCTAssertTrue(d.meals.isEmpty)
        XCTAssertEqual(d.total.calories, 137.14, accuracy: 0.01)
    }

    func testExtrasOverAWeek() throws {
        try diet.addExtra(foodID: biscuits, .amount(28.5714), on: date("2026-10-05"))
        try diet.addExtra(foodID: oats, .amount(25), on: date("2026-10-07"))
        try diet.addExtra(foodID: oats, .amount(25), on: date("2026-10-07"))
        try diet.addExtra(foodID: oats, .amount(25), on: date("2026-09-20"))

        let week = try diet.extrasSummary(endingOn: date("2026-10-08"), days: 7)

        XCTAssertEqual(week.days, 2)
        XCTAssertEqual(week.nutrition.calories, 137.14 + 200, accuracy: 0.01)
        XCTAssertEqual(week.cost.amount, 3 + 5, accuracy: 0.01)
    }

    func testRecentExtrasListTheLastAmountOfEachFoodNewestFirst() throws {
        try diet.addExtra(foodID: oats, .amount(25), on: date("2026-10-03"))
        try diet.addExtra(foodID: biscuits, .pieces(6), on: date("2026-10-04"))
        try diet.addExtra(foodID: biscuits, .pieces(4), on: date("2026-10-05"))

        let recent = try diet.recentExtras(limit: 5)

        XCTAssertEqual(recent.map(\.foodID), [biscuits, oats])
        XCTAssertEqual(recent[0].pieces, 4)
        XCTAssertEqual(recent[1].amount, 25)
    }

    func testAFoodWithNoPriceMakesTheDaysCostIncomplete() throws {
        let free = try library.add(FoodDraft(name: "Mystery"))
        try diet.addExtra(foodID: free, .amount(10), on: date("2026-10-05"))

        XCTAssertFalse(try day("2026-10-05").cost.isComplete)
        XCTAssertTrue(try day("2026-10-06").cost.isComplete)
    }

    // MARK: Targets

    func testProteinIsAMinimum() throws {
        try DietSettings(db).setProteinMinimum(60)
        try eatEverything(on: "2026-10-05")

        XCTAssertTrue(try day("2026-10-05").targets.proteinMet)

        try diet.setEaten(false, meal: "Brunch", foodID: shake, on: date("2026-10-05"))
        XCTAssertFalse(try day("2026-10-05").targets.proteinMet)
        XCTAssertEqual(try day("2026-10-05").targets.proteinShortBy, 53, accuracy: 0.001)
    }

    private let vault = DietRules(proteinMinimumGrams: 180, fatMinPercent: 20, fatMaxPercent: 35, fatFloorGramsPerKg: 0.8)

    func testFatShouldBe20To35PercentOfCaloriesAndNeverUnderTheFloor() {
        let usual = DietTargets.evaluate(calories: 2839, protein: 0, fat: 70, rules: vault, averageWeightKg: 64.74)
        let lighter = DietTargets.evaluate(calories: 2000, protein: 0, fat: 60, rules: vault, averageWeightKg: 64.74)

        XCTAssertEqual(usual.fatMinimumGrams, 63.089, accuracy: 0.001)
        XCTAssertEqual(usual.fatMaximumGrams, 110.406, accuracy: 0.001)
        XCTAssertEqual(usual.fatMinimumSource, .shareOfCalories)
        XCTAssertEqual(lighter.fatMinimumGrams, 51.792, accuracy: 0.001)
        XCTAssertEqual(lighter.fatMinimumSource, .bodyWeight)
        XCTAssertEqual(lighter.fatMaximumGrams, 77.778, accuracy: 0.001)
    }

    func testBeforeAnythingIsTickedTheFatRangeComesFromThePlan() throws {
        let planned = try day("2026-11-19")

        XCTAssertEqual(planned.planTargets.fatMinimumGrams, 1000 * 0.20 / 9, accuracy: 0.001)
        XCTAssertEqual(planned.planTargets.fatMaximumGrams, 1000 * 0.35 / 9, accuracy: 0.001)
        XCTAssertEqual(planned.targets.fatMaximumGrams, 1000 * 0.35 / 9, accuracy: 0.001, "the judged range is the plan's, even before anything is ticked")
        XCTAssertEqual(planned.total.calories, 0, accuracy: 0.001)
    }

    func testExtraFoodRaisesWhatWasEatenButNeverMovesTheFatRange() throws {
        try eatEverything(on: "2026-10-05")
        let before = try day("2026-10-05").targets
        try diet.addExtra(foodID: biscuits, .pieces(10), on: date("2026-10-05"))

        let after = try day("2026-10-05")

        XCTAssertGreaterThan(after.total.calories, 1000)
        XCTAssertEqual(after.targets.fatMinimumGrams, before.fatMinimumGrams, accuracy: 0.001)
        XCTAssertEqual(after.targets.fatMaximumGrams, before.fatMaximumGrams, accuracy: 0.001)
        XCTAssertEqual(after.targets.fatMaximumGrams, 1000 * 0.35 / 9, accuracy: 0.001)
    }

    func testWithNoPlannedCaloriesTheRangeFallsBackToWhatWasEaten() throws {
        try diet.addExtra(foodID: biscuits, .pieces(10), on: date("2026-09-20"))

        let d = try day("2026-09-20")

        XCTAssertEqual(d.planned.calories, 0, accuracy: 0.001)
        XCTAssertEqual(d.targets.fatMaximumGrams, d.total.calories * 0.35 / 9, accuracy: 0.001)
    }

    func testFatUnderOrOverTheRangeIsFlagged() {
        func targets(_ fat: Double) -> DietTargets { DietTargets.evaluate(calories: 2839, protein: 0, fat: fat, rules: vault, averageWeightKg: 64.74) }

        XCTAssertEqual([targets(49).fatUnder, targets(49).fatOver], [true, false])
        XCTAssertEqual([targets(80).fatUnder, targets(80).fatOver], [false, false])
        XCTAssertEqual([targets(120).fatUnder, targets(120).fatOver], [false, true])
    }

    func testWithNoWeighInsThereIsOnlyTheShareOfCalories() {
        let targets = DietTargets.evaluate(calories: 3000, protein: 0, fat: 10, rules: vault, averageWeightKg: nil)

        XCTAssertNil(targets.fatFloorGrams)
        XCTAssertEqual(targets.fatMinimumGrams, 66.667, accuracy: 0.001)
        XCTAssertEqual(targets.fatMaximumGrams, 116.667, accuracy: 0.001)
    }

    func testTheFloorUsesTheSevenDayAverageWeighIn() throws {
        for offset in 0..<7 { try db.addBodyWeight(on: date("2026-10-05").adding(days: -offset).string, kg: offset == 0 ? 65 : 64) }
        try db.addBodyWeight(on: "2026-09-20", kg: 90)

        let floor = try XCTUnwrap(try day("2026-10-05").targets.fatFloorGrams)

        XCTAssertEqual(floor, (64 * 6 + 65) / 7 * 0.8, accuracy: 0.001)
    }

    func testMealLineItemsSortDescendingByCaloriesWithZeroCalorieSupplementsAtBottom() throws {
        let lowFood = try library.add(FoodDraft(name: "Berries", baseQuantity: 100, labelCalories: 60))
        let zeroCap = try library.add(FoodDraft(name: "Omega-3 Capsule", kind: .supplement, unit: "capsule", baseQuantity: 1, labelCalories: 0))
        let midFood = try library.add(FoodDraft(name: "Eggs", baseQuantity: 100, labelCalories: 310))

        // Insert in ascending / scrambled order into Dinner: zeroCap (0), lowFood (60), midFood (310), shake (800)
        let d = date("2026-10-10")
        try plans.addItem(foodID: zeroCap, quantity: 1, meal: "Dinner", from: d)
        try plans.addItem(foodID: lowFood, quantity: 100, meal: "Dinner", from: d)
        try plans.addItem(foodID: midFood, quantity: 100, meal: "Dinner", from: d)
        try plans.addItem(foodID: shake, quantity: 1, meal: "Dinner", from: d)

        let dinner = try XCTUnwrap(try diet.day(d).meals.first { $0.name == "Dinner" })
        XCTAssertEqual(dinner.lines.map(\.name), ["Shake", "Eggs", "Berries", "Omega-3 Capsule"])
    }

    func testSmartMealTimePromptTriggersAtOneHourDifferenceAndLogsSilentlyWhenClose() {
        let early = MealTimePromptEvaluator.evaluate(mealName: "Brunch", currentHm: "09:30", defaultHm: "12:30", thresholdMinutes: 60)
        XCTAssertNotNil(early)
        XCTAssertEqual(early?.isEarlier, true)
        XCTAssertEqual(early?.diffMinutes, 180)
        XCTAssertTrue(early?.message.contains("09:30") == true)
        XCTAssertTrue(early?.message.contains("12:30") == true)

        let close = MealTimePromptEvaluator.evaluate(mealName: "Brunch", currentHm: "12:05", defaultHm: "12:30", thresholdMinutes: 60)
        XCTAssertNil(close)
    }
}
