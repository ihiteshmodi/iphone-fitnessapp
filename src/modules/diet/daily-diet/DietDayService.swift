import Foundation

public struct MealTimePrompt: Equatable, Sendable {
    public let mealName: String
    public let currentHm: String
    public let defaultHm: String
    public let diffMinutes: Int
    public let isEarlier: Bool

    public var message: String {
        let hrs = Double(abs(diffMinutes)) / 60.0
        let hrsTxt = abs(hrs - hrs.rounded()) < 0.15 ? "\(Int(hrs.rounded()))" : String(format: "%.1f", hrs)
        let dir = isEarlier ? "earlier" : "later"
        return "You're logging \(mealName) ~\(hrsTxt) hours \(dir) than your default time (\(defaultHm)). Log at current time (\(currentHm)) or default time (\(defaultHm))?"
    }
}

public enum MealTimePromptEvaluator {
    public static func evaluate(mealName: String, currentHm: String, defaultHm: String, thresholdMinutes: Int = 60) -> MealTimePrompt? {
        guard let curMin = parseHm(currentHm), let defMin = parseHm(defaultHm) else { return nil }
        let diff = curMin - defMin
        guard abs(diff) >= max(1, thresholdMinutes) else { return nil }
        return MealTimePrompt(
            mealName: mealName,
            currentHm: currentHm,
            defaultHm: defaultHm,
            diffMinutes: abs(diff),
            isEarlier: diff < 0
        )
    }

    private static func parseHm(_ hm: String) -> Int? {
        let parts = hm.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return parts[0] * 60 + parts[1]
    }
}

/// Adds up what was eaten on a day: the plan in force (ticked items, items that are on their cycle) plus extras,
/// measured against the diet rules. Nutrition and cost are always worked out from the current foods.
public final class DietDayService {
    private let db: Database
    private let library: FoodLibrary
    private let plans: DietPlanService
    private let settings: DietSettings

    public init(_ db: Database) {
        self.db = db
        library = FoodLibrary(db)
        plans = DietPlanService(db)
        settings = DietSettings(db)
    }

    // MARK: Read

    public func day(_ date: ISODate) throws -> DietDay {
        let book = try library.book()
        let training = try plans.trainingWeekdays()
        let rules = try settings.load()
        return try buildDay(date, book: book, training: training, rules: rules)
    }

    private func buildDay(_ date: ISODate, book: FoodBook, training: Set<Int>, rules: DietRules) throws -> DietDay {
        let plan = try plans.plan(inForceOn: date)
        let ticked = Set(try db.query("SELECT meal, food_id FROM diet_day_ticks WHERE day = ?", [.text(date.string)]).map { "\($0.text("meal"))|\($0.int("food_id"))" })
        let mealTimes = Dictionary(uniqueKeysWithValues: try db.query("SELECT meal, ate_at FROM diet_meal_times WHERE day = ?", [.text(date.string)]).map { ($0.text("meal"), $0.text("ate_at")) })

        var meals: [DietMeal] = []
        for meal in plan?.meals ?? [] {
            let builtLines = try meal.items.map { item -> DietLine in
                let food = try require(book.food(item.foodID))
                let cycle = item.cycle.state(on: date, trainingWeekdays: training)
                let state: DietItemState = !cycle.isOn ? .offCycle(backOn: cycle.nextChange)
                    : ticked.contains("\(item.meal)|\(item.foodID)") ? .eaten : .notEaten
                return DietLine(meal: item.meal, foodID: item.foodID, name: food.name, unit: food.unit, quantity: item.quantity, state: state,
                                nutrition: try book.nutrition(of: item.foodID, quantity: item.quantity),
                                cost: try book.cost(of: item.foodID, quantity: item.quantity),
                                cycle: item.cycle == .daily ? nil : cycle,
                                profile: try book.profile(of: item.foodID, quantity: item.quantity),
                                kind: food.kind,
                                glycemicLoad: try book.glycemicLoad(of: item.foodID, quantity: item.quantity))
            }
            let lines = builtLines.enumerated()
                .sorted { a, b in
                    let calA = a.element.nutrition.calories
                    let calB = b.element.nutrition.calories
                    if abs(calA - calB) > 1e-6 { return calA > calB }
                    return a.offset < b.offset
                }
                .map(\.element)
            meals.append(DietMeal(name: meal.name, lines: lines, ateAt: mealTimes[meal.name]))
        }

        let extras = try extras(on: date, book: book)
        let lines = meals.flatMap(\.lines)
        let eaten = lines.filter { $0.state == .eaten }
        let isOn = lines.filter { if case .offCycle = $0.state { return false } else { return true } }

        let extrasNutrition = extras.reduce(Nutrition.zero) { $0 + $1.nutrition }
        let eatenNutrition = eaten.reduce(Nutrition.zero) { $0 + $1.nutrition }
        let total = eatenNutrition + extrasNutrition
        let weight = try averageWeightKg(on: date)
        let planned = isOn.reduce(Nutrition.zero) { $0 + $1.nutrition }
        // Fat is judged against the plan's own baseline, so extras raise what was eaten without moving the range.
        let targets = DietTargets.evaluate(calories: total.calories, rangeCalories: planned.calories > 0 ? planned.calories : nil,
                                           protein: total.protein, fat: total.fat, rules: rules, averageWeightKg: weight)
        let planTargets = DietTargets.evaluate(calories: planned.calories, protein: planned.protein, fat: planned.fat, rules: rules, averageWeightKg: weight)
        return DietDay(date: date, hasPlan: plan != nil, meals: meals, extras: extras,
                       planned: planned,
                       plannedCount: isOn.count, eatenCount: eaten.count, eatenNutrition: eatenNutrition,
                       extrasNutrition: extrasNutrition, total: total,
                       cost: (eaten.map(\.cost) + extras.map(\.cost)).reduce(Cost.free, +), targets: targets, planTargets: planTargets)
    }

    /// Extras eaten in the `days` days ending at `end`; `days` in the result counts the days that have any.
    public func extrasSummary(endingOn end: ISODate, days count: Int) throws -> ExtrasSummary {
        let book = try library.book()
        let rows = try db.query("SELECT day, food_id, amount FROM diet_extras WHERE day BETWEEN ? AND ?",
                                [.text(end.adding(days: -(count - 1)).string), .text(end.string)])
        var nutrition = Nutrition.zero
        var cost = Cost.free
        for row in rows {
            nutrition = nutrition + (try book.nutrition(of: row.int("food_id"), quantity: row.double("amount")))
            cost = cost + (try book.cost(of: row.int("food_id"), quantity: row.double("amount")))
        }
        return ExtrasSummary(days: Set(rows.map { $0.text("day") }).count, nutrition: nutrition, cost: cost)
    }

    /// The last amount eaten of each food, newest first, so a usual extra is one tap.
    public func recentExtras(limit: Int = 5) throws -> [RecentExtra] {
        try db.query("""
            SELECT e.food_id, f.name, e.amount, e.pieces FROM diet_extras e JOIN foods f ON f.id = e.food_id
            WHERE e.id = (SELECT MAX(id) FROM diet_extras WHERE food_id = e.food_id)
            ORDER BY e.id DESC LIMIT ?
            """, [.int(Int64(limit))]).map {
            RecentExtra(foodID: $0.int("food_id"), name: $0.text("name"), amount: $0.double("amount"), pieces: $0.optionalDouble("pieces"))
        }
    }

    // MARK: Write

    /// Ticking records that the item was eaten on this day; unticking removes that record.
    public func setEaten(_ eaten: Bool, meal: String, foodID: Int, on date: ISODate) throws {
        guard try plans.plan(inForceOn: date)?.items.contains(where: { $0.meal == meal && $0.foodID == foodID }) == true else {
            throw ValidationError("That item is not in the plan")
        }
        try setTick(eaten, meal: meal, foodID: foodID, on: date)
    }

    /// Ticks or unticks every item of a meal that is on today. Items that are off their cycle are left alone.
    public func setMealEaten(_ eaten: Bool, meal: String, on date: ISODate, ateAt: String? = nil) throws {
        let items = (try plans.plan(inForceOn: date)?.items ?? []).filter { $0.meal == meal }
        guard !items.isEmpty else { throw ValidationError("That meal is not in the plan") }
        let training = try plans.trainingWeekdays()
        let resolvedHm: String? = try ateAt.map { try AppDefaultsStore.validHm($0) }
            ?? (eaten ? (try mealAteAt(meal, on: date) ?? AppDefaultsStore(db).defaultMealTime(forMeal: meal)) : nil)
        try db.transaction {
            for item in items where item.cycle.isOn(on: date, trainingWeekdays: training) {
                try setTick(eaten, meal: meal, foodID: item.foodID, on: date, ateAt: resolvedHm)
            }
            if eaten, let resolvedHm {
                try db.execute("INSERT INTO diet_meal_times (day, meal, ate_at) VALUES (?, ?, ?) ON CONFLICT(day, meal) DO UPDATE SET ate_at = excluded.ate_at",
                               [.text(date.string), .text(meal), .text(resolvedHm)])
            } else if !eaten {
                try db.execute("DELETE FROM diet_meal_times WHERE day = ? AND meal = ?", [.text(date.string), .text(meal)])
            }
        }
    }

    /// Retroactively confirms a past day's meal: pre-fills that meal's configurable default eating time (never the morning-after tick clock) unless `ateAtOverride` is given.
    public func confirmRetroactiveMeal(_ meal: String, on date: ISODate, confirmedOn: ISODate, ateAtOverride: String? = nil) throws {
        let targetHm = try ateAtOverride.map { try AppDefaultsStore.validHm($0) }
            ?? AppDefaultsStore(db).defaultMealTime(forMeal: meal)
        try setMealEaten(true, meal: meal, on: date, ateAt: targetHm)
    }

    public func setMealAteAt(_ hm: String?, meal: String, on date: ISODate) throws {
        if let hm {
            let valid = try AppDefaultsStore.validHm(hm)
            try db.transaction {
                try db.execute("INSERT INTO diet_meal_times (day, meal, ate_at) VALUES (?, ?, ?) ON CONFLICT(day, meal) DO UPDATE SET ate_at = excluded.ate_at",
                               [.text(date.string), .text(meal), .text(valid)])
                try db.execute("UPDATE diet_day_ticks SET ate_at = ? WHERE day = ? AND meal = ?",
                               [.text(valid), .text(date.string), .text(meal)])
            }
        } else {
            try db.transaction {
                try db.execute("DELETE FROM diet_meal_times WHERE day = ? AND meal = ?", [.text(date.string), .text(meal)])
                try db.execute("UPDATE diet_day_ticks SET ate_at = NULL WHERE day = ? AND meal = ?", [.text(date.string), .text(meal)])
            }
        }
    }

    public func mealAteAt(_ meal: String, on date: ISODate) throws -> String? {
        if let explicit = try db.query("SELECT ate_at FROM diet_meal_times WHERE day = ? AND meal = ?", [.text(date.string), .text(meal)]).first?.optionalText("ate_at") {
            return explicit
        }
        return try db.query("SELECT ate_at FROM diet_day_ticks WHERE day = ? AND meal = ? AND ate_at IS NOT NULL LIMIT 1",
                            [.text(date.string), .text(meal)]).first?.optionalText("ate_at")
    }

    private func setTick(_ eaten: Bool, meal: String, foodID: Int, on date: ISODate, ateAt: String? = nil) throws {
        if eaten {
            let fallbackHm = try ateAt ?? mealAteAt(meal, on: date) ?? AppDefaultsStore(db).defaultMealTime(forMeal: meal)
            try db.execute("INSERT INTO diet_day_ticks (day, meal, food_id, ate_at) VALUES (?, ?, ?, ?) ON CONFLICT(day, meal, food_id) DO UPDATE SET ate_at = COALESCE(excluded.ate_at, diet_day_ticks.ate_at)",
                           [.text(date.string), .text(meal), .int(Int64(foodID)), .optional(fallbackHm)])
        } else {
            try db.execute("DELETE FROM diet_day_ticks WHERE day = ? AND meal = ? AND food_id = ?", [.text(date.string), .text(meal), .int(Int64(foodID))])
        }
    }

    /// How far back the app asks about meals left unticked.
    public static let unconfirmedLookbackDays = 7

    /// Meals of the last days before `today` with nothing ticked, newest day first, in meal order within a day.
    /// Break days, days whose calories were typed by hand, and meals answered "skipped" are never asked about.
    public func unconfirmedMeals(before today: ISODate) throws -> [UnconfirmedMeal] {
        let breaks = try BreakModeService(db).periods()
        let book = try library.book()
        let training = try plans.trainingWeekdays()
        let rules = try settings.load()
        let startDay = today.adding(days: -Self.unconfirmedLookbackDays)
        let manualDays = Set(try db.query(
            "SELECT logged_on FROM calorie_entries WHERE logged_on >= ? AND logged_on < ?",
            [.text(startDay.string), .text(today.string)]
        ).map { $0.text("logged_on") })
        var found: [UnconfirmedMeal] = []
        for offset in 1...Self.unconfirmedLookbackDays {
            let date = today.adding(days: -offset)
            guard !breaks.contains(where: { $0.contains(date) }),
                  !manualDays.contains(date.string) else { continue }
            let skipped = Set(try db.query("SELECT meal FROM diet_meal_skips WHERE day = ?", [.text(date.string)]).map { $0.text("meal") })
            for meal in try buildDay(date, book: book, training: training, rules: rules).meals where meal.canTick && meal.tickState == .none && !skipped.contains(meal.name) {
                found.append(UnconfirmedMeal(date: date, meal: meal.name))
            }
        }
        return found
    }

    public func markMealSkipped(_ meal: String, on date: ISODate) throws {
        try db.execute("INSERT OR IGNORE INTO diet_meal_skips (day, meal) VALUES (?, ?)", [.text(date.string), .text(meal)])
    }

    /// Calories-only quick add uses this food: 1 calorie per unit, so the amount is the calories.
    public static let quickCaloriesName = "Quick calories"

    @discardableResult
    public func addExtra(foodID: Int, _ input: PortionInput, on date: ISODate, details: ExtraDetails = ExtraDetails()) throws -> Int {
        guard let food = try library.food(foodID) else { throw ValidationError("That food is not in the library") }
        let portion = try Portions.portion(of: food, input)
        let validAteAt = try details.ateAt.map { try AppDefaultsStore.validHm($0) }
        try db.execute("INSERT INTO diet_extras (day, food_id, amount, pieces, label, time_tag, ate_at, note) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                       [.text(date.string), .int(Int64(foodID)), .double(portion.amount), .optional(portion.pieces),
                        .optional(details.label), .optional(details.time?.rawValue), .optional(validAteAt), .optional(details.note)])
        return db.lastInsertRowID
    }

    public func updateExtraDetails(_ id: Int, _ details: ExtraDetails) throws {
        let validAteAt = try details.ateAt.map { try AppDefaultsStore.validHm($0) }
        try db.execute("UPDATE diet_extras SET label = ?, time_tag = ?, ate_at = ?, note = ? WHERE id = ?",
                       [.optional(details.label), .optional(details.time?.rawValue), .optional(validAteAt), .optional(details.note), .int(Int64(id))])
    }

    /// Food without a label: weigh it and log it against a preset whose unit stands for a weight (a batch of 10 g).
    @discardableResult
    public func quickAddByWeight(presetID: Int, grams: Double, on date: ISODate, details: ExtraDetails) throws -> Int {
        guard let preset = try library.food(presetID) else { throw ValidationError("That food is not in the library") }
        guard let gramsPerUnit = preset.draft.estimateGrams else { throw ValidationError("\(preset.name) is not set up for quick add by weight") }
        guard grams.isFinite, grams > 0 else { throw ValidationError("Enter an amount above 0") }
        return try addExtra(foodID: presetID, .amount(grams / gramsPerUnit * preset.draft.baseQuantity), on: date, details: details)
    }

    @discardableResult
    public func quickAddCalories(_ calories: Double, on date: ISODate, details: ExtraDetails) throws -> Int {
        try addExtra(foodID: try quickCaloriesFoodID(), .amount(calories), on: date, details: details)
    }

    private func quickCaloriesFoodID() throws -> Int {
        if let existing = try library.food(named: Self.quickCaloriesName) { return existing.id }
        return try library.add(FoodDraft(name: Self.quickCaloriesName, unit: "kcal", baseQuantity: 1, labelCalories: 1,
                                         notes: "Used by quick add when only the calories are known"))
    }

    /// The extra as the edit sheet reopens it. Pieces when it is a whole number of pieces, otherwise the food's own amount
    /// (grams, or the unit it is counted in). Nil when the extra is gone.
    public func entry(of id: Int) throws -> ExtraEntry? {
        guard let row = try db.query("SELECT day, food_id, amount, pieces, label, time_tag, ate_at, note FROM diet_extras WHERE id = ?",
                                     [.int(Int64(id))]).first,
              let day = ISODate(row.text("day")) else { return nil }
        let foodID = row.int("food_id")
        let amount = row.double("amount")
        let details = Self.details(row)
        if let pieces = row.optionalDouble("pieces"), abs(pieces - pieces.rounded()) < 0.01, pieces.rounded() >= 1,
           let food = try library.food(foodID), Portions.modes(for: food).contains(.pieces) {
            return ExtraEntry(id: id, foodID: foodID, date: day, mode: .pieces, value: pieces.rounded(), details: details)
        }
        return ExtraEntry(id: id, foodID: foodID, date: day, mode: .amount, value: amount, details: details)
    }

    public func updateExtra(_ id: Int, _ input: PortionInput) throws {
        guard let row = try db.query("SELECT food_id FROM diet_extras WHERE id = ?", [.int(Int64(id))]).first,
              let food = try library.food(row.int("food_id")) else { throw ValidationError("That extra is no longer there") }
        let portion = try Portions.portion(of: food, input)
        try db.execute("UPDATE diet_extras SET amount = ?, pieces = ? WHERE id = ?", [.double(portion.amount), .optional(portion.pieces), .int(Int64(id))])
    }

    public func removeExtra(_ id: Int) throws {
        try db.execute("DELETE FROM diet_extras WHERE id = ?", [.int(Int64(id))])
    }

    // MARK: Private

    private func extras(on date: ISODate, book: FoodBook) throws -> [DietExtra] {
        try db.query("SELECT id, food_id, amount, pieces, label, time_tag, ate_at, note FROM diet_extras WHERE day = ? ORDER BY id",
                     [.text(date.string)]).map { row in
            let food = try require(book.food(row.int("food_id")))
            return DietExtra(id: row.int("id"), foodID: food.id, name: food.name, unit: food.unit, amount: row.double("amount"),
                             pieces: row.optionalDouble("pieces"),
                             nutrition: try book.nutrition(of: food.id, quantity: row.double("amount")),
                             cost: try book.cost(of: food.id, quantity: row.double("amount")),
                             details: Self.details(row),
                             profile: try book.profile(of: food.id, quantity: row.double("amount")))
        }
    }

    /// The mean of the 7 days of weigh-ins ending at the newest weigh-in on or before the day.
    private func averageWeightKg(on date: ISODate) throws -> Double? {
        guard let latest = try db.query("SELECT MAX(measured_on) AS latest FROM body_weights WHERE measured_on <= ?", [.text(date.string)]).first?
            .optionalText("latest"), let end = ISODate(latest) else { return nil }
        return try db.query("SELECT AVG(weight_kg) AS average FROM body_weights WHERE measured_on BETWEEN ? AND ?",
                            [.text(end.adding(days: -6).string), .text(end.string)]).first?.optionalDouble("average")
    }

    private static func details(_ row: Row) -> ExtraDetails {
        ExtraDetails(label: row.optionalText("label"), time: row.optionalText("time_tag").flatMap(ExtraTime.init(rawValue:)),
                     ateAt: row.optionalText("ate_at"), note: row.optionalText("note"))
    }

    private func require(_ food: Food?) throws -> Food {
        guard let food else { throw ValidationError("That food is not in the library") }
        return food
    }
}
