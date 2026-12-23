import Foundation

/// Which activity types each zone slot leaves out. Every type counts until it is unticked.
public struct ZoneTicks: Equatable, Sendable {
    private var first: Set<ZoneSourceCategory>
    private var second: Set<ZoneSourceCategory>

    public init(first: Set<ZoneSourceCategory> = [], second: Set<ZoneSourceCategory> = []) {
        self.first = first
        self.second = second
    }

    public func excluded(_ position: ZoneSlot.Position) -> Set<ZoneSourceCategory> {
        position == .first ? first : second
    }

    public func counts(_ category: ZoneSourceCategory, in position: ZoneSlot.Position) -> Bool {
        !excluded(position).contains(category)
    }

    /// The minutes of the rows this slot counts.
    public func minutes(of rows: [WeeklyZoneContribution], in position: ZoneSlot.Position) -> Int {
        rows.filter { counts($0.category, in: position) }.reduce(0) { $0 + $1.minutes }
    }
}

/// Stored outside `app_default.`, which saving Profile & Defaults rewrites.
public struct ZoneTickStore {
    private static let keyPrefix = "whoop.zone_types_off."
    private let db: Database

    public init(_ db: Database) { self.db = db }

    public func load() throws -> ZoneTicks {
        func excluded(_ position: ZoneSlot.Position) throws -> Set<ZoneSourceCategory> {
            let value = try db.query("SELECT value FROM settings WHERE key = ?", [.text(Self.keyPrefix + position.rawValue)]).first?.text("value") ?? ""
            return Set(value.split(separator: ",").compactMap { ZoneSourceCategory(rawValue: String($0)) })
        }
        return ZoneTicks(first: try excluded(.first), second: try excluded(.second))
    }

    public func set(_ category: ZoneSourceCategory, counted: Bool, for position: ZoneSlot.Position) throws {
        var off = try load().excluded(position)
        if counted { off.remove(category) } else { off.insert(category) }
        let value = ZoneSourceCategory.allCases.filter(off.contains).map(\.rawValue).joined(separator: ",")
        try db.execute("INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                       [.text(Self.keyPrefix + position.rawValue), .text(value)])
    }
}
