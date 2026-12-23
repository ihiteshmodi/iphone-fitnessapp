import Foundation

/// The owner's Custom progress mode: two zone slots and their weekly targets.
public struct CustomModeSettings: Equatable, Sendable {
    public static let targetRange = 1...2000
    private static let targetMessage = "Target must be 1 to 2000 minutes"

    public var slots: ZoneSlots

    public init(slots: ZoneSlots) {
        self.slots = slots
    }

    public static let starting = CustomModeSettings(slots: pair(2...3, 180, 4...5, 30))

    public enum Preset: CaseIterable, Sendable {
        case maxCardiovascularHealth, fullOptimization

        public var title: String {
            self == .maxCardiovascularHealth ? "Max Cardiovascular Health" : "Full Optimization"
        }

        public var slots: ZoneSlots {
            switch self {
            case .maxCardiovascularHealth: return CustomModeSettings.pair(2...2, 150, 4...5, 30)
            case .fullOptimization: return CustomModeSettings.pair(1...3, 300, 4...5, 60)
            }
        }
    }

    /// One slot as typed in the form.
    public static func slot(_ position: ZoneSlot.Position, from: Int, to: Int, targetText: String) throws -> ZoneSlot {
        guard from <= to else { throw ValidationError("From-zone cannot be above to-zone") }
        guard let target = Int(targetText.trimmingCharacters(in: .whitespaces)), targetRange.contains(target) else {
            throw ValidationError(targetMessage)
        }
        return ZoneSlot(position: position, zoneRange: from...to, weeklyTargetMinutes: target)
    }

    public func validate() throws {
        for slot in [slots.first, slots.second] {
            guard Self.targetRange.contains(slot.weeklyTargetMinutes) else { throw ValidationError(Self.targetMessage) }
            guard (1...5).contains(slot.zoneRange.lowerBound), (1...5).contains(slot.zoneRange.upperBound) else {
                throw ValidationError("Zones are 1 to 5")
            }
        }
        guard !slots.first.zoneRange.overlaps(slots.second.zoneRange) else {
            throw ValidationError("The two slots cannot share a zone")
        }
    }

    private static func pair(_ first: ClosedRange<Int>, _ firstTarget: Int, _ second: ClosedRange<Int>, _ secondTarget: Int) -> ZoneSlots {
        ZoneSlots(first: ZoneSlot(position: .first, zoneRange: first, weeklyTargetMinutes: firstTarget),
                  second: ZoneSlot(position: .second, zoneRange: second, weeklyTargetMinutes: secondTarget))
    }
}
