import FitnessCore
import Foundation

/// A planned workout item in Edit Plan: either a stored weightlifting plan_entry or an interleaved calisthenics skill node, freely reorderable in one list.
struct PlanEntry: Identifiable, Equatable {
    let itemKey: String
    let id: Int
    let dayId: Int
    let name: String
    var scheme: PlanRepScheme
    var calisthenicsNodeId: String? = nil
    var calisthenicsSubtitle: String? = nil

    var isCalisthenics: Bool { calisthenicsNodeId != nil }
}

/// Loads the plan and applies edits. Views only call these methods.
@MainActor
final class PlanViewModel: ObservableObject {
    static let weekdayShortNames = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let weekdayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    @Published private(set) var days: [PlanDay] = []
    @Published private(set) var entries: [Int: [PlanEntry]] = [:]
    @Published private(set) var coverage: PlanMuscleCoverageReport?
    @Published private(set) var labelMode: DayLabelMode = .number
    @Published var expanded: Set<Int> = []
    @Published var errorMessage: String?

    private var link = MoreServiceLink()
    private var focusApplied = false

    func bind(_ services: Services, focusDayId: Int?, notify: @escaping () -> Void) {
        link.bind(services, notify: notify)
        if !focusApplied, let focusDayId {
            expanded.insert(focusDayId)
        }
        focusApplied = true
        load()
    }

    func load() {
        guard let services = link.services else { return }
        do {
            let settings = try services.settings.load()
            labelMode = settings.dayLabelMode
            days = try services.workout.days()
            expanded.formIntersection(Set(days.map(\.id)))
            var loaded: [Int: [PlanEntry]] = [:]
            for day in days where expanded.contains(day.id) {
                loaded[day.id] = try Self.entries(of: day, allDays: days, services: services)
            }
            entries = loaded
            coverage = try services.muscleCoverage.evaluatePlan()
        } catch {
            errorMessage = MoreErrorText.message(for: error)
        }
    }

    /// Unified list of weightlifting exercises and active calisthenics skills in their stored mixed order.
    private static func entries(of day: PlanDay, allDays: [PlanDay], services: Services) throws -> [PlanEntry] {
        let workout = try services.workout.workout(dayId: day.id)
        let unified = try services.calisthenics.unifiedDayItems(
            day: day,
            allDays: allDays,
            exercises: workout.exercises,
            on: services.clock.today()
        )
        return unified.enumerated().map { idx, item in
            switch item {
            case .weightlifting(let exercise):
                return PlanEntry(
                    itemKey: item.itemKey,
                    id: exercise.planEntryId,
                    dayId: day.id,
                    name: exercise.name,
                    scheme: PlanRepScheme(sets: exercise.sets, warmupSets: exercise.warmupSets, minReps: exercise.plannedMinReps, maxReps: exercise.plannedMaxReps)
                )
            case .calisthenics(let card):
                return PlanEntry(
                    itemKey: item.itemKey,
                    id: -(idx + 10_000),
                    dayId: day.id,
                    name: card.activeSubStep.name,
                    scheme: PlanRepScheme(sets: card.activeSubStep.gateSpec.requiredSets, warmupSets: 0, minReps: card.activeSubStep.gateSpec.targetValue, maxReps: card.activeSubStep.gateSpec.targetValue),
                    calisthenicsNodeId: card.nodeId,
                    calisthenicsSubtitle: "\(card.nodeName) · Rx \(card.activeSubStep.prescription) · Gate \(card.activeSubStep.gate)"
                )
            }
        }
    }

    func isExpanded(_ day: PlanDay) -> Bool { expanded.contains(day.id) }

    func toggle(_ day: PlanDay) {
        if expanded.contains(day.id) { expanded.remove(day.id) } else { expanded.insert(day.id) }
        load()
    }

    func subtitle(of day: PlanDay) -> String {
        let count = day.exerciseCount == 1 ? "1 exercise" : "\(day.exerciseCount) exercises"
        let setsPart: String
        if let summary = coverage?.perDay[day.id], summary.workingSets > 0 {
            setsPart = " · \(summary.workingSets) sets"
        } else {
            setsPart = ""
        }
        guard let title = day.title, !title.isEmpty else { return "\(count)\(setsPart)" }
        return "\(title) · \(count)\(setsPart)"
    }

    func dayMuscleLine(of day: PlanDay) -> String? {
        guard let text = coverage?.perDay[day.id]?.summaryText, !text.isEmpty else { return nil }
        return text
    }

    func saveMuscleTarget(region: MuscleRegion, minSets: Int, maxSets: Int) {
        perform { try $0.muscleCoverage.setTarget(region: region, minSets: minSets, maxSets: maxSets) }
    }

    func resetMuscleTarget(region: MuscleRegion) {
        perform { try $0.muscleCoverage.resetTarget(region: region) }
    }

    static func weekdayShortName(_ weekday: Int?) -> String? {
        guard let weekday, (1...7).contains(weekday) else { return nil }
        return weekdayShortNames[weekday - 1]
    }

    // MARK: Actions

    func setLabelMode(_ mode: DayLabelMode) {
        perform { try $0.settings.setDayLabelMode(mode) }
    }

    func addDay() {
        perform { services in
            let id = try services.planEditor.addDay()
            expanded.insert(id)
        }
    }

    func deleteDay(_ day: PlanDay) {
        perform { try $0.planEditor.deleteDay(id: day.id) }
    }

    func setWeekday(_ weekday: Int?, for day: PlanDay) {
        perform { try $0.planEditor.setWeekday(dayId: day.id, weekday: weekday) }
    }

    func setTitle(_ title: String, for day: PlanDay) {
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned != (day.title ?? "") else { return }
        perform { try $0.planEditor.setTitle(dayId: day.id, title: cleaned) }
    }

    func updateEntry(_ entry: PlanEntry, scheme: PlanRepScheme) {
        perform { try $0.planEditor.updateEntry(entryId: entry.id, sets: scheme.sets, minReps: scheme.minReps, maxReps: scheme.maxReps,
                                                           warmupSets: scheme.warmupSets) }
    }

    func removeEntry(_ entry: PlanEntry) {
        perform { try $0.planEditor.removeEntry(entryId: entry.id) }
    }

    /// `source` and `destination` come from SwiftUI's onMove: supports reordering both weightlifting and calisthenics items into any mixed order.
    func moveEntries(in day: PlanDay, from source: IndexSet, to destination: Int) {
        guard var list = entries[day.id], let from = source.first, from < list.count else { return }
        let finalIndex = destination > from ? destination - 1 : destination
        guard finalIndex != from else { return }
        list.move(fromOffsets: source, toOffset: destination)
        entries[day.id] = list
        let orderedKeys = list.map(\.itemKey)
        perform { services in
            try services.calisthenics.saveUnifiedDayOrder(dayId: day.id, orderedItemKeys: orderedKeys)
        }
    }

    private func perform(_ work: (Services) throws -> Void) {
        guard let services = link.services else { return }
        do {
            try work(services)
            link.didChange()
        } catch {
            errorMessage = MoreErrorText.message(for: error)
        }
        load()
    }
}
