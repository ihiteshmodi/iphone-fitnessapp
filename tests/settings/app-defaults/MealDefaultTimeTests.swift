import XCTest
@testable import FitnessCore

final class MealDefaultTimeTests: XCTestCase {
    private let today = ISODate("2026-12-01")!

    private func seedPlans(_ db: Database) throws {
        let foods = FoodLibrary(db)
        let oats = try foods.add(FoodDraft(name: "Oats", kind: .food, unit: "g", baseQuantity: 100,
                                           protein: 13, carbs: 66, fat: 7, fiber: 10, satFat: 1, sodium: 0))
        let plan = DietPlanService(db)
        for meal in ["Morning", "Pre Workout", "During workout", "Brunch", "Dinner"] {
            try plan.addItem(foodID: oats, quantity: 50, meal: meal, from: today)
        }
        try db.execute("INSERT INTO saved_diets (name, saved_on) VALUES ('Weekend', '2026-12-01')")
        let dietID = try XCTUnwrap(try db.query("SELECT id FROM saved_diets WHERE name = 'Weekend'").first?.int("id"))
        _ = try SavedDietService(db).addItem(toDiet: dietID, meal: "Doremon", foodID: oats, quantity: 40)
        _ = try SavedDietService(db).addItem(toDiet: dietID, meal: "pre-workout", foodID: oats, quantity: 40)
    }

    func testRowsListEveryMealOfActiveDietAndSavedPlansOnceEach() throws {
        let db = try Database.inMemory()
        try seedPlans(db)

        let rows = try AppDefaultsStore(db).mealDefaultRows(on: today)

        XCTAssertEqual(rows.map(\.name), ["Morning", "Pre Workout", "During workout", "Brunch", "Dinner", "Doremon"])
    }

    func testStoredPreHyphenWorkoutDefaultReachesPreWorkoutMealAndPrompt() throws {
        let db = try Database.inMemory()
        let defaults = AppDefaultsStore(db)
        try defaults.setDefaultMealTime("07:00", forMeal: "Pre-Workout")

        for spelling in ["Pre Workout", "pre workout", "PRE-WORKOUT"] {
            XCTAssertEqual(try defaults.defaultMealTime(forMeal: spelling), "07:00", spelling)
        }
        let prompt = try XCTUnwrap(MealTimePromptEvaluator.evaluate(
            mealName: "Pre Workout", currentHm: "09:30", defaultHm: try defaults.defaultMealTime(forMeal: "Pre Workout")))
        XCTAssertEqual(prompt.defaultHm, "07:00")
    }

    func testStoredRowWinsOverBuiltInDefaultEvenWhenSpelledDifferently() throws {
        let db = try Database.inMemory()
        try db.execute("INSERT INTO settings (key, value) VALUES ('app_default.meal_time.pre workout', '07:00')")

        XCTAssertEqual(try AppDefaultsStore(db).defaultMealTime(forMeal: "Pre-Workout"), "07:00")
        XCTAssertEqual(try AppDefaultsStore(db).load().defaultMealTimes.filter { $0.key.lowercased().contains("pre") }.count, 1)
    }

    func testDefaultCanBeSetForDuringWorkoutAndANewMealAndTicksUseIt() throws {
        let db = try Database.inMemory()
        try seedPlans(db)
        let defaults = AppDefaultsStore(db)
        try defaults.setDefaultMealTime("08:10", forMeal: "During workout")
        try defaults.setDefaultMealTime("06:15", forMeal: "Doremon")

        XCTAssertEqual(try defaults.defaultMealTime(forMeal: "During Workout"), "08:10")
        let oats = try XCTUnwrap(try db.query("SELECT id FROM foods LIMIT 1").first?.int("id"))
        try DietPlanService(db).addItem(foodID: oats, quantity: 20, meal: "Doremon", from: today)

        let diet = DietDayService(db)
        try diet.setMealEaten(true, meal: "Doremon", on: today)
        XCTAssertEqual(try diet.mealAteAt("Doremon", on: today), "06:15")
    }

    func testMealsThatNormaliseToTheSameNameShareOneStoredDefault() throws {
        let db = try Database.inMemory()
        let defaults = AppDefaultsStore(db)
        try defaults.setDefaultMealTime("07:00", forMeal: "Pre-Workout")
        try defaults.setDefaultMealTime("07:45", forMeal: "Pre Workout")

        XCTAssertEqual(try defaults.defaultMealTime(forMeal: "pre-workout"), "07:45")
        let stored = try db.query("SELECT key FROM settings WHERE key LIKE 'app_default.meal_time.%'").map { $0.text("key") }
        XCTAssertEqual(stored.filter { $0.lowercased().contains("pre") }.count, 1)
    }

    func testWrongTimeIsRefusedWithTheMealNameAndNothingIsSaved() throws {
        let db = try Database.inMemory()
        let defaults = AppDefaultsStore(db)
        try defaults.setDefaultMealTime("12:30", forMeal: "Brunch")

        XCTAssertThrowsError(try defaults.setDefaultMealTime("25:99", forMeal: "Brunch")) { error in
            XCTAssertEqual((error as? ValidationError)?.message, "Time for Brunch must be HH:MM (00:00–23:59)")
        }
        var snap = try defaults.load()
        snap.defaultMealTimes["Brunch"] = "25:99"
        snap.userName = "Changed"
        XCTAssertThrowsError(try defaults.save(snap))

        let reloaded = try defaults.load()
        XCTAssertEqual(reloaded.defaultMealTimes["Brunch"], "12:30")
        XCTAssertNotEqual(reloaded.userName, "Changed")
    }

    func testMealsOwnStoredTimeStillWinsOverTheDefault() throws {
        let db = try Database.inMemory()
        try seedPlans(db)
        let defaults = AppDefaultsStore(db)
        try defaults.setDefaultMealTime("06:15", forMeal: "Brunch")
        let diet = DietDayService(db)
        try diet.setMealAteAt("08:05", meal: "Brunch", on: today)

        try diet.setMealEaten(true, meal: "Brunch", on: today)

        XCTAssertEqual(try diet.mealAteAt("Brunch", on: today), "08:05")
    }

    func testASavedTimeCanBeRemovedAndABrandNewMealOfTheSameNameUsesTheSavedTimeUntilThen() throws {
        let db = try Database.inMemory()
        let defaults = AppDefaultsStore(db)
        try defaults.setDefaultMealTime("06:15", forMeal: "Doremon")
        try seedPlans(db)

        let before = try XCTUnwrap(try defaults.mealDefaultRows(on: today).first { $0.name == "Doremon" })
        XCTAssertEqual(before.hm, "06:15")
        XCTAssertTrue(before.hasSavedTime)

        try defaults.removeDefaultMealTime(forMeal: "doremon")

        let after = try XCTUnwrap(try defaults.mealDefaultRows(on: today).first { $0.name == "Doremon" })
        XCTAssertEqual(after.hm, try defaults.load().fallbackMealTimeHm)
        XCTAssertFalse(after.hasSavedTime)
    }

    func testSavedTimesOfMealsNotInAnyCurrentPlanAreListedButBuiltInNamesAreNot() throws {
        let db = try Database.inMemory()
        try seedPlans(db)
        let defaults = AppDefaultsStore(db)
        try defaults.setDefaultMealTime("06:15", forMeal: "Old Shake")
        try defaults.setDefaultMealTime("07:00", forMeal: "Pre-Workout")
        try defaults.setDefaultMealTime("11:00", forMeal: "Lunch")

        let unused = try defaults.otherSavedMealTimes(on: today)

        XCTAssertEqual(unused.map(\.name), ["Old Shake"])
        XCTAssertEqual(unused.map(\.hm), ["06:15"])
        try defaults.removeDefaultMealTime(forMeal: "Old Shake")
        XCTAssertEqual(try defaults.otherSavedMealTimes(on: today), [])
        XCTAssertEqual(try defaults.defaultMealTime(forMeal: "Pre Workout"), "07:00", "other saved times stay")
    }

    func testRemovingTheSavedTimeOfABuiltInMealNameBringsBackItsBuiltInTime() throws {
        let db = try Database.inMemory()
        let defaults = AppDefaultsStore(db)
        try defaults.setDefaultMealTime("06:00", forMeal: "Brunch")

        try defaults.removeDefaultMealTime(forMeal: "Brunch")

        XCTAssertEqual(try defaults.defaultMealTime(forMeal: "Brunch"), "12:30")
    }
}
