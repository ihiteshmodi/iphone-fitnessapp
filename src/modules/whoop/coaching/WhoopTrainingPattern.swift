import Foundation

public struct WhoopTrainingSessionFact: Equatable, Sendable {
    public let day: ISODate
    public let kind: WhoopCardioSessionKind
    public let startTs: Int64
    public let endTs: Int64?
    public let strain: Double?
    public let zone4And5Seconds: Int

    public init(day: ISODate, kind: WhoopCardioSessionKind, startTs: Int64, endTs: Int64?, strain: Double?, zone4And5Seconds: Int) {
        self.day = day
        self.kind = kind
        self.startTs = startTs
        self.endTs = endTs
        self.strain = strain
        self.zone4And5Seconds = zone4And5Seconds
    }
}

public struct WhoopTrainingHistory: Equatable, Sendable {
    public var sessions: [WhoopTrainingSessionFact]
    public var dayStrain: [ISODate: Double]
    public var heavyLegDays: Set<ISODate>
    public var trainingDays: Set<ISODate>
    public var lastDeloadOn: ISODate?

    public init(sessions: [WhoopTrainingSessionFact] = [], dayStrain: [ISODate: Double] = [:], heavyLegDays: Set<ISODate> = [],
                trainingDays: Set<ISODate> = [], lastDeloadOn: ISODate? = nil) {
        self.sessions = sessions
        self.dayStrain = dayStrain
        self.heavyLegDays = heavyLegDays
        self.trainingDays = trainingDays
        self.lastDeloadOn = lastDeloadOn
    }
}

public struct WhoopTrainingPattern: Equatable, Sendable {
    public var hasEnoughTrainingData = false
    public var backToBackHardDays = false
    public var sameDayCardioLiftingGapHours: Double?
    public var hardTrainingToSleepHours: Double?
    public var intervalNearHeavyLegDay = false
    public var trainingBlockWeek = 1
    public var consecutiveCardioRestDays = 0
    public var daysSinceLongEndurance: Int?

    public init() {}

    /// A day with a whole-day strain or a session strain at or above this is a hard day.
    static let hardStrain = 14.0
    /// 10 minutes in Zone 4-5 makes a cardio session hard even when it was not logged as intervals.
    static let hardZoneSeconds = 600
    static let recentWindowDays = 7
    static let dataWindowDays = 14
    static let minTrainingDays = 2
    static let restDayLookbackDays = 30

    /// Works out the coaching-rule inputs from logged sessions. Nothing here reads the clock or the database.
    public static func analyze(on day: ISODate, history: WhoopTrainingHistory, sleepOnsetSec: Int64?) -> WhoopTrainingPattern {
        var result = WhoopTrainingPattern()
        let recent = (0..<recentWindowDays).map { day.adding(days: -$0) }
        let sessionsByDay = Dictionary(grouping: history.sessions, by: \.day)

        func isHard(_ session: WhoopTrainingSessionFact) -> Bool {
            if session.kind == .intervals || session.kind == .tempo { return true }
            if (session.strain ?? 0) >= hardStrain { return true }
            return session.kind != .lifting && session.zone4And5Seconds >= hardZoneSeconds
        }
        func isHardDay(_ d: ISODate) -> Bool {
            (history.dayStrain[d] ?? 0) >= hardStrain || (sessionsByDay[d] ?? []).contains(where: isHard)
        }

        result.hasEnoughTrainingData = (0..<dataWindowDays).filter { history.trainingDays.contains(day.adding(days: -$0)) }.count >= minTrainingDays
        result.backToBackHardDays = recent.contains { isHardDay($0) && isHardDay($0.adding(days: -1)) }

        let gaps = recent.compactMap { d -> Double? in
            let todays = sessionsByDay[d] ?? []
            let lifts = todays.filter { $0.kind == .lifting }
            let cardio = todays.filter { $0.kind != .lifting }
            let seconds = lifts.flatMap { lift in cardio.compactMap { run in gapSeconds(lift, run) } }
            return seconds.min().map { Double($0) / 3600.0 }
        }
        result.sameDayCardioLiftingGapHours = gaps.min()

        result.intervalNearHeavyLegDay = history.sessions.contains { session in
            session.kind != .lifting && isHard(session) && recent.contains(session.day)
                && (-1...1).contains { history.heavyLegDays.contains(session.day.adding(days: $0)) }
        }

        if let onset = sleepOnsetSec {
            let lastHardEnd = history.sessions.filter(isHard).compactMap(\.endTs).filter { $0 <= onset && onset - $0 <= 12 * 3600 }.max()
            result.hardTrainingToSleepHours = lastHardEnd.map { Double(onset - $0) / 3600.0 }
        }

        if let anchor = history.lastDeloadOn ?? history.trainingDays.min() {
            result.trainingBlockWeek = max(0, day.days(since: anchor)) / 7 + 1
        }

        let cardioDays = Set(history.sessions.filter { $0.kind != .lifting }.map(\.day))
        if let first = history.trainingDays.min() {
            var rest = 0
            var cursor = day.adding(days: -1)
            while !cardioDays.contains(day), cursor >= first, rest < restDayLookbackDays, !cardioDays.contains(cursor) {
                rest += 1
                cursor = cursor.adding(days: -1)
            }
            result.consecutiveCardioRestDays = rest
        }

        result.daysSinceLongEndurance = history.sessions.filter { $0.kind == .longEndurance && $0.day <= day }.map(\.day).max()
            .map { day.days(since: $0) }
        return result
    }

    /// Seconds between the end of the earlier session and the start of the later one; 0 when they overlap.
    private static func gapSeconds(_ a: WhoopTrainingSessionFact, _ b: WhoopTrainingSessionFact) -> Int64? {
        guard let aEnd = a.endTs, let bEnd = b.endTs else { return nil }
        if b.startTs >= aEnd { return b.startTs - aEnd }
        if a.startTs >= bEnd { return a.startTs - bEnd }
        return 0
    }
}

extension WhoopCoachingInput {
    /// Fills in the inputs that come from real sessions.
    public mutating func apply(_ pattern: WhoopTrainingPattern) {
        hasEnoughTrainingData = pattern.hasEnoughTrainingData
        backToBackHardDays = pattern.backToBackHardDays
        sameDayCardioLiftingGapHours = pattern.sameDayCardioLiftingGapHours
        hardTrainingToSleepHours = pattern.hardTrainingToSleepHours
        intervalNearHeavyLegDay = pattern.intervalNearHeavyLegDay
        trainingBlockWeek = max(1, pattern.trainingBlockWeek)
        consecutiveCardioRestDays = pattern.consecutiveCardioRestDays
        daysSinceLongEndurance = pattern.daysSinceLongEndurance
    }
}

extension WhoopTrainingHistory {
    /// A leg day is heavy from this many working sets of quads, hamstrings or glutes.
    static let heavyLegDayMinSets = 6

    /// Reads everything up to and including `day`. `dayStrain` is the whole-day strain from WHOOP, keyed by day.
    public static func load(fitnessDb: Database, upTo day: ISODate, dayStrain: [ISODate: Double]) throws -> WhoopTrainingHistory {
        let facts = try WorkoutSessionService(fitnessDb: fitnessDb).sessions()
            .filter { $0.countsAsWorkout && $0.performedOn <= day }
            .map { WhoopTrainingSessionFact(day: $0.performedOn, kind: $0.kind, startTs: $0.startTs, endTs: $0.endTs,
                                            strain: $0.strain, zone4And5Seconds: $0.zoneSeconds[4] + $0.zoneSeconds[5]) }

        let setDays = try fitnessDb.query("SELECT DISTINCT performed_on FROM set_logs WHERE performed_on <= ?", [.text(day.string)])
            .compactMap { ISODate($0.text("performed_on")) }

        let legRegions: Set<MuscleRegion> = [.quads, .hamstrings, .glutes]
        var legSets: [ISODate: Int] = [:]
        let recentFrom = day.adding(days: -(WhoopTrainingPattern.recentWindowDays + 1))
        for row in try fitnessDb.query("""
            SELECT performed_on, exercise_id, COUNT(*) AS n FROM set_logs
            WHERE is_deload = 0 AND performed_on BETWEEN ? AND ? GROUP BY performed_on, exercise_id
            """, [.text(recentFrom.string), .text(day.string)]) {
            guard let d = ISODate(row.text("performed_on")),
                  !(try TrainingRules.primaryRegions(row.int("exercise_id"), db: fitnessDb)).isDisjoint(with: legRegions) else { continue }
            legSets[d, default: 0] += row.int("n")
        }

        let lastDeload = try fitnessDb.query("SELECT MAX(performed_on) AS d FROM set_logs WHERE is_deload = 1 AND performed_on <= ?",
                                             [.text(day.string)]).first?.optionalText("d").flatMap(ISODate.init)

        return WhoopTrainingHistory(
            sessions: facts,
            dayStrain: dayStrain,
            heavyLegDays: Set(legSets.filter { $0.value >= heavyLegDayMinSets }.keys),
            trainingDays: Set(facts.map(\.day) + setDays),
            lastDeloadOn: lastDeload
        )
    }
}
