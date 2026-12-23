import Foundation

/// The span an AI-analysis export covers.
public enum AiExportRange: Equatable, Sendable {
    case currentPlan
    case months(Int)
    case allTime
    case custom(from: ISODate, to: ISODate)

    public func resolve(today: ISODate, planStart: ISODate?, firstDataDay: ISODate?) -> (from: ISODate, to: ISODate, label: String) {
        switch self {
        case .currentPlan: return (planStart ?? today, today, "Current plan only")
        case .months(let count): return (today.adding(months: -count), today, "Last \(count) months")
        case .allTime: return (firstDataDay ?? today, today, "All time")
        case .custom(let from, let to): return (min(from, to), max(from, to), "Custom dates")
        }
    }
}

/// Which blood markers the export lists.
public enum AiMarkerSelection: Equatable, Sendable {
    case all
    /// Markers whose newest result in the range is not optimal; their older results stay so the trend is visible.
    case outOfOptimal
    case handPicked(Set<String>)
}

/// One combined JSON file for an AI agent: the ticked parts of diet plans and what changed, food actually eaten, supplements (stopped ones with reasons),
/// body weight and measurements, bloodwork and workouts for a date range. A guide at the top says what each section holds; it never says how to analyse them.
public struct AiAnalysisExportService {
    private let db: Database
    private let catalogue: LabCatalogue?
    private let whoopDb: Database?

    /// `whoopDb` is the separate WHOOP database that holds the heart-rate stream; without it the workout heart-rate curve is null.
    public init(_ db: Database, catalogue: LabCatalogue?, whoopDb: Database? = nil) {
        self.db = db
        self.catalogue = catalogue
        self.whoopDb = whoopDb
    }

    public func json(range: AiExportRange, markers: AiMarkerSelection, sections selection: AiExportSelection = .defaults, today: ISODate) throws -> Data {
        guard !selection.isEmpty else { throw ValidationError(AiExportSelection.nothingTickedMessage) }
        var ticked = selection.sections
        if catalogue == nil { ticked.remove(.bloodwork) }
        guard !ticked.isEmpty else {
            throw ValidationError("Bloodwork is not available on this device yet, so there is nothing to export.")
        }

        let plans = DietPlanService(db)
        let starts = try plans.startDates().sorted()
        let planInForce = try plans.plan(inForceOn: today)?.effectiveFrom
        let span = range.resolve(today: today, planStart: planInForce, firstDataDay: try firstDataDay(starts: starts))

        var sections: [(name: String, description: String, value: Any)] = []

        let versions = ticked.isDisjoint(with: [.dietPlans, .supplements]) ? [] : try versionsInRange(starts: starts, span: span, plans: plans)
        if ticked.contains(.dietPlans) {
            sections.append(("diet_plan_versions",
                             "Each diet plan version in force during the range: when it started, its items with quantity and unit, and the nutrition of all items together with cycles ignored.",
                             try versions.map(versionObject)))
            sections.append(("diet_version_changes",
                             "What changed from each version to the next: foods added, removed and resized.",
                             try changes(versions: versions, starts: starts, plans: plans)))
            let usedFoodIDs = Set(versions.flatMap { $0.items.map(\.foodID) })
            sections.append(("foods", "Full nutrition of every food the plan versions use (and their recipe ingredients), per base quantity.",
                             try FoodDietJsonService(db).foodObjects(ids: try withIngredients(usedFoodIDs))))
        }
        if ticked.contains(.dailyIntake) {
            sections.append(("daily_intake",
                             "For each day with a diet plan: planned against eaten calories and macros, the items eaten and not eaten, and extras. logged is false when nothing was ticked or added.",
                             try dailyIntake(span: span)))
        }
        if ticked.contains(.supplements) {
            sections.append(("supplements",
                             "Supplements and herbs in the plan versions, with status (active, stopped or past) and, for stopped ones, the date and the reason.",
                             try supplements(versions: versions, planInForce: planInForce)))
        }
        if ticked.contains(.body) {
            sections.append(("body_weight", "Every weigh-in in the range, in kg.", try bodyWeights(span: span)))
            sections.append(("body_measurements", "Body measurements in the range, one entry per site with its unit and each reading's date and value. With none in the range, each site's latest reading on or before the end date, tagged.",
                             try bodyMeasurements(span: span)))
        }
        if ticked.contains(.bloodwork), let catalogue {
            let bloodwork = try BloodworkExport(db: db, catalogue: catalogue, today: today)
            sections.append(("lab_draws",
                             "Each blood draw in the range with its context (fasting hours, alcohol, biotin, illness and similar) and its results: value, unit, the vault status, the lab's range and the optimal range. When no draw is in the range, every marker's newest result on or before the end of the range instead, grouped under the draw it came from and tagged. calculated is true for ratios computed from other results.",
                             try bloodwork.draws(span: span, selection: markers)))
            let findings = try bloodwork.findings(span: span)
            sections.append(("lab_patterns",
                             "Named multi-marker patterns and simple patterns active on the newest value of each marker on or before the end of the range (not limited to the range).",
                             findings.patterns))
            sections.append(("lab_discordances", "Markers that disagree with each other, worked out from the same newest values as lab_patterns.",
                             findings.discordances))
        }
        if ticked.contains(.workouts) {
            let withCurve = ticked.contains(.workoutHrCurve)
            sections.append(("workouts", WorkoutsExport.description(withCurve: withCurve),
                             try WorkoutsExport(db: db, whoopDb: whoopDb).sessions(span: span, withCurve: withCurve)))
        }

        let guide: [String: Any] = [
            "file": "Combined export for an AI agent",
            "generated_on": today.string,
            "range": ["label": span.label, "from": span.from.string, "to": span.to.string],
            "result_fields": Self.resultFieldGuide,
            "units": "Weights in kg, quantities in each food's own unit, energy in kcal, workout durations in minutes, heart rate in bpm, blood values in the unit given on each result.",
            "sections": Dictionary(uniqueKeysWithValues: sections.map { ($0.name, $0.description) }),
        ]
        let meta: [String: Any] = ["included": AiExportSelection(sections: ticked).included]
        return try Self.ordered([("guide", guide), ("meta", meta)] + sections.map { ($0.name, $0.value) })
    }

    private static let resultFieldGuide: [String: String] = [
        "status": "How the value is placed (by the vault, or for computed ratios by the owner's cutoffs): clinicallyLow and clinicallyHigh (outside the vault's standard range, or inside a band the vault itself names low or high), suboptimalLow and suboptimalHigh (inside the standard range but outside the vault's optimal range), optimal. Null when no range is known.",
        "vault_standard_range": "The vault's standard (laboratory-style) range for this person, in the result's unit. Null bounds are open-ended.",
        "vault_optimal_range": "The vault's optimal range for this person.",
        "lab_printed_range": "The range printed by the lab on this particular result, as the lab reported it (unit in lab_printed_unit). Used for the status only when the vault has no standard range.",
        "range_used_for_status": "Which range decided the status: vault_standard_range, lab_printed_range, none, or owner_ratio_cutoffs (computed ratios use cutoffs the owner set, listed in owner_ratio_zones, not the vault's bands).",
        "owner_ratio_zones": "For computed ratios only: the owner's zones, each running up to up_to (null for no upper limit) with the status of values in that zone.",
        "vault_low_high_bands": "Bands the vault names low, critical_low, high or critical_high, with their min and max. A value inside one counts as low or high even when it is inside the standard range.",
        "calculated": "True for ratios and other values computed from other results.",
        "as_of_date": "Only on body_measurements, lab_draws, lab_patterns and lab_discordances, and only when nothing was recorded inside the date range: the day the data was recorded. It is the latest record on or before the end of the range.",
        "outside_export_window": "True on the same entries: the data is older than the start of the range and is given as the latest known state, not as something that happened inside the range.",
        "note": "Stands in place of a section's entries when there is nothing to list, and says so in words.",
    ]

    static func nothingRecorded(by date: ISODate) -> [String: Any] { ["note": "Nothing recorded on or before \(date.string)"] }

    // MARK: Output

    /// A JSON object with its keys in the given order (the guide first), each value pretty-printed with sorted keys.
    private static func ordered(_ entries: [(String, Any)]) throws -> Data {
        var parts: [String] = []
        for (key, value) in entries {
            let data = try JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .fragmentsAllowed])
            let body = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\n", with: "\n  ")
            let keyData = try JSONSerialization.data(withJSONObject: key, options: [.fragmentsAllowed])
            parts.append("  \(String(decoding: keyData, as: UTF8.self)) : \(body)")
        }
        return Data(("{\n" + parts.joined(separator: ",\n") + "\n}\n").utf8)
    }

    // MARK: Diet

    private func firstDataDay(starts: [ISODate]) throws -> ISODate? {
        let candidates = try [
            starts.first.map(\.string),
            db.query("SELECT MIN(measured_on) AS d FROM body_weights").first?.optionalText("d"),
            db.query("SELECT MIN(draw_date) AS d FROM lab_draws").first?.optionalText("d"),
        ].compactMap { $0 }
        return candidates.min().flatMap(ISODate.init)
    }

    private func versionsInRange(starts: [ISODate], span: (from: ISODate, to: ISODate, label: String), plans: DietPlanService) throws -> [DietPlan] {
        try starts.enumerated().compactMap { index, start in
            let next = index + 1 < starts.count ? starts[index + 1] : nil
            guard start <= span.to, next.map({ $0 > span.from }) ?? true else { return nil }
            return try plans.plan(inForceOn: start)
        }
    }

    private func versionObject(_ plan: DietPlan) throws -> [String: Any] {
        let book = try FoodLibrary(db).book()
        var total = Nutrition.zero
        let items: [[String: Any]] = try plan.items.map { item in
            let food = book.food(item.foodID)
            total = total + (try book.nutrition(of: item.foodID, quantity: item.quantity))
            return ["meal": item.meal, "food": food?.name ?? "", "kind": food?.kind.rawValue ?? "", "quantity": item.quantity,
                    "unit": food?.unit ?? "", "cycle": String(describing: item.cycle)]
        }
        return ["effective_from": plan.effectiveFrom.string, "items": items, "nutrition_all_items": Self.nutritionObject(total)]
    }

    private func changes(versions: [DietPlan], starts: [ISODate], plans: DietPlanService) throws -> [[String: Any]] {
        let book = try FoodLibrary(db).book()
        func key(_ item: PlanItem) -> String { "\(item.meal)|\(item.foodID)" }
        var result: [[String: Any]] = []
        for version in versions {
            guard let index = starts.firstIndex(of: version.effectiveFrom), index > 0,
                  let before = try plans.plan(inForceOn: starts[index - 1]) else { continue }
            let old = Dictionary(uniqueKeysWithValues: before.items.map { (key($0), $0) })
            let new = Dictionary(uniqueKeysWithValues: version.items.map { (key($0), $0) })
            func entry(_ item: PlanItem) -> [String: Any] {
                ["meal": item.meal, "food": book.food(item.foodID)?.name ?? "", "quantity": item.quantity, "unit": book.food(item.foodID)?.unit ?? ""]
            }
            let changed: [[String: Any]] = version.items.compactMap { item in
                guard let previous = old[key(item)], previous.quantity != item.quantity else { return nil }
                return ["meal": item.meal, "food": book.food(item.foodID)?.name ?? "", "unit": book.food(item.foodID)?.unit ?? "",
                        "from": previous.quantity, "to": item.quantity]
            }
            result.append(["from_version": before.effectiveFrom.string, "to_version": version.effectiveFrom.string,
                           "added": version.items.filter { old[key($0)] == nil }.map(entry),
                           "removed": before.items.filter { new[key($0)] == nil }.map(entry),
                           "quantity_changed": changed])
        }
        return result
    }

    private func withIngredients(_ ids: Set<Int>) throws -> Set<Int> {
        let book = try FoodLibrary(db).book()
        var all = ids
        var frontier = Array(ids)
        while let next = frontier.popLast() {
            for line in book.lines[next] ?? [] where all.insert(line.foodID).inserted { frontier.append(line.foodID) }
        }
        return all
    }

    private func dailyIntake(span: (from: ISODate, to: ISODate, label: String)) throws -> [[String: Any]] {
        let diet = DietDayService(db)
        var rows: [[String: Any]] = []
        var day = span.from
        while day <= span.to {
            let planned = try diet.day(day)
            if planned.hasPlan {
                let lines = planned.meals.flatMap(\.lines)
                func lineObject(_ line: DietLine) -> [String: Any] {
                    ["meal": line.meal, "food": line.name, "quantity": line.quantity, "unit": line.unit]
                }
                rows.append([
                    "date": day.string,
                    "logged": planned.eatenCount > 0 || !planned.extras.isEmpty,
                    "planned": Self.nutritionObject(planned.planned),
                    "eaten": Self.nutritionObject(planned.total),
                    "items_eaten": lines.filter { $0.state == .eaten }.map(lineObject),
                    "items_not_eaten": lines.filter { $0.state == .notEaten }.map(lineObject),
                    "extras": planned.extras.map { ["food": $0.displayName, "amount": $0.amount, "unit": $0.unit, "calories": Self.round($0.nutrition.calories)] as [String: Any] },
                ])
            }
            day = day.adding(days: 1)
        }
        return rows
    }

    private func supplements(versions: [DietPlan], planInForce: ISODate?) throws -> [[String: Any]] {
        let library = FoodLibrary(db)
        let foods = try library.foods().filter { $0.kind == .supplement || $0.kind == .herb }
        let stops = try SupplementStops(db).allStops()
        let current = try planInForce.flatMap { try DietPlanService(db).plan(inForceOn: $0) }
        return foods.compactMap { food -> [String: Any]? in
            let versionsWith = versions.filter { plan in plan.items.contains { $0.foodID == food.id } }
            let stop = stops[food.id]
            guard !versionsWith.isEmpty || stop != nil else { return nil }
            let inCurrent = current?.items.first { $0.foodID == food.id }
            var row: [String: Any] = [
                "name": food.name, "kind": food.kind.rawValue,
                "status": stop != nil ? "stopped" : (inCurrent != nil ? "active" : "past"),
                "in_versions": versionsWith.map { $0.effectiveFrom.string },
                "current_dose": inCurrent.map { ["quantity": $0.quantity, "unit": food.unit] as [String: Any] } ?? NSNull(),
            ]
            if let stop {
                row["stopped_on"] = stop.stoppedOn.string
                row["reason"] = stop.reason
            }
            return row
        }.sorted { ($0["name"] as? String ?? "") < ($1["name"] as? String ?? "") }
    }

    private func bodyWeights(span: (from: ISODate, to: ISODate, label: String)) throws -> [[String: Any]] {
        try db.query("SELECT measured_on, weight_kg FROM body_weights WHERE measured_on BETWEEN ? AND ? ORDER BY measured_on, id",
                     [.text(span.from.string), .text(span.to.string)]).map { ["date": $0.text("measured_on"), "kg": $0.double("weight_kg")] }
    }

    private func bodyMeasurements(span: (from: ISODate, to: ISODate, label: String)) throws -> Any {
        let units = Dictionary(try db.query("SELECT site, unit FROM measurement_targets").map { ($0.text("site").lowercased(), $0.text("unit")) },
                               uniquingKeysWith: { first, _ in first })
        var rows = try db.query("""
            SELECT measured_on, site, inches FROM body_measurements WHERE measured_on BETWEEN ? AND ?
            ORDER BY site COLLATE NOCASE, measured_on, id
            """, [.text(span.from.string), .text(span.to.string)])
        // Nothing inside the range: each site's latest reading on or before the end date stands in, tagged.
        let isBaseline = rows.isEmpty
        if isBaseline {
            rows = try db.query("""
                SELECT measured_on, site, inches FROM body_measurements m WHERE measured_on <= ?
                AND id = (SELECT id FROM body_measurements WHERE site = m.site AND measured_on <= ? ORDER BY measured_on DESC, id DESC LIMIT 1)
                ORDER BY site COLLATE NOCASE
                """, [.text(span.to.string), .text(span.to.string)])
        }
        guard !rows.isEmpty else { return Self.nothingRecorded(by: span.to) }
        return Dictionary(grouping: rows, by: { $0.text("site") }).sorted { $0.key.lowercased() < $1.key.lowercased() }.map { site, readings -> [String: Any] in
            var entry: [String: Any] = ["site": site, "unit": units[site.lowercased()] ?? MeasurementUnit.inferred(for: site).rawValue,
                                        "readings": readings.map { ["date": $0.text("measured_on"), "value": $0.double("inches")] as [String: Any] }]
            if isBaseline, let latest = readings.map({ $0.text("measured_on") }).max() {
                entry["as_of_date"] = latest
                entry["outside_export_window"] = true
            }
            return entry
        }
    }

    private static func nutritionObject(_ n: Nutrition) -> [String: Any] {
        ["calories": round(n.calories), "protein_g": round(n.protein), "carbs_g": round(n.carbs), "fat_g": round(n.fat), "fiber_g": round(n.fiber)]
    }

    private static func round(_ value: Double) -> Double { (value * 10).rounded() / 10 }
}
