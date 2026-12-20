import Foundation

public struct FoodDietJsonImportResult: Equatable, Sendable {
    public let foodsCreated: Int
    public let foodsUpdated: Int
    public let recipesUpserted: Int
    public let savedDietsUpserted: Int
    public let activePlanApplied: Bool
}

/// Full-fidelity JSON Export & Import for Foods (macros, 40+ micronutrients, 11 amino acids, fatty acids,
/// functional compounds, GI & computed Glycemic Load, cost/pack metadata, and recipes), Active Diet Plan, and Saved Diets.
public struct FoodImportPreview: Equatable, Sendable {
    public let newNames: [String]
    /// Names that already exist: the owner decides whether the file overrides them or the current data stays.
    public let conflictNames: [String]
    /// The file carries an active diet plan, which is only applied when the owner confirms a start date.
    public let containsActivePlan: Bool
}

/// Which plan a per-plan export covers.
public enum PlanExportSource: Equatable, Sendable {
    case active(on: ISODate)
    case saved(id: Int)
}

public final class FoodDietJsonService {
    private let db: Database

    public init(_ db: Database) {
        self.db = db
    }

    public static func stripMarkdownFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: firstNewline)...])
            }
            if text.hasSuffix("```") {
                text = String(text.dropLast(3))
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    private static func glycemicLoadPerBase(food: Food, book: FoodBook) -> Double? {
        if food.isRecipe {
            let makes = food.draft.recipeMakes ?? 1.0
            guard makes > 0 else { return nil }
            let lines = book.lines[food.id] ?? []
            var totalGl = 0.0
            var anyKnown = false
            for line in lines {
                guard let ing = book.food(line.foodID), let ingGl = glycemicLoadPerBase(food: ing, book: book) else { continue }
                anyKnown = true
                totalGl += ingGl * (line.quantity / max(0.0001, ing.draft.baseQuantity))
            }
            return anyKnown ? pyRound(totalGl / makes, 2) : nil
        }
        guard let gi = food.draft.glycemicIndex else { return nil }
        let netCarbs = max(0.0, food.draft.carbs - food.draft.fiber)
        return pyRound((netCarbs * gi) / 100.0, 2)
    }

    /// One food as the JSON object used by every export: macros, all nutrient groups, glycemic load, cost and recipe ingredients.
    private func foodObject(_ food: Food, book: FoodBook) -> [String: Any] {
        let d = food.draft
        let baseNutrition = (try? book.nutrition(of: food.id, quantity: d.baseQuantity)) ?? food.perBase
        let gl = Self.glycemicLoadPerBase(food: food, book: book)
        let costObj = try? book.cost(of: food.id, quantity: d.baseQuantity)

        var flatNutrients: [String: Double] = [:]
        for (n, v) in d.nutrients {
            flatNutrients[n.rawValue] = v
        }

        var row: [String: Any] = [
            "name": d.name,
            "kind": d.kind.rawValue,
            "unit": d.unit,
            "base_qty": d.baseQuantity,
            "calories_per_base_qty": pyRound(baseNutrition.calories, 2),
            "label_calories": d.labelCalories ?? NSNull(),
            "protein": d.protein,
            "carbs": d.carbs,
            "fat": d.fat,
            "fiber": d.fiber,
            "sat_fat": d.satFat,
            "sodium": d.sodium,
            "glycemic_index": d.glycemicIndex ?? NSNull(),
            "glycemic_load_per_base_qty": gl ?? NSNull(),
            "price": d.price ?? NSNull(),
            "pack_size": d.packSize ?? NSNull(),
            "cost_per_base_qty": (costObj?.isComplete == true) ? pyRound(costObj!.amount, 2) : NSNull(),
            "pieces_per_pack": d.piecesPerPack ?? NSNull(),
            "piece_weight": d.pieceWeight ?? NSNull(),
            "recipe_makes": d.recipeMakes ?? NSNull(),
            "estimate_grams": d.estimateGrams ?? NSNull(),
            "omega3_form": d.omega3Form?.rawValue ?? NSNull(),
            "notes": d.notes ?? NSNull(),
            "nutrients": flatNutrients,
        ]

        row.merge(FoodJsonSchema.sections { d.nutrients[$0] }) { _, section in section }

        if food.isRecipe {
            let lines = book.lines[food.id] ?? []
            row["recipe_ingredients"] = lines.compactMap { line -> [String: Any]? in
                guard let ing = book.food(line.foodID) else { return nil }
                return [
                    "food_name": ing.name,
                    "quantity": line.quantity,
                    "unit": ing.unit,
                ]
            }
        }
        return row
    }

    /// A file with one blank food, built from the same field list the importer checks and the same nutrient list the export writes.
    /// Fill in the food (or add more objects to `foods`) and import it; `_help` and the calculated fields are ignored.
    public func exportFoodTemplateJSON() throws -> Data {
        var help: [String: Any] = [
            "required": FoodJsonSchema.requiredKeys,
            "fields": Dictionary(uniqueKeysWithValues: FoodJsonSchema.fields.map { ($0.key, $0.help) })
                .merging(FoodJsonSchema.sectionHelp) { a, _ in a },
        ]
        help["notes"] = "Add more food objects to \"foods\" to import several foods at once. Remove any field you do not know; a blank is unknown, never 0."
        let payload: [String: Any] = ["schema_version": 1, "_help": help, "foods": [FoodJsonSchema.blankFood()]]
        return try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
    }

    public func exportJSON(on day: ISODate) throws -> Data {
        let lib = FoodLibrary(db)
        let book = try lib.book()
        let allFoods = try lib.foods()

        let foodsJson: [[String: Any]] = allFoods.map { foodObject($0, book: book) }

        // Active diet plan as of `day`
        var activePlanObj: Any = NSNull()
        if let planFrom = try db.query(
            "SELECT MAX(effective_from) AS ef FROM diet_plans WHERE effective_from <= ?",
            [.text(day.string)]
        ).first?.optionalText("ef") {
            let itemRows = try db.query("""
                SELECT i.meal, i.position, f.name AS food_name, i.quantity, i.cycle_mode, i.cycle_on, i.cycle_off, i.cycle_start, i.cycle_weekdays
                FROM diet_plan_items i
                JOIN foods f ON f.id = i.food_id
                WHERE i.plan_from = ?
                ORDER BY i.position ASC, i.id ASC
                """, [.text(planFrom)])
            let items: [[String: Any]] = itemRows.map { r in
                [
                    "meal": r.text("meal"),
                    "position": r.int("position"),
                    "food_name": r.text("food_name"),
                    "quantity": r.double("quantity"),
                    "cycle_mode": r.text("cycle_mode"),
                    "cycle_on": r.optionalInt("cycle_on") ?? NSNull(),
                    "cycle_off": r.optionalInt("cycle_off") ?? NSNull(),
                    "cycle_start": r.optionalText("cycle_start") ?? NSNull(),
                    "cycle_weekdays": r.optionalInt("cycle_weekdays") ?? NSNull(),
                ]
            }
            activePlanObj = [
                "effective_from": planFrom,
                "items": items,
            ]
        }

        // Saved diets
        let savedRows = try db.query("SELECT id, name, saved_on FROM saved_diets ORDER BY name COLLATE NOCASE")
        let savedDietsJson: [[String: Any]] = try savedRows.map { sr in
            let did = sr.int("id")
            let items = try db.query("""
                SELECT s.meal, s.position, f.name AS food_name, s.quantity, s.cycle_mode, s.cycle_on, s.cycle_off, s.cycle_start, s.cycle_weekdays
                FROM saved_diet_items s
                JOIN foods f ON f.id = s.food_id
                WHERE s.diet_id = ?
                ORDER BY s.position ASC
                """, [.int(Int64(did))]).map { r -> [String: Any] in
                [
                    "meal": r.text("meal"),
                    "position": r.int("position"),
                    "food_name": r.text("food_name"),
                    "quantity": r.double("quantity"),
                    "cycle_mode": r.text("cycle_mode"),
                    "cycle_on": r.optionalInt("cycle_on") ?? NSNull(),
                    "cycle_off": r.optionalInt("cycle_off") ?? NSNull(),
                    "cycle_start": r.optionalText("cycle_start") ?? NSNull(),
                    "cycle_weekdays": r.optionalInt("cycle_weekdays") ?? NSNull(),
                ]
            }
            return [
                "name": sr.text("name"),
                "saved_on": sr.text("saved_on"),
                "items": items,
            ]
        }

        let payload: [String: Any] = [
            "schema_version": 1,
            "exported_on": day.string,
            "foods": foodsJson,
            "active_diet_plan": activePlanObj,
            "saved_diets": savedDietsJson,
        ]
        return try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
    }

    /// The full-nutrition JSON object of each given food, by name.
    public func foodObjects(ids: Set<Int>) throws -> [[String: Any]] {
        let lib = FoodLibrary(db)
        let book = try lib.book()
        return try lib.foods().filter { ids.contains($0.id) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            .map { foodObject($0, book: book) }
    }

    /// One plan only: its items with exact quantities, and just the foods they use (recipe ingredients included) with all their nutrition.
    /// Uses the same keys as the full export, so the file imports back through `importJSON`.
    public func exportPlanJSON(_ source: PlanExportSource, exportedOn day: ISODate) throws -> Data {
        let lib = FoodLibrary(db)
        let book = try lib.book()
        let foods = try lib.foods()
        let byID = Dictionary(uniqueKeysWithValues: foods.map { ($0.id, $0) })

        func itemObject(_ row: Row) -> [String: Any] {
            let food = byID[row.int("food_id")]
            let quantity = row.double("quantity")
            let unit = food?.draft.unit ?? ""
            let grams: Any = {
                guard let draft = food?.draft else { return NSNull() }
                if ["g", "gm", "gram", "grams"].contains(unit.lowercased()) { return quantity }
                if let piece = draft.pieceWeight { return pyRound(quantity * piece, 2) }
                return NSNull()
            }()
            return [
                "meal": row.text("meal"), "position": row.int("position"), "food_name": row.text("food_name"),
                "quantity": quantity, "unit": unit, "grams": grams, "cycle_mode": row.text("cycle_mode"),
                "cycle_on": row.optionalInt("cycle_on") ?? NSNull(), "cycle_off": row.optionalInt("cycle_off") ?? NSNull(),
                "cycle_start": row.optionalText("cycle_start") ?? NSNull(), "cycle_weekdays": row.optionalInt("cycle_weekdays") ?? NSNull(),
            ]
        }

        var payload: [String: Any] = ["schema_version": 1, "exported_on": day.string]
        let rows: [Row]
        switch source {
        case .active(let on):
            guard let planFrom = try db.query("SELECT MAX(effective_from) AS ef FROM diet_plans WHERE effective_from <= ?", [.text(on.string)]).first?.optionalText("ef") else {
                throw ValidationError("No diet plan is in force on that day")
            }
            rows = try db.query("""
                SELECT i.food_id, i.meal, i.position, f.name AS food_name, i.quantity, i.cycle_mode, i.cycle_on, i.cycle_off, i.cycle_start, i.cycle_weekdays
                FROM diet_plan_items i JOIN foods f ON f.id = i.food_id WHERE i.plan_from = ? ORDER BY i.position, i.id
                """, [.text(planFrom)])
            payload["active_diet_plan"] = ["effective_from": planFrom, "items": rows.map(itemObject)]
        case .saved(let id):
            guard let diet = try db.query("SELECT name, saved_on FROM saved_diets WHERE id = ?", [.int(Int64(id))]).first else {
                throw ValidationError("Saved diet not found")
            }
            rows = try db.query("""
                SELECT s.food_id, s.meal, s.position, f.name AS food_name, s.quantity, s.cycle_mode, s.cycle_on, s.cycle_off, s.cycle_start, s.cycle_weekdays
                FROM saved_diet_items s JOIN foods f ON f.id = s.food_id WHERE s.diet_id = ? ORDER BY s.position
                """, [.int(Int64(id))])
            payload["saved_diets"] = [["name": diet.text("name"), "saved_on": diet.text("saved_on"), "items": rows.map(itemObject)]]
        }

        var needed = Set(rows.map { $0.int("food_id") })
        var frontier = Array(needed)
        while let next = frontier.popLast() {
            for line in book.lines[next] ?? [] where needed.insert(line.foodID).inserted { frontier.append(line.foodID) }
        }
        payload["foods"] = foods.filter { needed.contains($0.id) }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            .map { foodObject($0, book: book) }
        return try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
    }

    /// The payload as the full-export shape: a single food object or a bare array of foods is wrapped as `{"foods": [...]}`.
    private static func normalizedRoot(_ data: Data) throws -> [String: Any] {
        let rawText = stripMarkdownFences(String(decoding: data, as: UTF8.self))
        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: Data(rawText.utf8))
        } catch {
            // The parser's own wording says where it stopped, e.g. "Unexpected character '}' around line 3, column 5."
            let detail = (error as NSError).userInfo[NSDebugDescriptionErrorKey] as? String ?? error.localizedDescription
            throw ValidationError("The file is not valid JSON: \(detail)")
        }
        if let array = parsed as? [Any] { return ["foods": array] }
        guard let object = parsed as? [String: Any] else { throw ValidationError("Invalid Foods & Diet JSON payload") }
        let isFullPayload = ["foods", "saved_diets", "active_diet_plan"].contains { object[$0] != nil }
        return !isFullPayload && object["name"] != nil ? ["foods": [object]] : object
    }

    /// Which foods in a file are new and which share a name (ignoring case) with one already in the library.
    public func previewFoodImport(_ data: Data) throws -> FoodImportPreview {
        let root = try Self.normalizedRoot(data)
        try FoodJsonValidation.check(foods: root["foods"])
        let names = ((root["foods"] as? [[String: Any]]) ?? []).compactMap { ($0["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var fresh: [String] = [], clashes: [String] = []
        for name in names {
            if try db.query("SELECT 1 AS found FROM foods WHERE name = ? COLLATE NOCASE LIMIT 1", [.text(name)]).first != nil { clashes.append(name) } else { fresh.append(name) }
        }
        return FoodImportPreview(newNames: fresh, conflictNames: clashes, containsActivePlan: root["active_diet_plan"] != nil)
    }

    /// `keepingCurrent`: lowercased names of existing foods to leave exactly as they are instead of overriding them.
    public func importJSON(_ data: Data, applyActiveDietPlanFrom effectiveDate: ISODate? = nil, keepingCurrent: Set<String> = []) throws -> FoodDietJsonImportResult {
        let root = try Self.normalizedRoot(data)

        try FoodJsonValidation.check(foods: root["foods"])
        let foodDicts = (root["foods"] as? [[String: Any]]) ?? []
        if foodDicts.isEmpty && root["saved_diets"] == nil && root["active_diet_plan"] == nil {
            throw ValidationError("JSON contains no foods, saved_diets, or active_diet_plan")
        }

        func num(_ dict: [String: Any], _ key: String) -> Double? {
            if let n = dict[key] as? NSNumber { return n.doubleValue }
            if let s = dict[key] as? String { return Double(s.trimmingCharacters(in: .whitespaces)) }
            return nil
        }

        func parseNutrients(_ dict: [String: Any]) throws -> [Nutrient: Double] {
            var merged: [Nutrient: Double] = [:]
            if let flat = dict["nutrients"] as? [String: Any] {
                for (k, v) in flat {
                    guard let n = Nutrient(rawValue: k), let val = (v as? NSNumber)?.doubleValue else { continue }
                    guard val >= 0 && val.isFinite else { throw ValidationError("Nutrient \(k) cannot be negative") }
                    merged[n] = val
                }
            }
            for sectionKey in ["amino_acids", "fatty_acids_and_other", "vitamins", "minerals", "compounds"] {
                if let sec = dict[sectionKey] as? [String: Any] {
                    for (k, v) in sec {
                        guard !(v is NSNull), let n = Nutrient(rawValue: k), let val = (v as? NSNumber)?.doubleValue else { continue }
                        guard val >= 0 && val.isFinite else { throw ValidationError("Nutrient \(k) cannot be negative") }
                        merged[n] = val
                    }
                }
            }
            return merged
        }

        return try db.transaction {
            let lib = FoodLibrary(db)
            var created = 0
            var updated = 0
            var recipesUpserted = 0

            var pendingRecipes: [([String: Any], Int)] = []

            for fDict in foodDicts {
                let rawName = ((fDict["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let kindStr = ((fDict["kind"] as? String) ?? "food").lowercased()
                guard let kind = FoodKind(rawValue: kindStr) else {
                    throw ValidationError("Unsupported food kind '\(kindStr)' on \(rawName)")
                }

                let nutrients = try parseNutrients(fDict)
                let omegaStr = fDict["omega3_form"] as? String
                let draft = FoodDraft(
                    name: rawName,
                    kind: kind,
                    unit: ((fDict["unit"] as? String) ?? "g").trimmingCharacters(in: .whitespacesAndNewlines),
                    baseQuantity: num(fDict, "base_qty") ?? 100.0,
                    protein: num(fDict, "protein") ?? 0,
                    carbs: num(fDict, "carbs") ?? 0,
                    fat: num(fDict, "fat") ?? 0,
                    fiber: num(fDict, "fiber") ?? 0,
                    satFat: num(fDict, "sat_fat") ?? 0,
                    sodium: num(fDict, "sodium") ?? 0,
                    labelCalories: num(fDict, "label_calories"),
                    price: num(fDict, "price"),
                    packSize: num(fDict, "pack_size"),
                    piecesPerPack: num(fDict, "pieces_per_pack"),
                    pieceWeight: num(fDict, "piece_weight"),
                    recipeMakes: kind == .recipe ? (num(fDict, "recipe_makes") ?? 1.0) : num(fDict, "recipe_makes"),
                    notes: fDict["notes"] as? String,
                    estimateGrams: num(fDict, "estimate_grams"),
                    nutrients: nutrients,
                    omega3Form: omegaStr.flatMap(Omega3Form.init(rawValue:)),
                    glycemicIndex: num(fDict, "glycemic_index")
                )

                let resolvedID: Int
                if let existing = try db.query("SELECT id FROM foods WHERE name = ? COLLATE NOCASE LIMIT 1", [.text(rawName)]).first {
                    if keepingCurrent.contains(rawName.lowercased()) { continue }
                    resolvedID = existing.int("id")
                    try lib.update(resolvedID, draft)
                    updated += 1
                } else {
                    resolvedID = try lib.add(draft)
                    created += 1
                }

                if kind == .recipe {
                    pendingRecipes.append((fDict, resolvedID))
                }
            }

            // Second pass: wire recipe_ingredients now that all base foods exist
            for (rDict, recipeID) in pendingRecipes {
                if let ingArr = rDict["recipe_ingredients"] as? [[String: Any]], !ingArr.isEmpty {
                    var lines: [RecipeLine] = []
                    for ing in ingArr {
                        let ingName = ((ing["food_name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        guard let qty = num(ing, "quantity"), qty > 0 else {
                            throw ValidationError("Recipe ingredient '\(ingName)' must have quantity > 0")
                        }
                        guard let ingRow = try db.query("SELECT id FROM foods WHERE name = ? COLLATE NOCASE LIMIT 1", [.text(ingName)]).first else {
                            throw ValidationError("Recipe ingredient '\(ingName)' was not found in foods")
                        }
                        lines.append(RecipeLine(foodID: ingRow.int("id"), quantity: qty))
                    }
                    try db.execute("DELETE FROM recipe_items WHERE recipe_id = ?", [.int(Int64(recipeID))])
                    for (idx, line) in lines.enumerated() {
                        try db.execute(
                            "INSERT INTO recipe_items (recipe_id, food_id, position, quantity) VALUES (?, ?, ?, ?)",
                            [.int(Int64(recipeID)), .int(Int64(line.foodID)), .int(Int64(idx + 1)), .double(line.quantity)]
                        )
                    }
                    recipesUpserted += 1
                }
            }

            // Saved diets upsert
            var savedUpserted = 0
            if let savedArr = root["saved_diets"] as? [[String: Any]] {
                for sDict in savedArr {
                    let sName = ((sDict["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !sName.isEmpty else { continue }
                    let savedOn = (sDict["saved_on"] as? String) ?? "2026-11-30"
                    let dietID: Int
                    if let ex = try db.query("SELECT id FROM saved_diets WHERE name = ? COLLATE NOCASE LIMIT 1", [.text(sName)]).first {
                        dietID = ex.int("id")
                        try db.execute("DELETE FROM saved_diet_items WHERE diet_id = ?", [.int(Int64(dietID))])
                    } else {
                        try db.execute("INSERT INTO saved_diets (name, saved_on) VALUES (?, ?)", [.text(sName), .text(savedOn)])
                        dietID = db.lastInsertRowID
                    }
                    if let items = sDict["items"] as? [[String: Any]] {
                        for (idx, item) in items.enumerated() {
                            let fName = ((item["food_name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                            guard let fRow = try db.query("SELECT id FROM foods WHERE name = ? COLLATE NOCASE LIMIT 1", [.text(fName)]).first,
                                  let qty = num(item, "quantity"), qty > 0 else { continue }
                            let meal = (item["meal"] as? String) ?? "Meal"
                            let pos = (item["position"] as? Int) ?? (idx + 1)
                            let cMode = (item["cycle_mode"] as? String) ?? "daily"
                            try db.execute("""
                                INSERT OR REPLACE INTO saved_diet_items
                                    (diet_id, meal, position, food_id, quantity, cycle_mode, cycle_on, cycle_off, cycle_start, cycle_weekdays)
                                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                                """, [
                                    .int(Int64(dietID)), .text(meal), .int(Int64(pos)), .int(Int64(fRow.int("id"))),
                                    .double(qty), .text(cMode),
                                    .optional(item["cycle_on"] as? Int),
                                    .optional(item["cycle_off"] as? Int),
                                    .optional(item["cycle_start"] as? String),
                                    .optional(item["cycle_weekdays"] as? Int),
                                ])
                        }
                    }
                    savedUpserted += 1
                }
            }

            // Optional active diet plan application (only when caller explicitly confirms `effectiveDate`)
            var planApplied = false
            if let effDate = effectiveDate,
               let activeDict = root["active_diet_plan"] as? [String: Any],
               let items = activeDict["items"] as? [[String: Any]], !items.isEmpty {
                try db.execute("INSERT OR IGNORE INTO diet_plans (effective_from) VALUES (?)", [.text(effDate.string)])
                try db.execute("DELETE FROM diet_plan_items WHERE plan_from = ?", [.text(effDate.string)])
                for (idx, item) in items.enumerated() {
                    let fName = ((item["food_name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard let fRow = try db.query("SELECT id FROM foods WHERE name = ? COLLATE NOCASE LIMIT 1", [.text(fName)]).first,
                          let qty = num(item, "quantity"), qty > 0 else { continue }
                    let meal = (item["meal"] as? String) ?? "Meal"
                    let pos = (item["position"] as? Int) ?? (idx + 1)
                    let cMode = (item["cycle_mode"] as? String) ?? "daily"
                    try db.execute("""
                        INSERT INTO diet_plan_items
                            (plan_from, meal, position, food_id, quantity, cycle_mode, cycle_on, cycle_off, cycle_start, cycle_weekdays)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """, [
                            .text(effDate.string), .text(meal), .int(Int64(pos)), .int(Int64(fRow.int("id"))),
                            .double(qty), .text(cMode),
                            .optional(item["cycle_on"] as? Int),
                            .optional(item["cycle_off"] as? Int),
                            .optional(item["cycle_start"] as? String),
                            .optional(item["cycle_weekdays"] as? Int),
                        ])
                }
                planApplied = true
            }

            return FoodDietJsonImportResult(
                foodsCreated: created,
                foodsUpdated: updated,
                recipesUpserted: recipesUpserted,
                savedDietsUpserted: savedUpserted,
                activePlanApplied: planApplied
            )
        }
    }
}
