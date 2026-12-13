import Foundation

/// One warm-up: a share of the working weight to lift lightly before the main set.
public struct WarmupStep: Equatable {
    public let percent: Int
    public let weightKg: Double

    public init(percent: Int, weightKg: Double) {
        self.percent = percent
        self.weightKg = weightKg
    }
}

public enum WarmupPlan {
    /// Driven by `AppDefaultsStore.warmupPercents` (default `70%, 90%`).
    /// 1 warm-up: first configured %. 2: first two %. 3: three % steps. Weights rounded to 2 decimals.
    public static func steps(count: Int, workingWeight: Double?, configuredPercents: [Double] = [0.70, 0.90]) -> [WarmupStep] {
        guard let workingWeight, count > 0 else { return [] }
        let normalizedInts: [Int] = {
            let parsed = configuredPercents.map { raw -> Int in
                let pct = raw <= 1.5 ? raw * 100.0 : raw
                return max(20, min(98, Int(pct.rounded())))
            }
            return parsed.isEmpty ? [70, 90] : parsed
        }()
        let percents: [Int]
        switch count {
        case 1:
            percents = [normalizedInts[0]]
        case 2:
            if normalizedInts.count >= 2 {
                percents = Array(normalizedInts.prefix(2))
            } else {
                percents = [normalizedInts[0], min(95, normalizedInts[0] + 15)]
            }
        case 3:
            if normalizedInts.count >= 3 {
                percents = Array(normalizedInts.prefix(3))
            } else if normalizedInts.count == 2 {
                percents = [max(40, normalizedInts[0] - 15), normalizedInts[0], normalizedInts[1]]
            } else {
                percents = [max(40, normalizedInts[0] - 15), normalizedInts[0], min(95, normalizedInts[0] + 15)]
            }
        default:
            percents = []
        }
        return percents.map { WarmupStep(percent: $0, weightKg: pyRound(workingWeight * Double($0) / 100, 2)) }
    }
}

public struct DetailTarget: Equatable {
    public let sets: Int
    /// Warm-up sets planned for this exercise (reference only).
    public let warmupSets: Int
    public let warmups: [WarmupStep]
    public let minReps: Double
    public let maxReps: Double
    public let workingWeight: Double?
    public let warmup75: Double?
    public let warmup90: Double?
    /// nil while deload is on.
    public let recommendation: TargetRecommendation?
}

public enum RepRange {
    /// Where the reps in the "Add set" form start: the average of the range, rounded up (8 to 16 gives 12, 10 to 15 gives 13).
    public static func middle(min: Double, max: Double) -> Int {
        Swift.max(1, Int(((min + max) / 2).rounded(.up)))
    }
}

/// What the "Add set" form starts with.
public struct SetFormPrefill: Equatable {
    public let weightKg: Double?
    public let reps: Int
}

public struct ExerciseDetail: Equatable {
    public let exercise: Exercise
    public let hasHistory: Bool
    public let isDeload: Bool
    public let target: DetailTarget
    /// Newest session strictly before today.
    public let lastSession: ExerciseSession?
    /// Today's aim, e.g. "Increase reps: beat 9 reps at 54 kg".
    public let aim: String
    /// Last 6 sessions (today included), oldest first, for the chart.
    public let sessions: [ExerciseSession]
    public let trend: ExerciseTrend
    /// Up to 10 sessions strictly before today, newest first.
    public let history: [ExerciseSession]
    public let todaySets: [PerformedSet]
    /// Best estimated 1RM among today's sets; nil before the first set today.
    public let todayOneRepMax: Double?
    /// The answer to the clean-form question for today; nil until it is answered.
    public let todayCleanForm: Bool?
    /// Today reached the top of the rep range and the clean-form question has not been answered yet.
    public let needsFormAnswer: Bool
    /// Sessions (in the chart or not) that reached the top of the rep range: PR, or not clean.
    public let sessionMarks: [ISODate: SessionMark]
    /// What to do next: take the heavier weight after a PR, or repeat the weight for clean reps.
    public let progression: Progression
    public let targetSets: Int
    public let prefill: SetFormPrefill
    /// The muscles this exercise trains (chosen by the user, or automatic).
    public let muscles: ExerciseMuscles

    /// The aim split for the "Do today" card: a short pill and an optional hint.
    public var aimSummary: AimSummary { AimSummary.make(from: aim) }
}

/// "Increase reps: beat 9 reps at 54 kg" as a pill ("Increase reps") and a hint ("Beat 9 reps at 54 kg").
public struct AimSummary: Equatable {
    public let pill: String
    public let hint: String?

    public init(pill: String, hint: String?) {
        self.pill = pill
        self.hint = hint
    }

    public static func make(from aim: String) -> AimSummary {
        guard let colon = aim.range(of: ": ") else { return AimSummary(pill: aim, hint: nil) }
        let pill = String(aim[..<colon.lowerBound])
        let hint = String(aim[colon.upperBound...])
        return AimSummary(pill: pill == "Bring to maintenance" ? "Maintain" : pill, hint: hint.prefix(1).uppercased() + hint.dropFirst())
    }
}

/// The warm-up steps shown next to the working weight, as percentages of it.
public enum WarmupLabels {
    public static let percentages = [70, 90]
}

public final class ExerciseDetailService {
    private let db: Database
    private let clock: AppClock

    public init(_ db: Database, clock: AppClock) {
        self.db = db
        self.clock = clock
    }

    public func detail(exerciseId: Int, dayId: Int) throws -> ExerciseDetail {
        let settings = try SettingsRepository(db).load()
        guard let entry = try PlanReader(db: db).entry(dayId: dayId, exerciseId: exerciseId) else {
            throw ValidationError("Exercise is not planned on this day")
        }

        let history = SetHistoryReader(db: db)
        let today = clock.today()
        let allSets = try history.sets(exerciseId: exerciseId, since: settings.historyStartDate)
        if !entry.exercise.exerciseType.tracksProgress {
            return try maintenanceDetail(entry: entry, history: history, allSets: allSets)
        }
        let sets = ProgressSets.filter(allSets, ignoreDeload: settings.ignoreDeloadSessions)
        let heaviest = HeaviestSet.of(sets)
        let target = WorkoutTargetCalculator.target(heaviest: heaviest, minReps: entry.minReps, maxReps: entry.maxReps,
                                                    deload: settings.deload)

        let sessions = SessionHistory.sessions(from: sets)
        let answers = try FormChecks(db).answers(exerciseId: exerciseId)
        let progression = ProgressionCalculator.progression(sessions: sessions, minReps: entry.minReps, maxReps: entry.maxReps,
                                                            answers: answers, today: today, deloadActive: settings.deload.enabled)
        // After a PR the working weight for today is the heavier weight; the warm-ups follow it.
        var shownWorking = target.workingWeight
        var aim = Self.aim(target: target, lastSession: sessions.filter { $0.date < today }.last)
        switch progression {
        case .pr(let next, _, _, _, let isToday) where !isToday:
            shownWorking = next
            aim = "Increase weight: go to \(Self.format(next)) kg"
        case .pr(let next, _, _, _, _):
            aim = "Increase weight: go to \(Self.format(next)) kg next time"
        case .repeatForCleanReps(let weight):
            aim = "Repeat: aim for clean reps at \(Self.format(weight)) kg"
        case .none:
            break
        }
        let lastSession = sessions.filter { $0.date < today }.last
        // The history list is a log, so it keeps deload sessions (their sets carry the deload flag).
        let loggedBefore = SessionHistory.sessions(from: allSets).filter { $0.date < today }

        let todaySets = try history.sets(exerciseId: exerciseId, on: today)
        let todayCleanForm = try FormChecks(db).answer(exerciseId: exerciseId, on: today)
        let reachedTopReps = !settings.deload.enabled && todaySets.contains { $0.reps >= entry.maxReps }
        let configuredWarmupPercents = (try? AppDefaultsStore(db).load().warmupPercents) ?? [0.70, 0.90]

        return ExerciseDetail(
            exercise: entry.exercise,
            hasHistory: heaviest != nil,
            isDeload: settings.deload.enabled,
            target: DetailTarget(sets: entry.sets, warmupSets: entry.warmupSets,
                                 warmups: WarmupPlan.steps(count: entry.warmupSets, workingWeight: shownWorking, configuredPercents: configuredWarmupPercents), minReps: target.minReps, maxReps: target.maxReps,
                                 workingWeight: shownWorking, warmup75: target.warmup75, warmup90: target.warmup90,
                                 recommendation: target.recommendation),
            lastSession: lastSession,
            aim: aim,
            sessions: Array(sessions.suffix(Self.chartSessions)),
            trend: ExerciseTrend.classify(sessions.map(\.estimatedOneRepMax)),
            history: Array(loggedBefore.reversed().prefix(Self.historySessions)),
            todaySets: todaySets,
            todayOneRepMax: todaySets.map { OneRepMax.estimate(weightKg: $0.weightKg, reps: $0.reps) }.max(),
            todayCleanForm: todayCleanForm,
            needsFormAnswer: reachedTopReps && todayCleanForm == nil,
            sessionMarks: ProgressionCalculator.marks(of: sessions, maxReps: entry.maxReps, answers: answers, today: today),
            progression: progression,
            targetSets: entry.sets,
            prefill: SetFormPrefill(weightKg: shownWorking, reps: RepRange.middle(min: target.minReps, max: target.maxReps)),
            muscles: try ExerciseMuscleService(db).muscles(exerciseId: exerciseId))
    }

    /// Cardio and mobility: the aim is the planned amount, and there is no trend, PR, warm-up or clean-form question.
    private func maintenanceDetail(entry: PlanEntryRow, history: SetHistoryReader, allSets: [PerformedSet]) throws -> ExerciseDetail {
        let today = clock.today()
        let unit = entry.exercise.measureUnit.short
        let amount = String(entry.minReps)
        let plan = entry.sets > 1 ? "\(entry.sets) × \(amount) \(unit)" : "\(amount) \(unit)"
        let sessions = SessionHistory.sessions(from: allSets)
        let todaySets = try history.sets(exerciseId: entry.exercise.id, on: today)
        let loggedBefore = sessions.filter { $0.date < today }
        return ExerciseDetail(
            exercise: entry.exercise, hasHistory: !allSets.isEmpty, isDeload: false,
            target: DetailTarget(sets: entry.sets, warmupSets: 0, warmups: [], minReps: Double(entry.minReps), maxReps: Double(entry.maxReps),
                                 workingWeight: nil, warmup75: nil, warmup90: nil, recommendation: nil),
            lastSession: loggedBefore.last, aim: "Maintain: \(plan)", sessions: [],
            trend: ExerciseTrend(status: .notTracked, percentChange: nil),
            history: Array(loggedBefore.reversed().prefix(Self.historySessions)),
            todaySets: todaySets, todayOneRepMax: nil, todayCleanForm: nil, needsFormAnswer: false, sessionMarks: [:], progression: .none,
            targetSets: entry.sets, prefill: SetFormPrefill(weightKg: 0, reps: entry.minReps),
            muscles: try ExerciseMuscleService(db).muscles(exerciseId: entry.exercise.id))
    }

    /// Saves the how-to text in the library, so every day that uses the exercise shows it.
    public func updateInstructions(exerciseId: Int, instructions: String?) throws {
        let library = ExerciseRepository(db)
        guard let existing = try library.exercise(id: exerciseId) else { throw ValidationError("Exercise not found") }
        try library.update(id: exerciseId, name: existing.name, muscle: existing.muscle, instructions: instructions)
    }

    static let chartSessions = 6
    static let historySessions = 10

    private static func aim(target: WorkoutTarget, lastSession: ExerciseSession?) -> String {
        guard let weight = target.workingWeight else { return "No history yet" }
        let kg = "\(format(weight)) kg"
        guard let recommendation = target.recommendation else {
            return "Deload: \(format(target.minReps)) to \(format(target.maxReps)) reps at \(kg)"
        }
        switch recommendation {
        case .noHistory:
            return "No history yet"
        case .increaseWeight:
            return "Increase weight"
        case .increaseReps:
            let lastReps = lastSession?.sets.filter { pyRound($0.weightKg, 2) == weight }.map(\.reps).max()
            return "Increase reps: beat \(lastReps ?? target.repsAtMax ?? 0) reps at \(kg)"
        case .bringToMaintenance:
            return "Bring to maintenance: reach \(format(target.minReps)) reps at \(kg)"
        }
    }

    /// 54.0 -> "54", 43.2 -> "43.2".
    private static func format(_ value: Double) -> String {
        String(format: "%g", value)
    }
}
