import Foundation

/// One of the two weekly zone targets: a run of heart-rate zones and the minutes aimed for in 7 days.
public struct ZoneSlot: Identifiable, Equatable, Hashable, Sendable {
    public enum Position: String, CaseIterable, Sendable { case first, second }

    public let position: Position
    public let zoneRange: ClosedRange<Int>
    public let weeklyTargetMinutes: Int

    public init(position: Position, zoneRange: ClosedRange<Int>, weeklyTargetMinutes: Int) {
        self.position = position
        self.zoneRange = zoneRange
        self.weeklyTargetMinutes = weeklyTargetMinutes
    }

    public static let zone2 = ZoneSlot(position: .first, zoneRange: 2...2, weeklyTargetMinutes: 150)
    public static let zone4And5 = ZoneSlot(position: .second, zoneRange: 4...5, weeklyTargetMinutes: 50)

    public var id: Position { position }
    public var title: String { "Zone \(span)" }
    public var shortTitle: String { "Z\(span)" }
    private var span: String {
        zoneRange.count == 1 ? "\(zoneRange.lowerBound)" : "\(zoneRange.lowerBound)–\(zoneRange.upperBound)"
    }

    public func contains(zone: Int) -> Bool { zoneRange.contains(zone) }

    /// The seconds a zone 0…5 tally holds in this slot.
    public func seconds(in zoneSeconds: [Int]) -> Int {
        zoneRange.reduce(0) { $0 + ($1 < zoneSeconds.count ? zoneSeconds[$1] : 0) }
    }

    /// From the lowest zone's floor to one below the next zone's floor, or to max heart rate for Zone 5.
    public func bpmRange(zones: WhoopTrainingZones) -> ClosedRange<Int> {
        let bounds = zones.boundsBpm
        let floorIndex = zoneRange.lowerBound - 1
        let lower = bounds.indices.contains(floorIndex) ? bounds[floorIndex] : 100
        let nextFloor = bounds.indices.contains(zoneRange.upperBound) ? bounds[zoneRange.upperBound] : lower + 20
        let upper = zoneRange.upperBound >= 5 ? zones.maxHrBpm : nextFloor - 1
        return lower...max(lower + 1, upper)
    }

    /// Short card wording: "118–134", or "≥165" when the slot reaches Zone 5.
    public func bpmLabel(zones: WhoopTrainingZones) -> String {
        let range = bpmRange(zones: zones)
        return zoneRange.upperBound >= 5 ? "≥\(range.lowerBound)" : "\(range.lowerBound)–\(range.upperBound)"
    }

    /// Title with the owner's bpm range, e.g. "Zone 2 (118–134 bpm)".
    public func label(zones: WhoopTrainingZones) -> String { "\(title) (\(bpmLabel(zones: zones)) bpm)" }

    /// The second line of the Workout card; it says when some activity types are unticked.
    public func cardProgress(done: Int, typesOff: Int) -> String {
        let tail = typesOff > 0 ? "\(typesOff) \(typesOff == 1 ? "type" : "types") off" : "\(max(0, weeklyTargetMinutes - done))m left"
        return "\(done)/\(weeklyTargetMinutes)m · \(tail)"
    }
}

/// The two slots a Progress mode aims at.
public struct ZoneSlots: Equatable, Sendable {
    public let first: ZoneSlot
    public let second: ZoneSlot

    public init(first: ZoneSlot, second: ZoneSlot) {
        self.first = first
        self.second = second
    }

    /// Zone 2 for 150 min and Zones 4–5 for 50 min.
    public static let builtIn = ZoneSlots(first: .zone2, second: .zone4And5)

    public subscript(position: ZoneSlot.Position) -> ZoneSlot { position == .first ? first : second }
}
