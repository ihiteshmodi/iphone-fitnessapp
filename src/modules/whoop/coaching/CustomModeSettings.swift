import Foundation

/// A safety check the owner can switch on in Custom mode. It adds a line or warning and never changes a target.
public enum CustomSafetySwitch: String, CaseIterable, Sendable {
    case grayZone, splitAndCap, loadSpacing, intervalLegs, redRecovery
    case highIntensity, aerobicCeiling, limiterSplit
    case longRunExempt, hrvRebound, restFlush
    case stepScaled, caffeine, threeWeekCycle

    /// The built-in mode each switch comes from.
    public enum Group: CaseIterable, Sendable {
        case generalHealth, vo2Max, maxHrv, reduceRhr

        public var title: String {
            switch self {
            case .generalHealth: return "General Health"
            case .vo2Max: return "VO2 Max"
            case .maxHrv: return "Max HRV"
            case .reduceRhr: return "Reduce RHR"
            }
        }

        public var switches: [CustomSafetySwitch] {
            switch self {
            case .generalHealth: return [.grayZone, .splitAndCap, .loadSpacing, .intervalLegs, .redRecovery]
            case .vo2Max: return [.highIntensity, .aerobicCeiling, .limiterSplit]
            case .maxHrv: return [.longRunExempt, .hrvRebound, .restFlush]
            case .reduceRhr: return [.stepScaled, .caffeine, .threeWeekCycle]
            }
        }
    }

    public var title: String {
        switch self {
        case .grayZone: return "Gray-zone drift ceiling"
        case .splitAndCap: return "80/20 split + 5% weekly cap"
        case .loadSpacing: return "1:2 load spacing"
        case .intervalLegs: return "Intervals away from heavy leg days"
        case .redRecovery: return "Red Recovery override (deload suggestion)"
        case .highIntensity: return ">85% HRmax 3×/week (Slot 2)"
        case .aerobicCeiling: return "Aerobic ceiling ≤7.0 h/week"
        case .limiterSplit: return "10K (180−age) limiter split"
        case .longRunExempt: return "1.5–3h Z3–5 long run not gray zone"
        case .hrvRebound: return "4-day HRV rebound stage"
        case .restFlush: return "Flush alert after 2+ rest days"
        case .stepScaled: return "Step-scaled 110–130 bpm"
        case .caffeine: return "Caffeine ≤100mg before 12:00"
        case .threeWeekCycle: return "3-week cycle (week 3 half, suggestion)"
        }
    }
}

/// The owner's Custom progress mode: two zone slots, their weekly targets and the safety switches (all off to start).
public struct CustomModeSettings: Equatable, Sendable {
    public static let targetRange = 1...2000
    private static let targetMessage = "Target must be 1 to 2000 minutes"

    public var slots: ZoneSlots
    public var switches: Set<CustomSafetySwitch>
    public var grayZoneCeilingBpm: Int

    public init(slots: ZoneSlots, switches: Set<CustomSafetySwitch> = [], grayZoneCeilingBpm: Int = 140) {
        self.slots = slots
        self.switches = switches
        self.grayZoneCeilingBpm = grayZoneCeilingBpm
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
        guard (80...220).contains(grayZoneCeilingBpm) else { throw ValidationError("Gray-zone ceiling must be 80 to 220 bpm") }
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
