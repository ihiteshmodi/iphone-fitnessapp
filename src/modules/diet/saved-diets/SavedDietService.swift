import Foundation

public struct SavedDiet: Equatable, Identifiable {
    public let id: Int
    public let name: String
    public let savedOn: ISODate
    public let meals: [PlanMeal]
    /// Every item at its full quantity, cycles ignored: what the diet gives on a day everything is on.
    public let nutrition: Nutrition
    /// True when the plan in force on the day asked about has exactly these items.
    public let isInForce: Bool

    public var mealCount: Int { meals.count }
    public var itemCount: Int { meals.reduce(0) { $0 + $1.items.count } }
}

public struct SavedDietItemDetail: Equatable, Identifiable {
    public let id: Int
    public let foodID: Int
    public let name: String
    public let quantity: Double
    public let unit: String
    public let nutrition: Nutrition
    public let cycleSummary: String?
}

public struct SavedDietMealDetail: Equatable, Identifiable {
    public var id: String { name }
    public let name: String
    public let nutrition: Nutrition
    public let items: [SavedDietItemDetail]
}

public struct SavedDietDetail: Equatable, Identifiable {
    public var id: Int { diet.id }
    public let diet: SavedDiet
    public let meals: [SavedDietMealDetail]
    public let effectiveCalories: Double
}

/// Whole diets kept under a name. Using one copies it into the plan from a date, like any other plan change.
public final class SavedDietService {
    private let db: Database
    private let plans: DietPlanService
    private let library: FoodLibrary

    public init(_ db: Database) {
        self.db = db
        plans = DietPlanService(db)
        library = FoodLibrary(db)
    }

    /// By name.
    public func all(inForceOn day: ISODate) throws -> [SavedDiet] {
        let current = try plans.plan(inForceOn: day).map { Self.signature($0.items) }
        let book = try library.book()
        return try db.query("SELECT id, name, saved_on FROM saved_diets ORDER BY name COLLATE NOCASE").compactMap { row in
            guard let savedOn = ISODate(row.text("saved_on")) else { return nil }
            let items = try self.items(of: row.int("id"))
            let nutrition = try items.reduce(Nutrition.zero) { $0 + (try book.nutrition(of: $1.foodID, quantity: $1.quantity)) }
            return SavedDiet(id: row.int("id"), name: row.text("name"), savedOn: savedOn,
                             meals: DietPlan(effectiveFrom: savedOn, items: items).meals, nutrition: nutrition,
                             isInForce: current == Self.signature(items))
        }
    }

    public func detail(of id: Int, inForceOn day: ISODate) throws -> SavedDietDetail? {
        guard let diet = try all(inForceOn: day).first(where: { $0.id == id }) else { return nil }
        let book = try library.book()
        let detailedMeals: [SavedDietMealDetail] = try diet.meals.map { meal in
            let itemDetails: [SavedDietItemDetail] = try meal.items.map { item in
                let food = book.food(item.foodID)
                let nutrition = try book.nutrition(of: item.foodID, quantity: item.quantity)
                let cycleText = item.cycle == .daily ? nil : CyclePresentation.summary(item.cycle)
                return SavedDietItemDetail(
                    id: item.id,
                    foodID: item.foodID,
                    name: food?.name ?? "Food",
                    quantity: item.quantity,
                    unit: food?.unit ?? "g",
                    nutrition: nutrition,
                    cycleSummary: cycleText)
            }
            let sortedDetails = itemDetails.enumerated()
                .sorted { a, b in
                    if abs(a.element.nutrition.calories - b.element.nutrition.calories) > 1e-6 {
                        return a.element.nutrition.calories > b.element.nutrition.calories
                    }
                    return a.offset < b.offset
                }
                .map(\.element)
            let mealNutrition = sortedDetails.reduce(Nutrition.zero) { $0 + $1.nutrition }
            return SavedDietMealDetail(name: meal.name, nutrition: mealNutrition, items: sortedDetails)
        }
        let effective = DigestionCost(diet.nutrition).effective(of: diet.nutrition.calories)
        return SavedDietDetail(diet: diet, meals: detailedMeals, effectiveCalories: effective)
    }

    @discardableResult
    public func saveCurrent(as name: String, on day: ISODate) throws -> Int {
        let name = try validName(name, except: nil)
        guard let plan = try plans.plan(inForceOn: day), !plan.items.isEmpty else {
            throw ValidationError("There is no diet plan on that day to save")
        }
        return try db.transaction {
            try db.execute("INSERT INTO saved_diets (name, saved_on) VALUES (?, ?)", [.text(name), .text(day.string)])
            let id = db.lastInsertRowID
            for (index, item) in plan.items.enumerated() {
                let c = item.cycle.columns
                try db.execute("""
                    INSERT INTO saved_diet_items (diet_id, meal, position, food_id, quantity, cycle_mode, cycle_on, cycle_off, cycle_start, cycle_weekdays)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, [.int(Int64(id)), .text(item.meal), .int(Int64(index + 1)), .int(Int64(item.foodID)), .double(item.quantity),
                          .text(c.mode), .optional(c.on), .optional(c.off), .optional(c.start), .optional(c.weekdays)])
            }
            return id
        }
    }

    /// The plan from `day` becomes this diet; earlier days keep theirs.
    public func use(_ id: Int, from day: ISODate) throws {
        guard try !db.query("SELECT 1 FROM saved_diets WHERE id = ?", [.int(Int64(id))]).isEmpty else {
            throw ValidationError("That saved diet is no longer there")
        }
        try db.transaction {
            try db.execute("INSERT OR IGNORE INTO diet_plans (effective_from) VALUES (?)", [.text(day.string)])
            try db.execute("DELETE FROM diet_plan_items WHERE plan_from = ?", [.text(day.string)])
            try db.execute("""
                INSERT INTO diet_plan_items (plan_from, meal, position, food_id, quantity, cycle_mode, cycle_on, cycle_off, cycle_start, cycle_weekdays)
                SELECT ?, meal, position, food_id, quantity, cycle_mode, cycle_on, cycle_off, cycle_start, cycle_weekdays
                FROM saved_diet_items WHERE diet_id = ? ORDER BY position
                """, [.text(day.string), .int(Int64(id))])
        }
    }

    public func rename(_ id: Int, to name: String) throws {
        let name = try validName(name, except: id)
        try db.execute("UPDATE saved_diets SET name = ? WHERE id = ?", [.text(name), .int(Int64(id))])
    }

    public func delete(_ id: Int) throws {
        try db.execute("DELETE FROM saved_diets WHERE id = ?", [.int(Int64(id))])
    }

    @discardableResult
    public func addItem(toDiet dietId: Int, meal: String, foodID: Int, quantity: Double, cycle: CycleRule = .daily) throws -> Int {
        guard try !db.query("SELECT 1 FROM saved_diets WHERE id = ?", [.int(Int64(dietId))]).isEmpty else {
            throw ValidationError("That saved diet is no longer there")
        }
        guard try library.food(foodID) != nil else {
            throw ValidationError("That food is not in the library")
        }
        let cleanMeal = meal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanMeal.isEmpty else { throw ValidationError("Give the meal a name") }
        guard quantity.isFinite, quantity > 0 else { throw ValidationError("Enter an amount above 0") }

        let nextPos = (try db.query("SELECT COALESCE(MAX(position), 0) AS p FROM saved_diet_items WHERE diet_id = ?", [.int(Int64(dietId))]).first?.int("p") ?? 0) + 1
        let c = cycle.columns
        try db.execute("""
            INSERT INTO saved_diet_items (diet_id, meal, position, food_id, quantity, cycle_mode, cycle_on, cycle_off, cycle_start, cycle_weekdays)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [
                .int(Int64(dietId)), .text(cleanMeal), .int(Int64(nextPos)), .int(Int64(foodID)), .double(quantity),
                .text(c.mode), .optional(c.on), .optional(c.off), .optional(c.start), .optional(c.weekdays),
            ])
        return db.lastInsertRowID
    }

    public func updateItem(inDiet dietId: Int, itemID: Int, meal: String, quantity: Double, cycle: CycleRule = .daily) throws {
        let cleanMeal = meal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanMeal.isEmpty else { throw ValidationError("Give the meal a name") }
        guard quantity.isFinite, quantity > 0 else { throw ValidationError("Enter an amount above 0") }
        let exists = try !db.query("SELECT 1 FROM saved_diet_items WHERE diet_id = ? AND rowid = ?", [.int(Int64(dietId)), .int(Int64(itemID))]).isEmpty
        guard exists else { throw ValidationError("That item is not in the saved diet") }

        let c = cycle.columns
        try db.execute("""
            UPDATE saved_diet_items
            SET meal = ?, quantity = ?, cycle_mode = ?, cycle_on = ?, cycle_off = ?, cycle_start = ?, cycle_weekdays = ?
            WHERE diet_id = ? AND rowid = ?
            """, [
                .text(cleanMeal), .double(quantity), .text(c.mode), .optional(c.on), .optional(c.off), .optional(c.start), .optional(c.weekdays),
                .int(Int64(dietId)), .int(Int64(itemID)),
            ])
    }

    /// Renames a meal inside one saved diet only; its items keep their place.
    public func renameMeal(_ meal: String, to newName: String, inDiet dietId: Int) throws {
        let target = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { throw ValidationError("Give the meal a name") }
        try db.transaction {
            let meals = try items(of: dietId).map(\.meal)
            guard meals.contains(meal) else { throw ValidationError("That meal is not in the saved diet") }
            if let clash = meals.first(where: { $0 != meal && $0.caseInsensitiveCompare(target) == .orderedSame }) {
                throw ValidationError("\(clash) is already in this diet")
            }
            guard target != meal else { return }
            try db.execute("UPDATE saved_diet_items SET meal = ? WHERE diet_id = ? AND meal = ?", [.text(target), .int(Int64(dietId)), .text(meal)])
            try AppDefaultsStore(db).carryMealDefault(from: meal, to: target)
        }
    }

    public func removeItem(inDiet dietId: Int, itemID: Int) throws {
        try db.execute("DELETE FROM saved_diet_items WHERE diet_id = ? AND rowid = ?", [.int(Int64(dietId)), .int(Int64(itemID))])
    }

    // MARK: Private

    private func validName(_ name: String, except id: Int?) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { throw ValidationError("Give the diet a name") }
        if let clash = try db.query("SELECT id FROM saved_diets WHERE name = ? COLLATE NOCASE", [.text(trimmed)]).first, clash.int("id") != id {
            throw ValidationError("A saved diet with that name already exists")
        }
        return trimmed
    }

    private func items(of id: Int) throws -> [PlanItem] {
        try db.query("SELECT rowid, * FROM saved_diet_items WHERE diet_id = ? ORDER BY position", [.int(Int64(id))]).compactMap { row in
            let columns = CycleColumns(mode: row.text("cycle_mode"), on: row.optionalInt("cycle_on"), off: row.optionalInt("cycle_off"),
                                       start: row.optionalText("cycle_start"), weekdays: row.optionalInt("cycle_weekdays"))
            guard let cycle = try? CycleRule(columns: columns) else { return nil }
            return PlanItem(id: row.int("rowid"), meal: row.text("meal"), foodID: row.int("food_id"), quantity: row.double("quantity"), cycle: cycle)
        }
    }

    private static func signature(_ items: [PlanItem]) -> [String] {
        items.map { item in
            let c = item.cycle.columns
            return "\(item.meal)|\(item.foodID)|\(item.quantity)|\(c.mode)|\(c.on ?? 0)|\(c.off ?? 0)|\(c.start ?? "")|\(c.weekdays ?? 0)"
        }
    }
}
