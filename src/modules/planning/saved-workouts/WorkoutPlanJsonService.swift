import Foundation

public struct WorkoutPlanJsonImportResult: Equatable, Sendable {
    public let exercisesUpserted: Int
    public let routinesUpserted: Int
    public let savedWorkoutsUpserted: Int
    public let activePlanReplaced: Bool
}

/// Full JSON Export & Import for Exercises, Routines, Saved Workouts, and the Active Workout Plan,
/// preserving all historical `set_logs` and `form_checks`.
public final class WorkoutPlanJsonService {
    private let db: Database

    public init(_ db: Database) {
        self.db = db
    }

    public func exportJSON(on day: ISODate) throws -> Data {
        let exRows = try db.query("SELECT id, name, muscle, instructions, source, exercise_type, measure_unit FROM exercises ORDER BY name COLLATE NOCASE")
        let exercisesJson: [[String: Any]] = exRows.map { r in
            [
                "name": r.text("name"),
                "muscle": r.optionalText("muscle") ?? NSNull(),
                "instructions": r.optionalText("instructions") ?? NSNull(),
                "exercise_type": r.optionalText("exercise_type") ?? "weightlifting",
                "measure_unit": r.optionalText("measure_unit") ?? "min",
            ]
        }

        let planDays = try db.query("SELECT id, position, weekday, title FROM plan_days ORDER BY position ASC")
        let activeDaysJson: [[String: Any]] = try planDays.map { d in
            let dayId = d.int("id")
            let entries = try db.query("""
                SELECT e.name, e.muscle, p.sets, p.min_reps, p.max_reps, p.warmup_sets
                FROM plan_entries p
                JOIN exercises e ON e.id = p.exercise_id
                WHERE p.day_id = ?
                ORDER BY p.position ASC
                """, [.int(Int64(dayId))]).map { er -> [String: Any] in
                [
                    "name": er.text("name"),
                    "muscle": er.optionalText("muscle") ?? NSNull(),
                    "sets": er.int("sets"),
                    "min_reps": er.int("min_reps"),
                    "max_reps": er.int("max_reps"),
                    "warmup_sets": er.int("warmup_sets"),
                ]
            }
            return [
                "position": d.int("position"),
                "weekday": d.optionalInt("weekday") ?? NSNull(),
                "title": d.optionalText("title") ?? NSNull(),
                "exercises": entries,
            ]
        }

        let routineRows = try db.query("SELECT id, name, is_preset FROM routines ORDER BY name COLLATE NOCASE")
        let routinesJson: [[String: Any]] = try routineRows.map { rr in
            let rid = rr.int("id")
            let entries = try db.query("""
                SELECT e.name, e.muscle, re.sets, re.min_reps, re.max_reps, re.warmup_sets
                FROM routine_entries re
                JOIN exercises e ON e.id = re.exercise_id
                WHERE re.routine_id = ?
                ORDER BY re.position ASC
                """, [.int(Int64(rid))]).map { er -> [String: Any] in
                [
                    "name": er.text("name"),
                    "muscle": er.optionalText("muscle") ?? NSNull(),
                    "sets": er.int("sets"),
                    "min_reps": er.int("min_reps"),
                    "max_reps": er.int("max_reps"),
                    "warmup_sets": er.int("warmup_sets"),
                ]
            }
            return [
                "name": rr.text("name"),
                "is_preset": rr.int("is_preset") == 1,
                "exercises": entries,
            ]
        }

        let swRows = try db.query("SELECT id, name, saved_on, is_preset FROM saved_workouts ORDER BY name COLLATE NOCASE")
        let savedWorkoutsJson: [[String: Any]] = try swRows.map { sw in
            let wid = sw.int("id")
            let wDays = try db.query("SELECT id, position, weekday, title FROM saved_workout_days WHERE workout_id = ? ORDER BY position ASC", [.int(Int64(wid))])
            let daysArr: [[String: Any]] = try wDays.map { wd in
                let wdid = wd.int("id")
                let entries = try db.query("""
                    SELECT e.name, e.muscle, se.sets, se.min_reps, se.max_reps, se.warmup_sets
                    FROM saved_workout_entries se
                    JOIN exercises e ON e.id = se.exercise_id
                    WHERE se.day_id = ?
                    ORDER BY se.position ASC
                    """, [.int(Int64(wdid))]).map { er -> [String: Any] in
                    [
                        "name": er.text("name"),
                        "muscle": er.optionalText("muscle") ?? NSNull(),
                        "sets": er.int("sets"),
                        "min_reps": er.int("min_reps"),
                        "max_reps": er.int("max_reps"),
                        "warmup_sets": er.int("warmup_sets"),
                    ]
                }
                return [
                    "position": wd.int("position"),
                    "weekday": wd.optionalInt("weekday") ?? NSNull(),
                    "title": wd.optionalText("title") ?? NSNull(),
                    "exercises": entries,
                ]
            }
            return [
                "name": sw.text("name"),
                "saved_on": sw.text("saved_on"),
                "is_preset": sw.int("is_preset") == 1,
                "days": daysArr,
            ]
        }

        let root: [String: Any] = [
            "schema_version": 1,
            "exported_on": day.string,
            "exercises": exercisesJson,
            "active_plan": ["days": activeDaysJson],
            "routines": routinesJson,
            "saved_workouts": savedWorkoutsJson,
        ]
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    public func importJSON(_ data: Data, replaceActivePlan: Bool = false, on day: ISODate) throws -> WorkoutPlanJsonImportResult {
        let rawText = FoodDietJsonService.stripMarkdownFences(String(decoding: data, as: UTF8.self))
        guard let cleaned = rawText.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: cleaned) as? [String: Any] else {
            throw ValidationError("Invalid Workouts & Routines JSON payload")
        }

        return try db.transaction {
            let repo = ExerciseRepository(db)
            var exCount = 0

            func ensureExercise(name: String, muscle: String?, instructions: String? = nil, exerciseType: String? = nil, measureUnit: String? = nil) throws -> Int {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { throw ValidationError("Exercise name cannot be empty") }
                let normalizedType = ExerciseKind(rawValue: exerciseType ?? "")?.rawValue ?? "weightlifting"
                let normalizedUnit = MeasureUnit(rawValue: measureUnit ?? "")?.rawValue ?? "min"
                if let existing = try repo.exercise(named: trimmed) {
                    if muscle != nil || instructions != nil {
                        try repo.update(
                            id: existing.id,
                            name: existing.name,
                            muscle: muscle ?? existing.muscle,
                            instructions: instructions ?? existing.instructions
                        )
                    }
                    if exerciseType != nil {
                        try db.execute("UPDATE exercises SET exercise_type = ?, measure_unit = ? WHERE id = ?", [.text(normalizedType), .text(normalizedUnit), .int(Int64(existing.id))])
                    }
                    return existing.id
                }
                let created = try repo.add(name: trimmed, muscle: muscle, instructions: instructions)
                try db.execute("UPDATE exercises SET exercise_type = ?, measure_unit = ? WHERE id = ?", [.text(normalizedType), .text(normalizedUnit), .int(Int64(created.id))])
                exCount += 1
                return created.id
            }

            if let exArr = root["exercises"] as? [[String: Any]] {
                for e in exArr {
                    guard let name = e["name"] as? String else { continue }
                    _ = try ensureExercise(
                        name: name,
                        muscle: e["muscle"] as? String,
                        instructions: e["instructions"] as? String,
                        exerciseType: e["exercise_type"] as? String,
                        measureUnit: e["measure_unit"] as? String
                    )
                }
            }

            func parseEntryList(_ items: [[String: Any]]) throws -> [(exerciseId: Int, sets: Int, minReps: Int, maxReps: Int, warmupSets: Int)] {
                var out: [(Int, Int, Int, Int, Int)] = []
                var seenIds: Set<Int> = []
                for item in items {
                    guard let name = item["name"] as? String else { continue }
                    let sets = (item["sets"] as? NSNumber)?.intValue ?? 3
                    let minR = (item["min_reps"] as? NSNumber)?.intValue ?? 8
                    let maxR = (item["max_reps"] as? NSNumber)?.intValue ?? minR
                    let warmups = min(3, max(0, (item["warmup_sets"] as? NSNumber)?.intValue ?? 0))
                    guard sets >= 1 && minR >= 0 && maxR >= minR else {
                        throw ValidationError("Invalid set/rep range on exercise '\(name)'")
                    }
                    let eid = try ensureExercise(name: name, muscle: item["muscle"] as? String)
                    if seenIds.insert(eid).inserted {
                        out.append((eid, sets, minR, maxR, warmups))
                    }
                }
                return out
            }

            var rCount = 0
            if let rArr = root["routines"] as? [[String: Any]] {
                for r in rArr {
                    let rName = ((r["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !rName.isEmpty else { continue }
                    let entries = try parseEntryList((r["exercises"] as? [[String: Any]]) ?? [])
                    let isPreset = (r["is_preset"] as? Bool) == true ? 1 : 0
                    let rid: Int
                    if let ex = try db.query("SELECT id FROM routines WHERE name = ? COLLATE NOCASE LIMIT 1", [.text(rName)]).first {
                        rid = ex.int("id")
                        try db.execute("DELETE FROM routine_entries WHERE routine_id = ?", [.int(Int64(rid))])
                    } else {
                        try db.execute("INSERT INTO routines (name, is_preset) VALUES (?, ?)", [.text(rName), .int(Int64(isPreset))])
                        rid = db.lastInsertRowID
                    }
                    for (idx, ent) in entries.enumerated() {
                        try db.execute(
                            "INSERT INTO routine_entries (routine_id, position, exercise_id, sets, min_reps, max_reps, warmup_sets) VALUES (?, ?, ?, ?, ?, ?, ?)",
                            [.int(Int64(rid)), .int(Int64(idx + 1)), .int(Int64(ent.exerciseId)), .int(Int64(ent.sets)), .int(Int64(ent.minReps)), .int(Int64(ent.maxReps)), .int(Int64(ent.warmupSets))]
                        )
                    }
                    rCount += 1
                }
            }

            var swCount = 0
            let workoutsKey = (root["saved_workouts"] as? [[String: Any]]) ?? (root["workouts"] as? [[String: Any]])
            if let swArr = workoutsKey {
                for sw in swArr {
                    let wName = ((sw["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !wName.isEmpty else { continue }
                    let savedOn = (sw["saved_on"] as? String) ?? day.string
                    let isPreset = (sw["is_preset"] as? Bool) == true ? 1 : 0
                    let wid: Int
                    if let ex = try db.query("SELECT id FROM saved_workouts WHERE name = ? COLLATE NOCASE LIMIT 1", [.text(wName)]).first {
                        wid = ex.int("id")
                        try db.execute("DELETE FROM saved_workout_days WHERE workout_id = ?", [.int(Int64(wid))])
                    } else {
                        try db.execute("INSERT INTO saved_workouts (name, saved_on, is_preset) VALUES (?, ?, ?)", [.text(wName), .text(savedOn), .int(Int64(isPreset))])
                        wid = db.lastInsertRowID
                    }
                    if let days = sw["days"] as? [[String: Any]] {
                        for (dIdx, dObj) in days.enumerated() {
                            let wd = (dObj["weekday"] as? NSNumber)?.intValue
                            let validWd = (wd != nil && (1...7).contains(wd!)) ? wd : nil
                            try db.execute(
                                "INSERT INTO saved_workout_days (workout_id, position, weekday, title) VALUES (?, ?, ?, ?)",
                                [.int(Int64(wid)), .int(Int64(dIdx + 1)), .optional(validWd), .optional(dObj["title"] as? String)]
                            )
                            let wdid = db.lastInsertRowID
                            let entries = try parseEntryList((dObj["exercises"] as? [[String: Any]]) ?? [])
                            for (eIdx, ent) in entries.enumerated() {
                                try db.execute(
                                    "INSERT INTO saved_workout_entries (day_id, position, exercise_id, sets, min_reps, max_reps, warmup_sets) VALUES (?, ?, ?, ?, ?, ?, ?)",
                                    [.int(Int64(wdid)), .int(Int64(eIdx + 1)), .int(Int64(ent.exerciseId)), .int(Int64(ent.sets)), .int(Int64(ent.minReps)), .int(Int64(ent.maxReps)), .int(Int64(ent.warmupSets))]
                                )
                            }
                        }
                    }
                    swCount += 1
                }
            }

            var planReplaced = false
            if replaceActivePlan,
               let activeObj = root["active_plan"] as? [String: Any],
               let activeDays = activeObj["days"] as? [[String: Any]], !activeDays.isEmpty {
                try db.execute("DELETE FROM plan_days")
                for (dIdx, dObj) in activeDays.enumerated() {
                    let wd = (dObj["weekday"] as? NSNumber)?.intValue
                    let validWd = (wd != nil && (1...7).contains(wd!)) ? wd : nil
                    try db.execute(
                        "INSERT INTO plan_days (position, weekday, title) VALUES (?, ?, ?)",
                        [.int(Int64(dIdx + 1)), .optional(validWd), .optional(dObj["title"] as? String)]
                    )
                    let dayId = db.lastInsertRowID
                    let entries = try parseEntryList((dObj["exercises"] as? [[String: Any]]) ?? [])
                    for (eIdx, ent) in entries.enumerated() {
                        try db.execute(
                            "INSERT INTO plan_entries (day_id, position, exercise_id, sets, min_reps, max_reps, warmup_sets) VALUES (?, ?, ?, ?, ?, ?, ?)",
                            [.int(Int64(dayId)), .int(Int64(eIdx + 1)), .int(Int64(ent.exerciseId)), .int(Int64(ent.sets)), .int(Int64(ent.minReps)), .int(Int64(ent.maxReps)), .int(Int64(ent.warmupSets))]
                        )
                    }
                }
                planReplaced = true
            }

            return WorkoutPlanJsonImportResult(
                exercisesUpserted: exCount,
                routinesUpserted: rCount,
                savedWorkoutsUpserted: swCount,
                activePlanReplaced: planReplaced
            )
        }
    }
}
