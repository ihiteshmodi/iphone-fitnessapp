import Foundation

/// One tick box on the AI-analysis export screen. The raw value is the name used in `meta.included` and in the remembered setting.
public enum AiExportSection: String, CaseIterable, Sendable {
    case dietPlans = "diet_plans"
    case dailyIntake = "daily_intake"
    case supplements
    case body
    case bloodwork
    case workouts
    case workoutHrCurve = "workout_hr_curve"

    public var title: String {
        switch self {
        case .dietPlans: return "Diet plans"
        case .dailyIntake: return "Daily intake (eaten vs planned)"
        case .supplements: return "Supplements (with stopped + reasons)"
        case .body: return "Body weight & measurements"
        case .bloodwork: return "Bloodwork"
        case .workouts: return "Workouts"
        case .workoutHrCurve: return "Workout HR curve (1-minute points)"
        }
    }
}

/// What the export includes. The heart-rate curve belongs to each workout session, so ticking it ticks Workouts and unticking Workouts unticks it.
public struct AiExportSelection: Equatable, Sendable {
    public static let nothingTickedMessage = "Tick at least one thing to export."

    public let sections: Set<AiExportSection>

    public init(sections: Set<AiExportSection>) {
        self.sections = sections.contains(.workoutHrCurve) ? sections.union([.workouts]) : sections
    }

    public static let defaults = AiExportSelection(sections: Set(AiExportSection.allCases).subtracting([.workoutHrCurve]))

    public var isEmpty: Bool { sections.isEmpty }

    public func contains(_ section: AiExportSection) -> Bool { sections.contains(section) }

    public func setting(_ section: AiExportSection, to on: Bool) -> AiExportSelection {
        var next = sections
        if on {
            next.insert(section)
        } else {
            next.remove(section)
            if section == .workouts { next.remove(.workoutHrCurve) }
        }
        return AiExportSelection(sections: next)
    }

    /// The ticked names in the order the sections appear in the file.
    public var included: [String] { AiExportSection.allCases.filter(sections.contains).map(\.rawValue) }
}

/// Remembers the last ticked sections in one settings key; nothing about it touches the schema.
public struct AiExportSelectionStore {
    static let key = "ai_export_sections"
    private let db: Database

    public init(_ db: Database) { self.db = db }

    public func load() throws -> AiExportSelection {
        guard let value = try db.query("SELECT value FROM settings WHERE key = ?", [.text(Self.key)]).first?.text("value") else { return .defaults }
        let remembered = AiExportSelection(sections: Set(value.split(separator: ",").compactMap { AiExportSection(rawValue: String($0)) }))
        return remembered.isEmpty ? .defaults : remembered
    }

    public func save(_ selection: AiExportSelection) throws {
        guard !selection.isEmpty else { throw ValidationError(AiExportSelection.nothingTickedMessage) }
        try db.execute("INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                       [.text(Self.key), .text(selection.included.joined(separator: ","))])
    }
}
