import Foundation

public struct CycleBannerDismissal: Identifiable, Equatable, Sendable {
    public var id: String { "\(ruleID)@\(cycleKey)" }
    public let ruleID: String
    public let cycleKey: String
    public let dismissedAt: Int64
}

/// Persists dismissed deload, training setup, and coaching banners scoped to `(rule_id, cycle_key, dismissed_at)`
/// so dismissing hides an alert for the current week/cycle only rather than permanently muting future triggers.
public final class CycleScopedBannerDismissalStore {
    private let db: Database

    public init(_ db: Database) {
        self.db = db
    }

    public func cycleKey(on day: ISODate) -> String {
        let window = (try? AppDefaultsStore(db).load().weeklyWindow) ?? WeeklyWindowConfig()
        return window.resolve(asOf: day).cycleKey
    }

    public func dismiss(ruleID: String, cycleKey: String, dismissedAt: Int64) throws {
        try db.execute("""
            INSERT INTO coaching_banner_dismissals (rule_id, cycle_key, dismissed_at)
            VALUES (?, ?, ?)
            ON CONFLICT(rule_id, cycle_key) DO UPDATE SET dismissed_at = excluded.dismissed_at
            """, [.text(ruleID), .text(cycleKey), .int(dismissedAt)])
    }

    public func isDismissed(ruleID: String, cycleKey: String) throws -> Bool {
        let rows = try db.query(
            "SELECT 1 FROM coaching_banner_dismissals WHERE rule_id = ? AND cycle_key = ? LIMIT 1",
            [.text(ruleID), .text(cycleKey)]
        )
        return !rows.isEmpty
    }

    public func dismissedRuleIDs(forCycleKey cycleKey: String) throws -> Set<String> {
        let rows = try db.query(
            "SELECT rule_id FROM coaching_banner_dismissals WHERE cycle_key = ?",
            [.text(cycleKey)]
        )
        return Set(rows.map { $0.text("rule_id") })
    }

    public func restore(ruleID: String, cycleKey: String) throws {
        try db.execute(
            "DELETE FROM coaching_banner_dismissals WHERE rule_id = ? AND cycle_key = ?",
            [.text(ruleID), .text(cycleKey)]
        )
    }

    public func dismissals(forCycleKey cycleKey: String) throws -> [CycleBannerDismissal] {
        try db.query(
            "SELECT rule_id, cycle_key, dismissed_at FROM coaching_banner_dismissals WHERE cycle_key = ? ORDER BY dismissed_at DESC",
            [.text(cycleKey)]
        ).map {
            CycleBannerDismissal(
                ruleID: $0.text("rule_id"),
                cycleKey: $0.text("cycle_key"),
                dismissedAt: $0.optionalInt64("dismissed_at") ?? 0
            )
        }
    }
}
