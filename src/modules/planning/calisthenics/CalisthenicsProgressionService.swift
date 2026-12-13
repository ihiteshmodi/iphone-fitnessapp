import Foundation

public enum ExerciseKind: String, CaseIterable, Codable, Equatable, Sendable {
    case weightlifting = "weightlifting"
    case calisthenics = "calisthenics"
    /// Cardio, mobility and stretches: done and checked off, never progressed.
    case maintenance = "maintenance"

    public var title: String {
        switch self {
        case .weightlifting: return "Weightlifting"
        case .calisthenics: return "Calisthenics"
        case .maintenance: return "Maintenance / Cardio / Mobility"
        }
    }

    /// Maintenance work has no weight or rep progression, so it never raises trend, PR or stagnation messages.
    public var tracksProgress: Bool { self != .maintenance }
}

/// What a maintenance exercise's planned number counts: 15 (min) on a StairMaster, 30 (s) per stretch.
public enum MeasureUnit: String, CaseIterable, Codable, Equatable, Sendable {
    case minutes = "min"
    case seconds = "sec"

    public var title: String { self == .minutes ? "Minutes" : "Seconds" }
    public var short: String { self == .minutes ? "min" : "s" }
}

public enum CalisthenicsMetricKind: String, CaseIterable, Codable, Equatable, Sendable {
    case reps = "reps"
    case seconds = "seconds"
    case pulses = "pulses"
    case cycles = "cycles"
    case steps = "steps"

    public var unitLabel: String {
        switch self {
        case .reps: return "reps"
        case .seconds: return "sec"
        case .pulses: return "pulses"
        case .cycles: return "cycles"
        case .steps: return "steps"
        }
    }
}

public struct CalisthenicsGateSpec: Equatable, Sendable {
    public let requiredSets: Int
    public let targetValue: Int
    public let metricKind: CalisthenicsMetricKind

    public func passes(setValues: [Int]) -> Bool {
        let valid = setValues.filter { $0 >= targetValue }
        return valid.count >= requiredSets
    }

    public static func parse(gate: String, prescription: String = "") -> CalisthenicsGateSpec {
        let lower = gate.lowercased()

        let kind: CalisthenicsMetricKind = {
            if lower.contains("pulse") { return .pulses }
            if lower.contains("cycle") { return .cycles }
            if lower.contains("step") { return .steps }
            if lower.range(of: #"\d+\s*s\b"#, options: .regularExpression) != nil {
                return .seconds
            }
            if lower.contains("hold") && !lower.contains("rep") {
                return .seconds
            }
            return .reps
        }()

        // Match `<sets>x<target>` or `<sets> reps x <target>s` (e.g. "3x4 reps", "4x15s", "3x8-12 reps", "5 reps x 5s hold")
        if let regex = try? NSRegularExpression(pattern: #"(\d+)\s*(?:reps?\s*)?x\s*(\d+)"#, options: .caseInsensitive),
           let m = regex.firstMatch(in: gate, range: NSRange(gate.startIndex..., in: gate)),
           let r1 = Range(m.range(at: 1), in: gate),
           let r2 = Range(m.range(at: 2), in: gate),
           let sets = Int(gate[r1]),
           let target = Int(gate[r2]) {
            return CalisthenicsGateSpec(requiredSets: max(1, sets), targetValue: max(1, target), metricKind: kind)
        }

        // Single-set / consecutive benchmark gate (e.g. "30s unbroken", "15 wall HSPUs", "5s float + full straight-arm press")
        if let regex = try? NSRegularExpression(pattern: #"(\d+)"#),
           let m = regex.firstMatch(in: gate, range: NSRange(gate.startIndex..., in: gate)),
           let r1 = Range(m.range(at: 1), in: gate),
           let target = Int(gate[r1]) {
            return CalisthenicsGateSpec(requiredSets: 1, targetValue: max(1, target), metricKind: kind)
        }

        return CalisthenicsGateSpec(requiredSets: 3, targetValue: 5, metricKind: kind)
    }
}

public struct CalisthenicsSubStepDraft: Equatable, Sendable {
    public var step: Int
    public var name: String
    public var prescription: String
    public var gate: String

    public init(step: Int, name: String, prescription: String, gate: String) {
        self.step = max(1, step)
        self.name = name
        self.prescription = prescription
        self.gate = gate
    }
}

public struct CalisthenicsSubStep: Identifiable, Equatable, Sendable {
    public var id: Int { step }
    public let nodeId: String
    public let step: Int
    public let name: String
    public let prescription: String
    public let gate: String
    public let completed: Bool
    public let completedOn: ISODate?
    public let gateSpec: CalisthenicsGateSpec
}

public enum CalisthenicsNodeStatus: String, Equatable, Sendable {
    case locked
    case unlocked
    case mastered

    public var title: String {
        switch self {
        case .locked: return "Locked"
        case .unlocked: return "Unlocked"
        case .mastered: return "Mastered"
        }
    }
}

public struct CalisthenicsNode: Identifiable, Equatable, Sendable {
    public var id: String { nodeId }
    public let nodeId: String
    public let pipelineId: String
    public let name: String
    public let slot: String
    public let unlockedBy: [String]
    public let nextNodes: [String]
    public let tendonSafetyLock: Bool
    public let manualUnlocked: Bool
    public let mastered: Bool
    public let activeStep: Int
    public let assignedDayIds: [Int]?
    public let position: Int
    public let status: CalisthenicsNodeStatus
    public let subSteps: [CalisthenicsSubStep]

    public var currentSubStep: CalisthenicsSubStep? {
        subSteps.first(where: { $0.step == activeStep }) ?? subSteps.first(where: { !$0.completed }) ?? subSteps.last
    }
}

public struct CalisthenicsPipeline: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let position: Int
    public let nodes: [CalisthenicsNode]
}

public struct CalisthenicsWorkoutCard: Identifiable, Equatable, Sendable {
    public var id: String { nodeId }
    public let nodeId: String
    public let pipelineId: String
    public let pipelineName: String
    public let nodeName: String
    public let slot: String
    public let tendonSafetyLock: Bool
    public let activeSubStep: CalisthenicsSubStep
    public let totalSteps: Int
    public let setsLoggedToday: Int
    public let bestValueToday: Int?
    public let isDoneToday: Bool
}

public struct CalisthenicsLogOutcome: Equatable, Sendable {
    public let graduatedStep: Bool
    public let newActiveStep: Int
    public let masteredNode: Bool
    public let newlyUnlockedNodeIds: [String]
}

public struct CalisthenicsProgressionPoint: Identifiable, Equatable, Sendable {
    public let id: Int
    public let performedOn: ISODate
    public let dateLabel: String
    public let step: Int
    public let setsCompleted: Int
    public let bestValue: Int
    public let metricKind: CalisthenicsMetricKind
    public let graduatedStep: Bool

    /// Monotonic composite level (`Step * 100 + min(99, repsOrSeconds)`) so step graduations never look like weight drops.
    public var compositeProgressScore: Double {
        Double(step * 100) + min(99.0, Double(bestValue))
    }

    public var summaryBadge: String {
        "Step \(step) · \(setsCompleted)×\(bestValue) \(metricKind.unitLabel)\(graduatedStep ? " ★" : "")"
    }
}

public enum WorkoutUnifiedDayItem: Identifiable, Equatable {
    case weightlifting(WorkoutExercise)
    case calisthenics(CalisthenicsWorkoutCard)

    public var id: String { itemKey }

    public var itemKey: String {
        switch self {
        case .weightlifting(let ex): return "lift:\(ex.planEntryId)"
        case .calisthenics(let card): return "cali:\(card.nodeId)"
        }
    }

    public var displayTitle: String {
        switch self {
        case .weightlifting(let ex): return ex.name
        case .calisthenics(let card): return card.nodeName
        }
    }

    public var isDone: Bool {
        switch self {
        case .weightlifting(let ex): return ex.isDone
        case .calisthenics(let card): return card.isDoneToday
        }
    }
}

public struct CalisthenicsImportSummary: Equatable, Sendable {
    public let pipelinesUpserted: Int
    public let nodesUpserted: Int
}

public final class CalisthenicsProgressionService {
    private let db: Database

    public init(_ db: Database) {
        self.db = db
    }

    // MARK: - Read DAG

    public func pipelines() throws -> [CalisthenicsPipeline] {
        let pRows = try db.query("SELECT id, name, position FROM calisthenics_pipelines ORDER BY position ASC, id ASC")
        let nRows = try db.query("SELECT * FROM calisthenics_nodes ORDER BY position ASC, node_id ASC")
        let sRows = try db.query("SELECT * FROM calisthenics_sub_steps ORDER BY node_id ASC, step ASC")

        var stepsByNode: [String: [CalisthenicsSubStep]] = [:]
        for sr in sRows {
            let nid = sr.text("node_id")
            let presc = sr.text("prescription")
            let gate = sr.text("gate")
            stepsByNode[nid, default: []].append(CalisthenicsSubStep(
                nodeId: nid,
                step: sr.int("step"),
                name: sr.text("name"),
                prescription: presc,
                gate: gate,
                completed: sr.int("completed") == 1,
                completedOn: sr.optionalText("completed_on").flatMap(ISODate.init),
                gateSpec: CalisthenicsGateSpec.parse(gate: gate, prescription: presc)
            ))
        }

        let masteredIds: Set<String> = Set(nRows.filter { $0.int("mastered") == 1 }.map { $0.text("node_id") })

        var nodesByPipeline: [String: [CalisthenicsNode]] = [:]
        for nr in nRows {
            let nid = nr.text("node_id")
            let pid = nr.text("pipeline_id")
            let unlockedBy = Self.decodeStringArray(nr.text("unlocked_by_json"))
            let nextNodes = Self.decodeStringArray(nr.text("next_nodes_json"))
            let isMastered = (nr.int("mastered") == 1)
            let isManual = (nr.int("manual_unlocked") == 1)
            let prereqsMet = unlockedBy.allSatisfy { masteredIds.contains($0) }
            let status: CalisthenicsNodeStatus = isMastered ? .mastered : ((isManual || prereqsMet) ? .unlocked : .locked)
            let dayIds: [Int]? = nr.optionalText("assigned_day_ids").flatMap(Self.decodeIntArray)

            nodesByPipeline[pid, default: []].append(CalisthenicsNode(
                nodeId: nid,
                pipelineId: pid,
                name: nr.text("name"),
                slot: nr.text("slot"),
                unlockedBy: unlockedBy,
                nextNodes: nextNodes,
                tendonSafetyLock: nr.int("tendon_safety_lock") == 1,
                manualUnlocked: isManual,
                mastered: isMastered,
                activeStep: max(1, nr.int("active_step")),
                assignedDayIds: dayIds,
                position: nr.int("position"),
                status: status,
                subSteps: stepsByNode[nid] ?? []
            ))
        }

        return pRows.map { pr in
            let pid = pr.text("id")
            return CalisthenicsPipeline(
                id: pid,
                name: pr.text("name"),
                position: pr.int("position"),
                nodes: nodesByPipeline[pid] ?? []
            )
        }
    }

    public func node(id nodeId: String) throws -> CalisthenicsNode? {
        for p in try pipelines() {
            if let found = p.nodes.first(where: { $0.nodeId == nodeId }) {
                return found
            }
        }
        return nil
    }

    // MARK: - Slot Mapping onto Workout Days

    public static func resolvedIsoWeekday(for day: PlanDay, allDays: [PlanDay]) -> Int? {
        if let wd = day.weekday { return wd }
        // Fallback when plan names days by numbers (Day 1 -> Mon, Day 2 -> Wed, Day 3 -> Fri, Day 4 -> Sat)
        if let idx = allDays.firstIndex(where: { $0.id == day.id }) {
            switch idx {
            case 0: return 1 // Mon
            case 1: return 3 // Wed
            case 2: return 5 // Fri
            case 3: return 6 // Sat
            default: return nil
            }
        }
        return nil
    }

    public static func slotMatches(slot: String, isoWeekday: Int?) -> Bool {
        let lower = slot.lowercased()
        if lower == "all_days" || lower == "daily" { return true }
        guard let wd = isoWeekday else { return false }
        switch lower {
        case "mon_wed_bridge":
            return wd == 1 || wd == 3
        case "mon_bridge", "mon_post":
            return wd == 1
        case "wed_post", "wed_bridge":
            return wd == 3
        case "fri_post", "fri_bridge":
            return wd == 5
        default:
            let tokens: [(String, Int)] = [
                ("mon", 1), ("tue", 2), ("wed", 3), ("thu", 4),
                ("fri", 5), ("sat", 6), ("sun", 7),
            ]
            let matchedDays = tokens.filter { lower.contains($0.0) }.map(\.1)
            return matchedDays.contains(wd)
        }
    }

    private static func slotSortRank(_ slot: String) -> Int {
        let lower = slot.lowercased()
        if lower.contains("bridge") { return 0 }
        if lower.contains("post") { return 1 }
        return 2
    }

    public func activeSlotCards(for day: PlanDay, allDays: [PlanDay], on date: ISODate) throws -> [CalisthenicsWorkoutCard] {
        let allPipelines = try pipelines()
        let isoWd = Self.resolvedIsoWeekday(for: day, allDays: allPipelines.isEmpty ? [] : allDays)

        let todayLogs = try db.query(
            "SELECT node_id, step, SUM(sets_completed) AS total_sets, MAX(reps_or_seconds) AS best_val FROM calisthenics_logs WHERE performed_on = ? GROUP BY node_id, step",
            [.text(date.string)]
        )
        // Sets belong to the step they were done on: a step unlocked today starts at 0, never with the previous step's sets.
        var loggedByNodeStep: [String: (sets: Int, best: Int)] = [:]
        for r in todayLogs {
            loggedByNodeStep["\(r.text("node_id"))|\(r.int("step"))"] = (r.int("total_sets"), r.int("best_val"))
        }

        var cards: [CalisthenicsWorkoutCard] = []
        for p in allPipelines {
            for n in p.nodes where n.status == .unlocked {
                let matchesDay: Bool
                if let explicit = n.assignedDayIds, !explicit.isEmpty {
                    matchesDay = explicit.contains(day.id)
                } else {
                    matchesDay = Self.slotMatches(slot: n.slot, isoWeekday: isoWd)
                }
                guard matchesDay, let step = n.currentSubStep else { continue }
                let logged = loggedByNodeStep["\(n.nodeId)|\(step.step)"]
                let setsToday = logged?.sets ?? 0
                let doneToday = setsToday >= step.gateSpec.requiredSets
                cards.append(CalisthenicsWorkoutCard(
                    nodeId: n.nodeId,
                    pipelineId: p.id,
                    pipelineName: p.name,
                    nodeName: n.name,
                    slot: n.slot,
                    tendonSafetyLock: n.tendonSafetyLock,
                    activeSubStep: step,
                    totalSteps: max(1, n.subSteps.count),
                    setsLoggedToday: setsToday,
                    bestValueToday: logged?.best,
                    isDoneToday: doneToday
                ))
            }
        }
        cards.sort { a, b in
            let rA = Self.slotSortRank(a.slot)
            let rB = Self.slotSortRank(b.slot)
            if rA != rB { return rA < rB }
            return a.nodeId < b.nodeId
        }
        return cards
    }

    private static func isLowerBodyExercise(_ ex: WorkoutExercise) -> Bool {
        let m = (ex.muscle ?? "").lowercased()
        let lowerMuscles = ["quads", "hamstrings", "glutes", "calves", "shins", "abductors", "adductors", "legs", "lower body"]
        if lowerMuscles.contains(where: { m.contains($0) }) {
            return true
        }
        let n = ex.name.lowercased()
        let lowerKeywords = ["squat", "leg ", "calf", "calves", "shin", "hip abduction", "hip adduction", "pull through", "stiff leg", "lunge"]
        return lowerKeywords.contains(where: { n.contains($0) })
    }

    /// Merges Weightlifting `WorkoutExercise` rows and unlocked `CalisthenicsWorkoutCard` skills into ONE unified list per day:
    /// - Respects user drag-and-drop order saved in `calisthenics_day_order`
    /// - Places `*_bridge` skills automatically right after lower-body exercises and before upper-body lifts when not yet customized
    /// - Converts standalone `exercise_type == 'calisthenics'` library exercises on the day into inline `CALISTHENICS` skill cards
    public func unifiedDayItems(
        day: PlanDay,
        allDays: [PlanDay],
        exercises: [WorkoutExercise],
        on date: ISODate
    ) throws -> [WorkoutUnifiedDayItem] {
        try ensureDayOrderTable()
        let slotCards = try activeSlotCards(for: day, allDays: allDays, on: date)

        // Check if any planned exercise on this day was created with exercise_type == 'calisthenics'
        let caliExerciseIds: Set<Int> = Set(
            try db.query("SELECT id FROM exercises WHERE exercise_type = 'calisthenics'").map { $0.int("id") }
        )

        var defaultOrder: [WorkoutUnifiedDayItem] = []
        let bridgeCards = slotCards.filter { $0.slot.lowercased().contains("bridge") }
        let postCards = slotCards.filter { !$0.slot.lowercased().contains("bridge") }

        // Find the transition index right after the leading lower-body block (if legs precede upper body)
        var lastLeadingLowerIdx: Int? = nil
        for (idx, ex) in exercises.enumerated() {
            if Self.isLowerBodyExercise(ex) && (lastLeadingLowerIdx == nil || idx == lastLeadingLowerIdx! + 1) {
                lastLeadingLowerIdx = idx
            }
        }
        let hasUpperAfterLower = lastLeadingLowerIdx.map { $0 < exercises.count - 1 } ?? false

        if !hasUpperAfterLower {
            // If day has no leading leg block before upper body, bridge cards lead or sit before upper-body work
            for c in bridgeCards {
                defaultOrder.append(.calisthenics(c))
            }
        }

        for (idx, ex) in exercises.enumerated() {
            if caliExerciseIds.contains(ex.exerciseId) {
                let autoNodeId = "ex_\(ex.exerciseId)"
                if try node(id: autoNodeId) == nil {
                    try upsertPipeline(id: "custom_workout_skills", name: "Custom Workout Calisthenics")
                    let repsLabel = ex.plannedMinReps == ex.plannedMaxReps
                        ? "\(ex.sets)x\(ex.plannedMaxReps) reps"
                        : "\(ex.sets)x\(ex.plannedMinReps)-\(ex.plannedMaxReps) reps"
                    let gateLabel = "\(ex.sets)x\(ex.plannedMaxReps) reps"
                    try upsertNode(
                        nodeId: autoNodeId,
                        pipelineId: "custom_workout_skills",
                        name: ex.name,
                        slot: "day_\(day.position)",
                        unlockedBy: [],
                        nextNodes: [],
                        tendonSafetyLock: false,
                        assignedDayIds: [day.id],
                        subSteps: [
                            CalisthenicsSubStepDraft(step: 1, name: ex.name, prescription: repsLabel, gate: gateLabel),
                        ]
                    )
                }
                if let customNode = try node(id: autoNodeId), let step = customNode.currentSubStep {
                    let logRow = try db.query(
                        "SELECT SUM(sets_completed) AS s, MAX(reps_or_seconds) AS b FROM calisthenics_logs WHERE performed_on = ? AND node_id = ?",
                        [.text(date.string), .text(autoNodeId)]
                    ).first
                    let setsToday = logRow?.int("s") ?? 0
                    let card = CalisthenicsWorkoutCard(
                        nodeId: autoNodeId,
                        pipelineId: customNode.pipelineId,
                        pipelineName: "Custom Workout Calisthenics",
                        nodeName: customNode.name,
                        slot: customNode.slot,
                        tendonSafetyLock: customNode.tendonSafetyLock,
                        activeSubStep: step,
                        totalSteps: max(1, customNode.subSteps.count),
                        setsLoggedToday: setsToday,
                        bestValueToday: logRow?.optionalInt("b"),
                        isDoneToday: setsToday >= step.gateSpec.requiredSets
                    )
                    if !defaultOrder.contains(where: { $0.itemKey == "cali:\(autoNodeId)" }) {
                        defaultOrder.append(.calisthenics(card))
                    }
                }
            } else {
                defaultOrder.append(.weightlifting(ex))
            }

            if hasUpperAfterLower, idx == lastLeadingLowerIdx {
                for c in bridgeCards where !defaultOrder.contains(where: { $0.itemKey == "cali:\(c.nodeId)" }) {
                    defaultOrder.append(.calisthenics(c))
                }
            }
        }

        for c in postCards where !defaultOrder.contains(where: { $0.itemKey == "cali:\(c.nodeId)" }) {
            defaultOrder.append(.calisthenics(c))
        }

        // Apply custom saved positions from `calisthenics_day_order` when present
        let savedRows = try db.query(
            "SELECT item_key, position FROM calisthenics_day_order WHERE day_id = ? ORDER BY position ASC",
            [.int(Int64(day.id))]
        )
        guard !savedRows.isEmpty else { return defaultOrder }

        var byKey: [String: WorkoutUnifiedDayItem] = [:]
        for item in defaultOrder { byKey[item.itemKey] = item }

        var ordered: [WorkoutUnifiedDayItem] = []
        var usedKeys: Set<String> = []
        for r in savedRows {
            let k = r.text("item_key")
            if let item = byKey[k], usedKeys.insert(k).inserted {
                ordered.append(item)
            }
        }
        // Append any newly added exercises or newly unlocked skills in their natural relative spot
        for item in defaultOrder where !usedKeys.contains(item.itemKey) {
            ordered.append(item)
        }
        return ordered
    }

    public func saveUnifiedDayOrder(dayId: Int, orderedItemKeys: [String]) throws {
        try ensureDayOrderTable()
        try db.transaction {
            try db.execute("DELETE FROM calisthenics_day_order WHERE day_id = ?", [.int(Int64(dayId))])
            for (idx, key) in orderedItemKeys.enumerated() {
                try db.execute(
                    "INSERT INTO calisthenics_day_order (day_id, item_key, position) VALUES (?, ?, ?)",
                    [.int(Int64(dayId)), .text(key), .int(Int64(idx + 1))]
                )
            }
            // Keep underlying weightlifting `plan_entries.position` aligned with the relative weightlifting order too
            let liftEntryIds: [Int] = orderedItemKeys.compactMap { key in
                guard key.hasPrefix("lift:") else { return nil }
                return Int(key.dropFirst(5))
            }
            for (idx, entryId) in liftEntryIds.enumerated() {
                try db.execute(
                    "UPDATE plan_entries SET position = ? WHERE id = ? AND day_id = ?",
                    [.int(Int64(idx + 1)), .int(Int64(entryId)), .int(Int64(dayId))]
                )
            }
        }
    }

    private func ensureDayOrderTable() throws {
        try db.execute("""
            CREATE TABLE IF NOT EXISTS calisthenics_day_order (
                day_id   INTEGER NOT NULL REFERENCES plan_days(id) ON DELETE CASCADE,
                item_key TEXT NOT NULL,
                position INTEGER NOT NULL,
                PRIMARY KEY (day_id, item_key)
            )
            """)
    }

    // MARK: - Logging & Gate Graduation Engine

    @discardableResult
    public func logStepSession(
        nodeId: String,
        performedOn: ISODate,
        setValues: [Int],
        cleanForm: Bool,
        tendonPainFree: Bool = true,
        loggedAtTs: Int64? = nil,
        notes: String? = nil
    ) throws -> CalisthenicsLogOutcome {
        let cleanSets = setValues.filter { $0 >= 0 }
        guard !cleanSets.isEmpty else {
            throw ValidationError("Enter at least one set of reps or hold seconds")
        }
        guard let beforeNode = try node(id: nodeId) else {
            throw ValidationError("Calisthenics skill node '\(nodeId)' not found")
        }
        guard let activeSub = beforeNode.currentSubStep else {
            throw ValidationError("Skill node '\(beforeNode.name)' has no sub-steps")
        }

        let previouslyUnlocked: Set<String> = Set(
            try pipelines().flatMap(\.nodes).filter { $0.status == .unlocked || $0.status == .mastered }.map(\.nodeId)
        )

        let gateMet = activeSub.gateSpec.passes(setValues: cleanSets)
        let safetyMet = !beforeNode.tendonSafetyLock || tendonPainFree
        let shouldGraduate = gateMet && cleanForm && safetyMet && !beforeNode.mastered
        let bestVal = cleanSets.max() ?? 0

        try db.transaction {
            try db.execute("""
                INSERT INTO calisthenics_logs
                    (performed_on, node_id, step, sets_completed, reps_or_seconds, metric_kind, clean_form, tendon_pain_free, graduated_step, logged_at_ts, notes)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """, [
                    .text(performedOn.string),
                    .text(nodeId),
                    .int(Int64(activeSub.step)),
                    .int(Int64(cleanSets.count)),
                    .int(Int64(bestVal)),
                    .text(activeSub.gateSpec.metricKind.rawValue),
                    .int(cleanForm ? 1 : 0),
                    .int(tendonPainFree ? 1 : 0),
                    .int(shouldGraduate ? 1 : 0),
                    .optional(loggedAtTs),
                    .optional(notes),
                ])

            if shouldGraduate {
                try db.execute(
                    "UPDATE calisthenics_sub_steps SET completed = 1, completed_on = ? WHERE node_id = ? AND step = ?",
                    [.text(performedOn.string), .text(nodeId), .int(Int64(activeSub.step))]
                )
                let remainingSteps = beforeNode.subSteps.filter { $0.step > activeSub.step && !$0.completed }
                if let nextStep = remainingSteps.first {
                    try db.execute(
                        "UPDATE calisthenics_nodes SET active_step = ? WHERE node_id = ?",
                        [.int(Int64(nextStep.step)), .text(nodeId)]
                    )
                } else {
                    try db.execute(
                        "UPDATE calisthenics_nodes SET mastered = 1, active_step = ? WHERE node_id = ?",
                        [.int(Int64(activeSub.step)), .text(nodeId)]
                    )
                }
            }
        }

        try clearDrafts(nodeId: nodeId)

        let afterPipelines = try pipelines()
        let afterNode = afterPipelines.flatMap(\.nodes).first(where: { $0.nodeId == nodeId })
        let newlyUnlocked = afterPipelines.flatMap(\.nodes)
            .filter { $0.status == .unlocked && !previouslyUnlocked.contains($0.nodeId) }
            .map(\.nodeId)

        if (afterNode?.mastered == true) && !beforeNode.mastered, let firstChild = newlyUnlocked.first {
            // Preserve the parent's exact custom day position for its newly unlocked successor
            try? db.execute(
                "UPDATE OR IGNORE calisthenics_day_order SET item_key = ? WHERE item_key = ?",
                [.text("cali:\(firstChild)"), .text("cali:\(nodeId)")]
            )
        }

        return CalisthenicsLogOutcome(
            graduatedStep: shouldGraduate,
            newActiveStep: afterNode?.activeStep ?? activeSub.step,
            masteredNode: (afterNode?.mastered == true) && !beforeNode.mastered,
            newlyUnlockedNodeIds: newlyUnlocked
        )
    }

    // MARK: Set-value drafts

    /// Keeps edited, unsaved set values for one step of one skill until the session is saved.
    public func saveDraft(nodeId: String, step: Int, setValues: [Int], at nowSec: Int64 = Int64(Date().timeIntervalSince1970)) throws {
        guard !setValues.isEmpty else { throw ValidationError("A draft needs at least one set") }
        let json = String(data: try JSONEncoder().encode(setValues), encoding: .utf8) ?? "[]"
        try db.execute("""
            INSERT INTO calisthenics_set_drafts (node_id, step, values_json, updated_at) VALUES (?, ?, ?, ?)
            ON CONFLICT(node_id, step) DO UPDATE SET values_json = excluded.values_json, updated_at = excluded.updated_at
            """, [.text(nodeId), .int(Int64(step)), .text(json), .int(nowSec)])
    }

    public func draft(nodeId: String, step: Int) throws -> [Int]? {
        guard let row = try db.query("SELECT values_json FROM calisthenics_set_drafts WHERE node_id = ? AND step = ?",
                                     [.text(nodeId), .int(Int64(step))]).first else { return nil }
        return try? JSONDecoder().decode([Int].self, from: Data(row.text("values_json").utf8))
    }

    public func clearDrafts(nodeId: String) throws {
        try db.execute("DELETE FROM calisthenics_set_drafts WHERE node_id = ?", [.text(nodeId)])
    }

    public func progressionHistory(nodeId: String) throws -> [CalisthenicsProgressionPoint] {
        let rows = try db.query("""
            SELECT id, performed_on, step, sets_completed, reps_or_seconds, metric_kind, graduated_step
            FROM calisthenics_logs
            WHERE node_id = ?
            ORDER BY performed_on ASC, id ASC
            """, [.text(nodeId)])
        return rows.compactMap { r in
            guard let iso = ISODate(r.text("performed_on")) else { return nil }
            let kind = CalisthenicsMetricKind(rawValue: r.text("metric_kind")) ?? .reps
            return CalisthenicsProgressionPoint(
                id: r.int("id"),
                performedOn: iso,
                dateLabel: BodyWeightChartScale.shortDateLabel(iso),
                step: r.int("step"),
                setsCompleted: r.int("sets_completed"),
                bestValue: r.int("reps_or_seconds"),
                metricKind: kind,
                graduatedStep: r.int("graduated_step") == 1
            )
        }
    }

    // MARK: - In-App Editor CRUD & Manual Overrides

    public func upsertPipeline(id: String, name: String, position: Int? = nil) throws {
        let cleanId = Self.slug(id.isEmpty ? name : id)
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty, !cleanName.isEmpty else {
            throw ValidationError("Pipeline name cannot be empty")
        }
        let nextPos: Int
        if let position {
            nextPos = position
        } else {
            nextPos = (try db.query("SELECT COALESCE(MAX(position), 0) + 1 AS p FROM calisthenics_pipelines").first?.int("p")) ?? 1
        }
        try db.execute("""
            INSERT INTO calisthenics_pipelines (id, name, position)
            VALUES (?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET name = excluded.name, position = COALESCE(?, calisthenics_pipelines.position)
            """, [.text(cleanId), .text(cleanName), .int(Int64(nextPos)), .optional(position)])
    }

    public func deletePipeline(id: String) throws {
        try db.execute("DELETE FROM calisthenics_pipelines WHERE id = ?", [.text(id)])
    }

    public func upsertNode(
        nodeId: String,
        pipelineId: String,
        name: String,
        slot: String,
        unlockedBy: [String],
        nextNodes: [String],
        tendonSafetyLock: Bool,
        assignedDayIds: [Int]? = nil,
        subSteps: [CalisthenicsSubStepDraft]? = nil
    ) throws {
        try db.transaction {
            try upsertNodeBody(
                nodeId: nodeId,
                pipelineId: pipelineId,
                name: name,
                slot: slot,
                unlockedBy: unlockedBy,
                nextNodes: nextNodes,
                tendonSafetyLock: tendonSafetyLock,
                assignedDayIds: assignedDayIds,
                subSteps: subSteps
            )
        }
    }

    private func upsertNodeBody(
        nodeId: String,
        pipelineId: String,
        name: String,
        slot: String,
        unlockedBy: [String],
        nextNodes: [String],
        tendonSafetyLock: Bool,
        assignedDayIds: [Int]? = nil,
        subSteps: [CalisthenicsSubStepDraft]? = nil
    ) throws {
        let cleanNodeId = Self.slug(nodeId.isEmpty ? name : nodeId)
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSlot = slot.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanNodeId.isEmpty, !cleanName.isEmpty, !cleanSlot.isEmpty else {
            throw ValidationError("Node ID, name, and slot are required")
        }

        let unlockedJson = Self.encodeStringArray(unlockedBy)
        let nextJson = Self.encodeStringArray(nextNodes)
        let daysJson = assignedDayIds.map(Self.encodeIntArray)
        let existing = try db.query("SELECT position FROM calisthenics_nodes WHERE node_id = ?", [.text(cleanNodeId)]).first
        let pos: Int
        if let exPos = existing?.int("position") {
            pos = exPos
        } else {
            pos = (try db.query("SELECT COALESCE(MAX(position), 0) + 1 AS p FROM calisthenics_nodes WHERE pipeline_id = ?", [.text(pipelineId)]).first?.int("p")) ?? 1
        }

        try db.execute("""
            INSERT INTO calisthenics_nodes
                (node_id, pipeline_id, name, slot, unlocked_by_json, next_nodes_json, tendon_safety_lock, assigned_day_ids, position)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(node_id) DO UPDATE SET
                pipeline_id = excluded.pipeline_id,
                name = excluded.name,
                slot = excluded.slot,
                unlocked_by_json = excluded.unlocked_by_json,
                next_nodes_json = excluded.next_nodes_json,
                tendon_safety_lock = excluded.tendon_safety_lock,
                assigned_day_ids = excluded.assigned_day_ids
            """, [
                .text(cleanNodeId), .text(pipelineId), .text(cleanName), .text(cleanSlot),
                .text(unlockedJson), .text(nextJson), .int(tendonSafetyLock ? 1 : 0),
                .optional(daysJson), .int(Int64(pos)),
            ])

        if let subSteps, !subSteps.isEmpty {
            let prevCompleted = Dictionary(uniqueKeysWithValues: try db.query(
                "SELECT step, completed, completed_on FROM calisthenics_sub_steps WHERE node_id = ?",
                [.text(cleanNodeId)]
            ).map { ($0.int("step"), ($0.int("completed"), $0.optionalText("completed_on"))) })

            try db.execute("DELETE FROM calisthenics_sub_steps WHERE node_id = ?", [.text(cleanNodeId)])
            for draft in subSteps.sorted(by: { $0.step < $1.step }) {
                let prev = prevCompleted[draft.step]
                try db.execute("""
                    INSERT INTO calisthenics_sub_steps (node_id, step, name, prescription, gate, completed, completed_on)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """, [
                        .text(cleanNodeId),
                        .int(Int64(draft.step)),
                        .text(draft.name),
                        .text(draft.prescription),
                        .text(draft.gate),
                        .int(Int64(prev?.0 ?? 0)),
                        .optional(prev?.1),
                    ])
            }
        }
    }

    public func deleteNode(nodeId: String) throws {
        try db.execute("DELETE FROM calisthenics_nodes WHERE node_id = ?", [.text(nodeId)])
    }

    public func setManualUnlock(nodeId: String, unlocked: Bool) throws {
        try db.execute("UPDATE calisthenics_nodes SET manual_unlocked = ? WHERE node_id = ?", [.int(unlocked ? 1 : 0), .text(nodeId)])
    }

    public func overrideNodeProgress(nodeId: String, activeStep: Int, mastered: Bool) throws {
        try db.transaction {
            try db.execute(
                "UPDATE calisthenics_nodes SET active_step = ?, mastered = ?, manual_unlocked = CASE WHEN ? = 1 THEN 1 ELSE manual_unlocked END WHERE node_id = ?",
                [.int(Int64(max(1, activeStep))), .int(mastered ? 1 : 0), .int(activeStep > 1 || mastered ? 1 : 0), .text(nodeId)]
            )
            if mastered {
                try db.execute("UPDATE calisthenics_sub_steps SET completed = 1 WHERE node_id = ?", [.text(nodeId)])
            } else {
                try db.execute("UPDATE calisthenics_sub_steps SET completed = CASE WHEN step < ? THEN 1 ELSE 0 END WHERE node_id = ?",
                               [.int(Int64(activeStep)), .text(nodeId)])
            }
        }
    }

    // MARK: - JSON Import / Export

    public func exportJSON() throws -> Data {
        let all = try pipelines()
        let pipelinesArr: [[String: Any]] = all.map { p in
            let nodesArr: [[String: Any]] = p.nodes.map { n in
                var obj: [String: Any] = [
                    "node_id": n.nodeId,
                    "name": n.name,
                    "slot": n.slot,
                    "unlocked_by": n.unlockedBy,
                    "tendon_safety_lock": n.tendonSafetyLock,
                    "manual_unlocked": n.manualUnlocked,
                    "mastered": n.mastered,
                    "active_step": n.activeStep,
                    "sub_steps": n.subSteps.map { s -> [String: Any] in
                        [
                            "step": s.step,
                            "name": s.name,
                            "prescription": s.prescription,
                            "gate": s.gate,
                            "completed": s.completed,
                        ]
                    },
                    "next_nodes": n.nextNodes,
                ]
                if let dayIds = n.assignedDayIds {
                    obj["assigned_day_ids"] = dayIds
                }
                return obj
            }
            return [
                "id": p.id,
                "name": p.name,
                "nodes": nodesArr,
            ]
        }
        return try JSONSerialization.data(withJSONObject: ["pipelines": pipelinesArr], options: [.prettyPrinted, .sortedKeys])
    }

    @discardableResult
    public func importJSON(_ data: Data, preserveProgress: Bool = true) throws -> CalisthenicsImportSummary {
        let rawText = FoodDietJsonService.stripMarkdownFences(String(decoding: data, as: UTF8.self))
        guard let cleaned = rawText.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: cleaned) as? [String: Any],
              let pipelinesArr = root["pipelines"] as? [[String: Any]], !pipelinesArr.isEmpty else {
            throw ValidationError("Invalid Calisthenics pipelines JSON")
        }

        return try db.transaction {
            var pCount = 0
            var nCount = 0

            for (pIdx, pObj) in pipelinesArr.enumerated() {
                let pid = ((pObj["id"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let pName = ((pObj["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !pid.isEmpty, !pName.isEmpty else {
                    throw ValidationError("Every calisthenics pipeline requires id and name")
                }
                try upsertPipeline(id: pid, name: pName, position: pIdx + 1)
                pCount += 1

                let nodesArr = (pObj["nodes"] as? [[String: Any]]) ?? []
                for (nIdx, nObj) in nodesArr.enumerated() {
                    let nid = ((nObj["node_id"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let nName = ((nObj["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let slot = ((nObj["slot"] as? String) ?? "mon_post").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !nid.isEmpty, !nName.isEmpty else {
                        throw ValidationError("Every calisthenics node requires node_id and name")
                    }

                    let unlockedBy = (nObj["unlocked_by"] as? [String]) ?? []
                    let nextNodes = (nObj["next_nodes"] as? [String]) ?? []
                    let tendonLock = (nObj["tendon_safety_lock"] as? Bool) ?? false
                    let assignedDays = nObj["assigned_day_ids"] as? [Int]
                    let stepDicts = (nObj["sub_steps"] as? [[String: Any]]) ?? []
                    let stepDrafts: [CalisthenicsSubStepDraft] = stepDicts.enumerated().map { sIdx, sObj in
                        CalisthenicsSubStepDraft(
                            step: (sObj["step"] as? NSNumber)?.intValue ?? (sIdx + 1),
                            name: (sObj["name"] as? String) ?? "Step \(sIdx + 1)",
                            prescription: (sObj["prescription"] as? String) ?? "3x5 reps",
                            gate: (sObj["gate"] as? String) ?? "3x5 reps"
                        )
                    }

                    let existedBefore = !(try db.query("SELECT 1 FROM calisthenics_nodes WHERE node_id = ?", [.text(nid)]).isEmpty)
                    try upsertNodeBody(
                        nodeId: nid,
                        pipelineId: pid,
                        name: nName,
                        slot: slot,
                        unlockedBy: unlockedBy,
                        nextNodes: nextNodes,
                        tendonSafetyLock: tendonLock,
                        assignedDayIds: assignedDays,
                        subSteps: stepDrafts
                    )
                    try db.execute("UPDATE calisthenics_nodes SET position = ? WHERE node_id = ?", [.int(Int64(nIdx + 1)), .text(nid)])

                    if !preserveProgress || !existedBefore {
                        if let manual = nObj["manual_unlocked"] as? Bool {
                            try db.execute("UPDATE calisthenics_nodes SET manual_unlocked = ? WHERE node_id = ?", [.int(manual ? 1 : 0), .text(nid)])
                        }
                        if let mastered = nObj["mastered"] as? Bool {
                            try db.execute("UPDATE calisthenics_nodes SET mastered = ? WHERE node_id = ?", [.int(mastered ? 1 : 0), .text(nid)])
                        }
                        if let active = (nObj["active_step"] as? NSNumber)?.intValue, active >= 1 {
                            try db.execute("UPDATE calisthenics_nodes SET active_step = ? WHERE node_id = ?", [.int(Int64(active)), .text(nid)])
                        }
                    }
                    nCount += 1
                }
            }
            return CalisthenicsImportSummary(pipelinesUpserted: pCount, nodesUpserted: nCount)
        }
    }

    // MARK: - Helpers

    private static func slug(_ raw: String) -> String {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let mapped = lower.map { c -> Character in
            (c.isLetter || c.isNumber || c == "_") ? c : "_"
        }
        return String(mapped).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }

    private static func encodeStringArray(_ arr: [String]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: arr) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func decodeStringArray(_ raw: String) -> [String] {
        guard let data = raw.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [String] else { return [] }
        return arr
    }

    private static func encodeIntArray(_ arr: [Int]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: arr) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func decodeIntArray(_ raw: String) -> [Int]? {
        guard let data = raw.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [Int] else { return nil }
        return arr
    }
}
