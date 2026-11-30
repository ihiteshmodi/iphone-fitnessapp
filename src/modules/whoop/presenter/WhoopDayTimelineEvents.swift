import Foundation

public struct WhoopTimelinePointMarker: Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: String      // "wake" | "meal" | "workout"
    public let title: String
    public let displayPillLabel: String
    public let epochSec: Int64
    public let minuteOfDay: Int  // 0...1439
}

public struct WhoopTimelineWorkoutBand: Identifiable, Equatable, Sendable {
    public let id: String
    public let sport: String
    public let badgeLabel: String
    public let startSec: Int64
    public let endSec: Int64
    public let startMinuteOfDay: Int
    public let endMinuteOfDay: Int
}

public struct WhoopDayTimelineEvents: Equatable, Sendable {
    public let day: ISODate
    public let dayStartSec: Int64
    public let dayEndSec: Int64
    public let wakeMarker: WhoopTimelinePointMarker?
    public let mealMarkers: [WhoopTimelinePointMarker]
    public let workoutBands: [WhoopTimelineWorkoutBand]

    /// Ordered clickable event pills for Waking & Post-Meal Inspector (`Wake`, `Meals`, `Workouts`).
    public var allEventJumpPills: [WhoopTimelinePointMarker] {
        var out: [WhoopTimelinePointMarker] = []
        if let wakeMarker {
            out.append(wakeMarker)
        }
        out.append(contentsOf: mealMarkers)
        for w in workoutBands {
            let hm = WhoopDayTimelineEventsService.formatAmPm(minuteOfDay: w.startMinuteOfDay)
            out.append(WhoopTimelinePointMarker(
                id: "workout-\(w.id)",
                kind: "workout",
                title: w.sport,
                displayPillLabel: "\(w.sport) · \(hm)",
                epochSec: w.startSec,
                minuteOfDay: w.startMinuteOfDay
            ))
        }
        return out.sorted { $0.minuteOfDay < $1.minuteOfDay }
    }

    public func contextNote(forHour hour: Int) -> String? {
        let hourStartMin = hour * 60
        let hourEndMin = hourStartMin + 59
        var tags: [String] = []
        if workoutBands.contains(where: { $0.startMinuteOfDay <= hourEndMin && $0.endMinuteOfDay >= hourStartMin }) {
            tags.append("Workout")
        }
        let mealsInHour = mealMarkers.filter { $0.minuteOfDay >= hourStartMin && $0.minuteOfDay <= hourEndMin }
        for m in mealsInHour {
            tags.append(m.title)
        }
        return tags.isEmpty ? nil : tags.joined(separator: " · ")
    }
}

public enum WhoopDayTimelineEventsService {
    public static func formatAmPm(minuteOfDay: Int) -> String {
        let clamped = max(0, min(1439, minuteOfDay))
        let h24 = clamped / 60
        let m = clamped % 60
        let ampm = h24 >= 12 ? "PM" : "AM"
        let h12 = h24 % 12 == 0 ? 12 : (h24 % 12)
        return String(format: "%02d:%02d %@", h12, m, ampm)
    }

    public static func parseHmToMinuteOfDay(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ":")
        guard parts.count >= 2,
              let h = Int(parts[0]), (0...23).contains(h),
              let m = Int(parts[1].prefix(2)), (0...59).contains(m) else {
            return nil
        }
        return h * 60 + m
    }

    public static func resolve(
        whoopDb: Database?,
        fitnessDb: Database?,
        on day: ISODate,
        calendar: Calendar = .current
    ) throws -> WhoopDayTimelineEvents {
        guard let bounds = WhoopSubstrateGates.calendarDayBounds(for: day, calendar: calendar) else {
            return WhoopDayTimelineEvents(day: day, dayStartSec: 0, dayEndSec: 0, wakeMarker: nil, mealMarkers: [], workoutBands: [])
        }

        // 1. Wake-Up Time (manual sleep override first, else scored day_result.window_json offset_ms)
        var wakeSec: Int64?
        if let whoopDb {
            if let ov = try? WhoopAnalyticsStore(whoopDb).sleepOverride(for: day.string) {
                wakeSec = ov.endTs
            }
            if wakeSec == nil,
               let winJson = try? whoopDb.query(
                   "SELECT window_json FROM day_result WHERE day_id = ? ORDER BY algo_version DESC LIMIT 1",
                   [.text(day.string)]
               ).first?.optionalText("window_json"),
               let obj = (try? JSONSerialization.jsonObject(with: Data(winJson.utf8))) as? [String: Any],
               let num = obj["offset_ms"] as? NSNumber {
                let offMs = num.doubleValue
                if offMs > 1_000_000_000_000 {
                    wakeSec = Int64(offMs / 1000.0)
                }
            }
        }

        let wakeMarker: WhoopTimelinePointMarker? = {
            guard let ws = wakeSec, ws >= bounds.dayStartSec && ws < bounds.dayEndSec else { return nil }
            let minOfDay = max(0, min(1439, Int((ws - bounds.dayStartSec) / 60)))
            let hm = formatAmPm(minuteOfDay: minOfDay)
            return WhoopTimelinePointMarker(
                id: "wake-\(day.string)",
                kind: "wake",
                title: "Wake",
                displayPillLabel: "Woke \(hm)",
                epochSec: ws,
                minuteOfDay: minOfDay
            )
        }()

        // 2. Logged Meals (`diet_meal_times`, ticked `diet_day_ticks.ate_at`, and `diet_extras.ate_at`)
        var mealEntries: [(title: String, minOfDay: Int)] = []
        var seenMealNames: Set<String> = []
        if let fitnessDb {
            if let explicitRows = try? fitnessDb.query(
                "SELECT meal, ate_at FROM diet_meal_times WHERE day = ?",
                [.text(day.string)]
            ) {
                for r in explicitRows {
                    let meal = r.text("meal")
                    if let minOfDay = parseHmToMinuteOfDay(r.text("ate_at")) {
                        seenMealNames.insert(meal.lowercased())
                        mealEntries.append((meal, minOfDay))
                    }
                }
            }
            if let tickRows = try? fitnessDb.query(
                "SELECT meal, MIN(ate_at) AS first_at FROM diet_day_ticks WHERE day = ? AND ate_at IS NOT NULL GROUP BY meal",
                [.text(day.string)]
            ) {
                for r in tickRows {
                    let meal = r.text("meal")
                    guard !seenMealNames.contains(meal.lowercased()),
                          let raw = r.optionalText("first_at"),
                          let minOfDay = parseHmToMinuteOfDay(raw) else { continue }
                    seenMealNames.insert(meal.lowercased())
                    mealEntries.append((meal, minOfDay))
                }
            }
            if let extraRows = try? fitnessDb.query(
                "SELECT COALESCE(label, 'Extra') AS lbl, ate_at FROM diet_extras WHERE day = ? AND ate_at IS NOT NULL",
                [.text(day.string)]
            ) {
                for r in extraRows {
                    if let raw = r.optionalText("ate_at"), let minOfDay = parseHmToMinuteOfDay(raw) {
                        mealEntries.append((r.text("lbl"), minOfDay))
                    }
                }
            }
        }
        mealEntries.sort { $0.minOfDay < $1.minOfDay }
        let mealMarkers: [WhoopTimelinePointMarker] = mealEntries.enumerated().map { idx, item in
            let sec = bounds.dayStartSec + Int64(item.minOfDay * 60)
            let hm = formatAmPm(minuteOfDay: item.minOfDay)
            let pillTitle = item.title.lowercased().hasPrefix("meal") ? item.title : "Meal \(idx + 1) (\(item.title))"
            return WhoopTimelinePointMarker(
                id: "meal-\(idx)-\(item.minOfDay)",
                kind: "meal",
                title: item.title,
                displayPillLabel: "\(pillTitle) · \(hm)",
                epochSec: sec,
                minuteOfDay: item.minOfDay
            )
        }

        // 3. Workout spans (`fitnessDb.workout_sessions` + `whoopDb.sessions` + timestamped `set_logs` fallback)
        var rawWorkouts: [(id: String, sport: String, startSec: Int64, endSec: Int64)] = []
        if let fitnessDb {
            if let sessions = try? WorkoutSessionService(fitnessDb: fitnessDb).sessions(on: day) {
                for s in sessions {
                    let end = s.endTs ?? min(bounds.dayEndSec - 60, s.startTs + 2700)
                    guard end > s.startTs else { continue }
                    rawWorkouts.append((s.id, s.sport, max(bounds.dayStartSec, s.startTs), min(bounds.dayEndSec - 1, end)))
                }
            }
            if rawWorkouts.isEmpty,
               let setSpan = try? fitnessDb.query(
                   "SELECT MIN(logged_at_ts) AS lo, MAX(logged_at_ts) AS hi, COUNT(*) AS cnt FROM set_logs WHERE performed_on = ? AND logged_at_ts IS NOT NULL",
                   [.text(day.string)]
               ).first,
               setSpan.int("cnt") > 0,
               let lo = setSpan.optionalInt64("lo"),
               let hi = setSpan.optionalInt64("hi") {
                let start = max(bounds.dayStartSec, lo - 120)
                let end = min(bounds.dayEndSec - 1, max(hi + 180, start + 900))
                rawWorkouts.append(("sets-\(day.string)", "Strength", start, end))
            }
        }
        if let whoopDb {
            let hasWhoopSessions = (try? !whoopDb.query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'sessions'").isEmpty) ?? false
            if hasWhoopSessions,
               let wRows = try? whoopDb.query(
                   "SELECT id, type, start_ts, end_ts FROM sessions WHERE start_ts < ? AND COALESCE(end_ts, start_ts + 1800) > ?",
                   [.int(bounds.dayEndSec), .int(bounds.dayStartSec)]
               ) {
                for r in wRows {
                    let sTs = max(bounds.dayStartSec, r.optionalInt64("start_ts") ?? bounds.dayStartSec)
                    let eTs = min(bounds.dayEndSec - 1, r.optionalInt64("end_ts") ?? (sTs + 1800))
                    guard eTs > sTs else { continue }
                    let overlapsExisting = rawWorkouts.contains { existing in
                        sTs <= existing.endSec && eTs >= existing.startSec
                    }
                    if !overlapsExisting {
                        let rawType = r.text("type").replacingOccurrences(of: "_", with: " ").capitalized
                        rawWorkouts.append((r.text("id"), rawType.isEmpty ? "Workout" : rawType, sTs, eTs))
                    }
                }
            }
        }

        rawWorkouts.sort { $0.startSec < $1.startSec }
        let workoutBands: [WhoopTimelineWorkoutBand] = rawWorkouts.map { w in
            let sMin = max(0, min(1439, Int((w.startSec - bounds.dayStartSec) / 60)))
            let eMin = max(sMin, min(1439, Int((w.endSec - bounds.dayStartSec) / 60)))
            return WhoopTimelineWorkoutBand(
                id: w.id,
                sport: w.sport,
                badgeLabel: "Workout",
                startSec: w.startSec,
                endSec: w.endSec,
                startMinuteOfDay: sMin,
                endMinuteOfDay: eMin
            )
        }

        return WhoopDayTimelineEvents(
            day: day,
            dayStartSec: bounds.dayStartSec,
            dayEndSec: bounds.dayEndSec,
            wakeMarker: wakeMarker,
            mealMarkers: mealMarkers,
            workoutBands: workoutBands
        )
    }
}
