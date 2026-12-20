import Foundation

/// The workouts section of the AI-analysis export: one summary per session, and optionally its heart-rate curve at one point per minute.
struct WorkoutsExport {
    private let db: Database
    private let whoopDb: Database?

    /// A set logged without a session record is matched to a lifting session that was running (with this much slack) when it was logged.
    private static let matchSlackSec: Int64 = 300
    private static let openSessionSec: Int64 = 7200

    init(db: Database, whoopDb: Database?) {
        self.db = db
        self.whoopDb = whoopDb
    }

    static func description(withCurve: Bool) -> String {
        var text = "One entry per workout session in the range, oldest first: date, type, kind, minutes, average and peak heart rate, minutes in each heart-rate zone (zone_0 to zone_5), and the exercises with their sets as [weight_kg, reps]. "
            + "Sets logged on a day with no recorded session appear as one Strength session with the heart-rate and time fields null."
        if withCurve {
            text += " hr_curve holds the session's heart rate as one average per minute: bpm[0] is the minute starting at start_ts (epoch seconds), each next value is step_seconds later, null where the strap had no data."
        }
        return text
    }

    private struct LoggedSet {
        let exercise: String
        let day: String
        let weight: Double
        let reps: Int
        let ts: Int64?
        let sessionID: String?
    }

    func sessions(span: (from: ISODate, to: ISODate, label: String), withCurve: Bool) throws -> [[String: Any]] {
        let recorded = try WorkoutSessionService(fitnessDb: db).sessions()
            .filter { $0.countsAsWorkout && $0.performedOn >= span.from && $0.performedOn <= span.to }
            .sorted { ($0.performedOn.string, $0.startTs) < ($1.performedOn.string, $1.startTs) }
        var unclaimed = try db.query("""
            SELECT e.name AS exercise, s.performed_on, s.weight_kg, s.reps, s.logged_at_ts, s.session_id
            FROM set_logs s JOIN exercises e ON e.id = s.exercise_id
            WHERE s.performed_on BETWEEN ? AND ?
            ORDER BY COALESCE(s.logged_at_ts, 0), s.id
            """, [.text(span.from.string), .text(span.to.string)]).map {
            LoggedSet(exercise: $0.text("exercise"), day: $0.text("performed_on"), weight: $0.double("weight_kg"), reps: $0.int("reps"),
                      ts: $0.optionalInt64("logged_at_ts"), sessionID: $0.optionalText("session_id"))
        }

        var entries: [(day: String, start: Int64, object: [String: Any])] = []
        for session in recorded {
            let end = session.endTs ?? session.startTs + Self.openSessionSec
            func belongs(_ set: LoggedSet) -> Bool {
                set.sessionID == session.id
                    || (session.kind == .lifting && set.day == session.performedOn.string
                        && set.ts.map { $0 >= session.startTs - Self.matchSlackSec && $0 <= end + Self.matchSlackSec } == true)
            }
            let mine = unclaimed.filter(belongs)
            unclaimed = unclaimed.filter { !belongs($0) }
            var object: [String: Any] = [
                "date": session.performedOn.string,
                "type": session.sport,
                "kind": session.kind.rawValue,
                "start_utc": ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: TimeInterval(session.startTs))),
                "minutes": session.endTs.map { Self.round1(Double($0 - session.startTs) / 60) } ?? NSNull(),
                "avg_hr": session.avgHr ?? NSNull(),
                "peak_hr": session.maxHr ?? NSNull(),
                "zone_minutes": Dictionary(uniqueKeysWithValues: session.zoneSeconds.prefix(6).enumerated().map { ("zone_\($0.offset)", Self.round1(Double($0.element) / 60)) }),
                "exercises": Self.exercises(mine),
            ]
            if withCurve { object["hr_curve"] = try curve(start: session.startTs, end: session.endTs) }
            entries.append((session.performedOn.string, session.startTs, object))
        }

        for (day, sets) in Dictionary(grouping: unclaimed, by: \.day) {
            var object: [String: Any] = [
                "date": day, "type": "Strength", "kind": "lifting", "start_utc": NSNull(), "minutes": NSNull(), "avg_hr": NSNull(),
                "peak_hr": NSNull(), "zone_minutes": NSNull(), "exercises": Self.exercises(sets),
            ]
            if withCurve { object["hr_curve"] = NSNull() }
            entries.append((day, sets.compactMap(\.ts).min() ?? 0, object))
        }
        return entries.sorted { ($0.day, $0.start) < ($1.day, $1.start) }.map(\.object)
    }

    private static func exercises(_ sets: [LoggedSet]) -> [[String: Any]] {
        var order: [String] = []
        var byExercise: [String: [[Any]]] = [:]
        for set in sets {
            if byExercise[set.exercise] == nil { order.append(set.exercise) }
            byExercise[set.exercise, default: []].append([set.weight, set.reps])
        }
        return order.map { ["name": $0, "sets": byExercise[$0] ?? []] }
    }

    /// One average per minute, from the session's first minute to its last minute with data. Never the raw once-a-second stream.
    private func curve(start: Int64, end: Int64?) throws -> Any {
        guard let whoopDb, let end, end > start else { return NSNull() }
        let bins = try HeartRateExplorer.bins(whoopDb, from: start, to: end + 1, bin: .oneMinute, offset: 0)
        guard let last = bins.last else { return NSNull() }
        let first = start / 60 * 60
        var bpm = [Any](repeating: NSNull(), count: Int((last.startSec - first) / 60) + 1)
        for point in bins where point.startSec >= first { bpm[Int((point.startSec - first) / 60)] = Int(point.avgBpm.rounded()) }
        return ["start_ts": first, "step_seconds": 60, "bpm": bpm] as [String: Any]
    }

    private static func round1(_ value: Double) -> Double { (value * 10).rounded() / 10 }
}
