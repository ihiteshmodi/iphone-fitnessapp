import Foundation

/// A supplement the owner stopped, remembered with why, so it can be flagged when it comes up again.
public struct SupplementStop: Equatable {
    public let foodID: Int
    public let stoppedOn: ISODate
    public let reason: String

    public init(foodID: Int, stoppedOn: ISODate, reason: String) {
        self.foodID = foodID
        self.stoppedOn = stoppedOn
        self.reason = reason
    }

    public var reasonText: String { reason.isEmpty ? "No reason saved." : "Reason: \(reason)" }
}

public final class SupplementStops {
    private let db: Database

    public init(_ db: Database) { self.db = db }

    /// Remembers the date and reason; a second mark on the same supplement replaces the first.
    public func markStopped(foodID: Int, on day: ISODate, reason: String) throws {
        guard try !db.query("SELECT id FROM foods WHERE id = ?", [.int(Int64(foodID))]).isEmpty else { throw ValidationError("Food not found") }
        try db.execute("""
            INSERT INTO supplement_stops (food_id, stopped_on, reason) VALUES (?, ?, ?)
            ON CONFLICT(food_id) DO UPDATE SET stopped_on = excluded.stopped_on, reason = excluded.reason
            """, [.int(Int64(foodID)), .text(day.string), .text(reason.trimmingCharacters(in: .whitespacesAndNewlines))])
    }

    public func clear(foodID: Int) throws {
        try db.execute("DELETE FROM supplement_stops WHERE food_id = ?", [.int(Int64(foodID))])
    }

    public func stop(for foodID: Int) throws -> SupplementStop? {
        try allStops()[foodID]
    }

    public func allStops() throws -> [Int: SupplementStop] {
        var out: [Int: SupplementStop] = [:]
        for row in try db.query("SELECT food_id, stopped_on, reason FROM supplement_stops") {
            guard let day = ISODate(row.text("stopped_on")) else { continue }
            out[row.int("food_id")] = SupplementStop(foodID: row.int("food_id"), stoppedOn: day, reason: row.text("reason"))
        }
        return out
    }
}
