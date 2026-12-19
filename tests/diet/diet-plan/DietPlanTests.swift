import XCTest
@testable import FitnessCore

final class DietPlanTests: XCTestCase {
    private var db: Database!
    private var library: FoodLibrary!
    private var plans: DietPlanService!
    private var oats = 0
    private var rice = 0
    private var lentils = 0

    override func setUpWithError() throws {
        db = try Database.inMemory()
        library = FoodLibrary(db)
        plans = DietPlanService(db)
        oats = try library.add(FoodDraft(name: "Oats"))
        rice = try library.add(FoodDraft(name: "Rice"))
        lentils = try library.add(FoodDraft(name: "Lentils"))
    }

    private func start(_ day: String, items: [(meal: String, food: Int, quantity: Double)]) throws {
        for item in items { try plans.addItem(foodID: item.food, quantity: item.quantity, meal: item.meal, from: date(day)) }
    }

    private func summary(_ plan: DietPlan?) -> [String] {
        (plan?.meals ?? []).flatMap { meal in meal.items.map { "\(meal.name): \($0.foodID) x \($0.quantity)" } }
    }

    // MARK: What a plan is

    func testAPlanIsAListOfFoodsInMealsInOrder() throws {
        try start("2026-10-01", items: [("Morning", oats, 50), ("Dinner", rice, 150), ("Dinner", lentils, 60)])

        let plan = try XCTUnwrap(try plans.plan(inForceOn: date("2026-10-05")))

        XCTAssertEqual(plan.meals.map(\.name), ["Morning", "Dinner"])
        XCTAssertEqual(summary(plan), ["Morning: \(oats) x 50.0", "Dinner: \(rice) x 150.0", "Dinner: \(lentils) x 60.0"])
    }

    func testThePlanInForceIsTheNewestOneThatStartedOnOrBeforeTheDay() throws {
        try start("2026-10-01", items: [("Morning", oats, 50)])
        try plans.changeItem(meal: "Morning", foodID: oats, from: date("2026-10-20"), quantity: 80)

        XCTAssertEqual(try plans.plan(inForceOn: date("2026-10-19"))?.effectiveFrom, date("2026-10-01"))
        XCTAssertEqual(try plans.plan(inForceOn: date("2026-10-20"))?.effectiveFrom, date("2026-10-20"))
        XCTAssertEqual(try plans.plan(inForceOn: date("2026-10-30"))?.effectiveFrom, date("2026-10-20"))
        XCTAssertNil(try plans.plan(inForceOn: date("2026-09-30")))
    }

    // MARK: Changing from a date

    func testChangingThePlanFromADateNeverRewritesEarlierDays() throws {
        try start("2026-10-01", items: [("Morning", oats, 50)])

        try plans.changeItem(meal: "Morning", foodID: oats, from: date("2026-10-26"), quantity: 80)

        XCTAssertEqual(summary(try plans.plan(inForceOn: date("2026-10-25"))), ["Morning: \(oats) x 50.0"])
        XCTAssertEqual(summary(try plans.plan(inForceOn: date("2026-10-26"))), ["Morning: \(oats) x 80.0"])
    }

    func testAChangeOnTheDateAPlanStartsEditsThatPlanInPlace() throws {
        try start("2026-10-26", items: [("Morning", oats, 50), ("Dinner", rice, 100)])

        try plans.changeItem(meal: "Morning", foodID: oats, from: date("2026-10-26"), quantity: 60)
        try plans.changeItem(meal: "Dinner", foodID: rice, from: date("2026-10-26"), quantity: 120)

        XCTAssertEqual(try plans.startDates(), [date("2026-10-26")])
        XCTAssertEqual(summary(try plans.plan(inForceOn: date("2026-10-26"))), ["Morning: \(oats) x 60.0", "Dinner: \(rice) x 120.0"])
    }

    func testAddingRemovingAndMovingItems() throws {
        try start("2026-10-26", items: [("Morning", oats, 50), ("Dinner", rice, 100)])

        try plans.addItem(foodID: lentils, quantity: 60, meal: "Dinner", from: date("2026-10-26"))
        XCTAssertTrue(summary(try plans.plan(inForceOn: date("2026-10-26"))).contains("Dinner: \(lentils) x 60.0"))

        try plans.removeItem(meal: "Dinner", foodID: lentils, from: date("2026-10-26"))
        XCTAssertFalse(summary(try plans.plan(inForceOn: date("2026-10-26"))).contains("Dinner: \(lentils) x 60.0"))

        try plans.changeItem(meal: "Morning", foodID: oats, from: date("2026-10-26"), moveTo: "Brunch")
        XCTAssertEqual(try XCTUnwrap(try plans.plan(inForceOn: date("2026-10-26"))).meals.map(\.name), ["Dinner", "Brunch"])
    }

    func testAnItemKeepsItsCycleAndACopiedPlanKeepsItToo() throws {
        let cycle = try CycleRule.weeks(on: 2, off: 1, firstMonday: date("2026-10-26"))
        try plans.addItem(foodID: oats, quantity: 1, meal: "Brunch", cycle: cycle, from: date("2026-10-26"))

        try plans.changeItem(meal: "Brunch", foodID: oats, from: date("2026-11-02"), quantity: 2)

        XCTAssertEqual(try plans.plan(inForceOn: date("2026-10-26"))?.items.first?.cycle, cycle)
        XCTAssertEqual(try plans.plan(inForceOn: date("2026-11-02"))?.items.first?.cycle, cycle)
    }

    func testAnItemsCycleCanBeChanged() throws {
        try plans.addItem(foodID: oats, quantity: 1, meal: "Brunch", from: date("2026-10-26"))
        let cycle = CycleRule.weekdays(.weekend)

        try plans.changeItem(meal: "Brunch", foodID: oats, from: date("2026-10-26"), cycle: cycle)

        XCTAssertEqual(try plans.plan(inForceOn: date("2026-10-26"))?.items.first?.cycle, cycle)
    }

    // MARK: Rules

    func testTheSameFoodCannotAppearTwiceInOneMeal() throws {
        try start("2026-10-26", items: [("Morning", oats, 50)])

        XCTAssertThrowsError(try plans.addItem(foodID: oats, quantity: 10, meal: "Morning", from: date("2026-10-26"))) {
            XCTAssertEqual($0 as? ValidationError, ValidationError("Oats is already in Morning"))
        }
        XCTAssertNoThrow(try plans.addItem(foodID: oats, quantity: 10, meal: "Dinner", from: date("2026-10-26")))
    }

    func testRemovingThePlanThatStartsOnADateLetsTheEarlierPlanApplyAgain() throws {
        try start("2026-10-01", items: [("Morning", oats, 50)])
        try plans.changeItem(meal: "Morning", foodID: oats, from: date("2026-10-20"), quantity: 80)

        try plans.removePlan(startingOn: date("2026-10-20"))

        XCTAssertEqual(try plans.plan(inForceOn: date("2026-10-25"))?.effectiveFrom, date("2026-10-01"))
    }

    func testAPlanItemMustBeValid() throws {
        let cases: [(Double, String, Int, String)] = [
            (0, "Morning", oats, "Enter a quantity above 0"),
            (5, "  ", oats, "Give the meal a name"),
            (5, "Morning", 9999, "That food is not in the library"),
        ]
        for (quantity, meal, food, message) in cases {
            XCTAssertThrowsError(try plans.addItem(foodID: food, quantity: quantity, meal: meal, from: date("2026-10-26")), message) {
                XCTAssertEqual($0 as? ValidationError, ValidationError(message))
            }
        }
        XCTAssertEqual(try plans.startDates(), [], "a rejected item leaves no empty plan behind")
    }

    func testChangingAnItemThatIsNotInThePlanIsRejected() throws {
        try start("2026-10-01", items: [("Morning", oats, 50)])

        XCTAssertThrowsError(try plans.changeItem(meal: "Dinner", foodID: oats, from: date("2026-10-26"), quantity: 1)) {
            XCTAssertEqual($0 as? ValidationError, ValidationError("That item is not in the plan"))
        }
        XCTAssertEqual(try plans.startDates(), [date("2026-10-01")], "a rejected change leaves no new plan behind")
    }

    // MARK: Meal order

    func testANewMealCanGoBetweenTwoMealsFromTheDayItIsAdded() throws {
        try start("2026-11-01", items: [("Brunch", oats, 1), ("Dinner", rice, 1)])

        try plans.addItem(foodID: lentils, quantity: 1, meal: "Mid-meal", mealIndex: 1, from: date("2026-11-19"))

        XCTAssertEqual(try plans.plan(inForceOn: date("2026-11-19"))?.meals.map(\.name), ["Brunch", "Mid-meal", "Dinner"])
        XCTAssertEqual(try plans.plan(inForceOn: date("2026-11-18"))?.meals.map(\.name), ["Brunch", "Dinner"])
    }

    func testMealsCanBeMovedKeepingTheirFoodsInOrder() throws {
        try start("2026-11-01", items: [("Brunch", oats, 1), ("Brunch", rice, 1), ("Dinner", lentils, 1)])

        try plans.moveMeal("Dinner", to: 0, from: date("2026-11-19"))

        let moved = try XCTUnwrap(try plans.plan(inForceOn: date("2026-11-19")))
        XCTAssertEqual(moved.meals.map(\.name), ["Dinner", "Brunch"])
        XCTAssertEqual(moved.meals[1].items.map(\.foodID), [oats, rice])
        XCTAssertEqual(try plans.plan(inForceOn: date("2026-11-18"))?.meals.map(\.name), ["Brunch", "Dinner"])
        XCTAssertThrowsError(try plans.moveMeal("Supper", to: 0, from: date("2026-11-19"))) {
            XCTAssertEqual($0 as? ValidationError, ValidationError("That meal is not in the plan"))
        }
    }

    // MARK: Renaming a meal

    func testRenamingAMealKeepsItsItemsAndOnlyChangesDaysFromTheChosenDate() throws {
        try start("2026-11-01", items: [("Brunch", oats, 1), ("Brunch", rice, 2), ("Brunch", lentils, 3), ("Dinner", rice, 4)])
        try DietDayService(db).setEaten(true, meal: "Brunch", foodID: oats, on: date("2026-11-19"))

        try plans.renameMeal("Brunch", to: " Lunch ", from: date("2026-11-19"))

        let renamed = try XCTUnwrap(try plans.plan(inForceOn: date("2026-11-19")))
        XCTAssertEqual(renamed.meals.map(\.name), ["Lunch", "Dinner"])
        XCTAssertEqual(renamed.meals[0].items.map(\.foodID), [oats, rice, lentils])
        XCTAssertEqual(renamed.meals[0].items.map(\.quantity), [1, 2, 3])
        XCTAssertEqual(try plans.plan(inForceOn: date("2026-11-18"))?.meals.map(\.name), ["Brunch", "Dinner"])
        let lunch = try XCTUnwrap(try DietDayService(db).day(date("2026-11-19")).meals.first { $0.name == "Lunch" })
        XCTAssertEqual(lunch.lines.first { $0.foodID == oats }?.state, .eaten)
    }

    func testRenamingAMealCarriesTheMealTimeAndMarksOfTheDayToTheNewName() throws {
        try start("2026-11-01", items: [("Brunch", oats, 1)])
        let day = DietDayService(db)
        try day.setMealAteAt("12:10", meal: "Brunch", on: date("2026-11-19"))
        try day.setMealAteAt("11:55", meal: "Brunch", on: date("2026-11-18"))

        try plans.renameMeal("Brunch", to: "Lunch", from: date("2026-11-19"))

        XCTAssertEqual(try day.mealAteAt("Lunch", on: date("2026-11-19")), "12:10")
        XCTAssertEqual(try day.mealAteAt("Brunch", on: date("2026-11-18")), "11:55", "earlier days keep their own name")
    }

    func testTheDefaultTimeMovesToTheNewNameOnlyWhenItHasNone() throws {
        try start("2026-11-01", items: [("Brunch", oats, 1), ("Dinner", rice, 1)])
        let defaults = AppDefaultsStore(db)
        try defaults.setDefaultMealTime("12:30", forMeal: "Brunch")

        try plans.renameMeal("Brunch", to: "Lunch", from: date("2026-11-19"))

        XCTAssertEqual(try defaults.defaultMealTime(forMeal: "Lunch"), "12:30")
        XCTAssertEqual(try defaults.defaultMealTime(forMeal: "Brunch"), "12:30", "an earlier day still uses the old name")

        try defaults.setDefaultMealTime("19:00", forMeal: "Dinner")
        try defaults.setDefaultMealTime("20:15", forMeal: "Supper")
        try plans.renameMeal("Dinner", to: "Supper", from: date("2026-11-19"))
        XCTAssertEqual(try defaults.defaultMealTime(forMeal: "Supper"), "20:15")
    }

    func testARefusedRenameChangesNothing() throws {
        try start("2026-11-01", items: [("Brunch", oats, 1), ("Dinner", rice, 1)])
        try AppDefaultsStore(db).setDefaultMealTime("12:30", forMeal: "Brunch")
        let cases: [(String, String, String)] = [
            ("Brunch", "  ", "Give the meal a name"),
            ("Brunch", "dinner", "Dinner is already in this plan"),
            ("Snack", "Lunch", "That meal is not in the plan"),
        ]
        for (meal, name, message) in cases {
            XCTAssertThrowsError(try plans.renameMeal(meal, to: name, from: date("2026-11-19")), message) {
                XCTAssertEqual($0 as? ValidationError, ValidationError(message))
            }
        }
        XCTAssertEqual(try plans.startDates(), [date("2026-11-01")])
        XCTAssertEqual(try plans.plan(inForceOn: date("2026-11-19"))?.meals.map(\.name), ["Brunch", "Dinner"])
        XCTAssertEqual(try AppDefaultsStore(db).mealDefaultRows(on: date("2026-11-19")).map(\.name), ["Brunch", "Dinner"])
        XCTAssertEqual(try AppDefaultsStore(db).defaultMealTime(forMeal: "Lunch"), "13:30", "Lunch keeps its built-in time after a refused rename")
    }

    func testOnlyTheCapitalsOfAMealCanBeChanged() throws {
        try start("2026-11-01", items: [("Brunch", oats, 1)])

        try plans.renameMeal("Brunch", to: "brunch", from: date("2026-11-19"))

        XCTAssertEqual(try plans.plan(inForceOn: date("2026-11-19"))?.meals.map(\.name), ["brunch"])
    }
}
