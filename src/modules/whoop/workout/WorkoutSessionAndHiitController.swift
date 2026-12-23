import Foundation

public struct WorkoutSessionRecord: Identifiable, Equatable, Sendable {
    public let id: String
    public var performedOn: ISODate
    public var kind: WhoopCardioSessionKind
    public var sport: String
    public var startTs: Int64
    public var endTs: Int64?
    public var activeKcal: Double?
    public var avgHr: Int?
    public var maxHr: Int?
    public var strain: Double?
    public var zoneSeconds: [Int] // [zone0, zone1, zone2, zone3, zone4, zone5]
    public var longEnduranceExempt: Bool
    public var notes: String?

    /// A post-meal walk is saved so its time still counts, but it is not a workout and is left out of workout lists.
    public var countsAsWorkout: Bool { sport != DetectedActivityKind.postMealWalk.sport }
}

/// What the owner says an auto-detected heart-rate rise was.
public enum DetectedActivityKind: CaseIterable, Equatable, Sendable {
    case postMealWalk, casualWalk, cardioRun, strength, cycling, sports, ignore

    public var title: String {
        switch self {
        case .postMealWalk: return "Post-Meal Walk"
        case .casualWalk: return "Casual Walk"
        case .cardioRun: return "Cardio / Run"
        case .strength: return "Strength"
        case .cycling: return "Cycling"
        case .sports: return "Sports"
        case .ignore: return "Ignore"
        }
    }

    /// The name saved on the session.
    public var sport: String { title }

    /// Nil for Ignore. Only Strength is lifting; the rest are cardio so coaching rules about intervals are not skewed.
    public var sessionKind: WhoopCardioSessionKind? {
        switch self {
        case .ignore: return nil
        case .strength: return .lifting
        default: return .easyCardio
        }
    }
}

public struct ExerciseHeartRateSummary: Identifiable, Equatable, Sendable {
    public var id: Int { exerciseId }
    public let exerciseId: Int
    public let exerciseName: String
    public let windowStartTs: Int64
    public let windowEndTs: Int64
    public let setCount: Int
    public let avgHr: Int?
    public let peakHr: Int?
    public let zoneSeconds: [Int]
}

public struct WorkoutExerciseTimelinePin: Identifiable, Equatable, Sendable {
    public let id: Int
    public let exerciseId: Int
    public let exerciseName: String
    public let tsSec: Int64
    public let setSummary: String
    public let bpmAtPin: Int
}

public struct WorkoutZoneNotificationEvent: Equatable, Sendable {
    public let tsSec: Int64
    public let zoneIndex: Int // 0..5
    public let bpm: Int
    public let title: String
    public let body: String
}

public enum LiveWorkoutZoneThemeRole: String, Equatable, Sendable {
    case neutralGrey
    case blue
    case emeraldGreen
    case amber
    case orange
    case crimson
}

/// What a heart-rate zone change may do during a workout. Both are off unless the owner turns them on.
public struct ZoneChangeAlerts: Equatable, Sendable {
    public var vibrate: Bool
    public var wakeScreen: Bool

    public init(vibrate: Bool = false, wakeScreen: Bool = false) {
        self.vibrate = vibrate
        self.wakeScreen = wakeScreen
    }

    public static let silent = ZoneChangeAlerts()
}

public struct LiveWorkoutLockScreenDecision: Equatable, Sendable {
    public let shouldPublish: Bool
    public let playAlertSound: Bool
    /// True only for a zone-change banner the owner asked for; every other card update is passive (no sound, no screen wake).
    public let isZoneAlert: Bool
    /// Vibrates the phone directly, for a zone change when only "Vibrate" is on (no notification is posted).
    public let vibratePhone: Bool

    public init(shouldPublish: Bool, playAlertSound: Bool = false, isZoneAlert: Bool = false, vibratePhone: Bool = false) {
        self.shouldPublish = shouldPublish
        self.playAlertSound = playAlertSound
        self.isZoneAlert = isZoneAlert
        self.vibratePhone = vibratePhone
    }
}

/// Throttles Lock-Screen `UNUserNotificationCenter` updates strictly to Zone transitions + periodic 15-second refreshes.
public struct LiveWorkoutLockScreenThrottler: Equatable, Sendable {
    public let refreshIntervalSec: Int64
    public private(set) var lastPublishedSec: Int64?
    public private(set) var lastZoneIndex: Int?

    public init(refreshIntervalSec: Int64 = 15) {
        self.refreshIntervalSec = max(5, refreshIntervalSec)
    }

    public mutating func reset() {
        lastPublishedSec = nil
        lastZoneIndex = nil
    }

    /// A zone change posts a notification only when "Wake Screen / Banner" is on; with it off nothing is posted (no banner, no sound)
    /// and the in-app display simply follows. "Vibrate" works on its own: with the banner off it vibrates the phone directly,
    /// with the banner on the banner's sound does it. Periodic refreshes and the first sample are silent cards.
    public mutating func evaluate(tsSec: Int64, zoneIndex: Int, alerts: ZoneChangeAlerts = .silent) -> LiveWorkoutLockScreenDecision {
        guard let prevSec = lastPublishedSec, let prevZone = lastZoneIndex else {
            lastPublishedSec = tsSec
            lastZoneIndex = zoneIndex
            return LiveWorkoutLockScreenDecision(shouldPublish: true)
        }
        if zoneIndex != prevZone {
            lastZoneIndex = zoneIndex
            guard alerts.wakeScreen else {
                return LiveWorkoutLockScreenDecision(shouldPublish: false, vibratePhone: alerts.vibrate)
            }
            lastPublishedSec = tsSec
            return LiveWorkoutLockScreenDecision(shouldPublish: true, playAlertSound: alerts.vibrate, isZoneAlert: true)
        }
        if (tsSec - prevSec) >= refreshIntervalSec {
            lastPublishedSec = tsSec
            return LiveWorkoutLockScreenDecision(shouldPublish: true)
        }
        return LiveWorkoutLockScreenDecision(shouldPublish: false)
    }
}

public struct LiveWorkoutHeroPresentation: Equatable, Sendable {
    public let bpm: Int?
    public let bpmText: String
    public let zoneIndex: Int
    public let zoneName: String
    public let zoneEmoji: String
    public let zoneBannerText: String
    public let zoneBpmRangeText: String
    public let themeRole: LiveWorkoutZoneThemeRole
    public let elapsedText: String
    public let sessionZoneSummaryText: String
    public let targetProgressText: String
    public let targetProgressFraction: Double
    public let lockScreenTitle: String
    public let lockScreenSubtitle: String

    public static func zoneThemeRole(forZone zone: Int) -> LiveWorkoutZoneThemeRole {
        switch zone {
        case 1: return .blue
        case 2: return .emeraldGreen
        case 3: return .amber
        case 4: return .orange
        case 5...: return .crimson
        default: return .neutralGrey
        }
    }

    public static func zoneDescriptor(forZone zone: Int) -> (emoji: String, upperName: String) {
        switch zone {
        case 1: return ("🔵", "WARM-UP")
        case 2: return ("🟢", "AEROBIC")
        case 3: return ("🟡", "TEMPO")
        case 4: return ("🟠", "THRESHOLD")
        case 5...: return ("🔴", "VO2 MAX")
        default: return ("⚪️", "EASY")
        }
    }

    public static func formatElapsed(_ sec: Int) -> String {
        let clamped = max(0, sec)
        let h = clamped / 3600
        let m = (clamped % 3600) / 60
        let s = clamped % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    public static func zoneBpmRange(forZone zone: Int, zones: WhoopTrainingZones) -> String {
        guard zones.boundsBpm.count == 5 else { return "" }
        switch zone {
        case 0: return "<\(zones.boundsBpm[0]) BPM"
        case 1: return "\(zones.boundsBpm[0])–\(zones.boundsBpm[1] - 1) BPM"
        case 2: return "\(zones.boundsBpm[1])–\(zones.boundsBpm[2] - 1) BPM"
        case 3: return "\(zones.boundsBpm[2])–\(zones.boundsBpm[3] - 1) BPM"
        case 4: return "\(zones.boundsBpm[3])–\(zones.boundsBpm[4] - 1) BPM"
        default: return "≥\(zones.boundsBpm[4]) BPM"
        }
    }

    public static func build(
        bpm: Int?,
        zones: WhoopTrainingZones,
        elapsedSec: Int,
        weeklyZone2DoneMin: Int,
        weeklyZone2TargetMin: Int = 150,
        weeklyZone45DoneMin: Int,
        weeklyZone45TargetMin: Int = 50,
        sessionZone2Sec: Int = 0,
        sessionZone45Sec: Int = 0,
        activeMode: WhoopCoachingMode = .generalHealth
    ) -> LiveWorkoutHeroPresentation {
        let validBpm = (bpm ?? 0) > 0 ? bpm : nil
        let zIdx = validBpm.map { WorkoutSessionService.zoneIndex(forBpm: $0, zones: zones) } ?? 0
        let desc = zoneDescriptor(forZone: zIdx)
        let role = zoneThemeRole(forZone: zIdx)
        let elapsedText = formatElapsed(elapsedSec)

        let focusHighIntensity = (activeMode == .maximizingVo2Max)
        let doneMin = focusHighIntensity ? (weeklyZone45DoneMin + sessionZone45Sec / 60) : (weeklyZone2CompletedPlusSession(weekly: weeklyZone2DoneMin, sessionSec: sessionZone2Sec))
        let targetMin = max(1, focusHighIntensity ? weeklyZone45TargetMin : weeklyZone2TargetMin)
        let targetLabelPrefix = focusHighIntensity ? "Zone 4–5" : "Zone 2"
        let targetProgressText = "\(targetLabelPrefix): \(doneMin) min elapsed · target \(targetMin) min"
        let targetFrac = min(1.0, max(0.03, Double(doneMin) / Double(targetMin)))

        let sZ2Min = sessionZone2Sec / 60
        let sZ45Min = sessionZone45Sec / 60
        let sessionSummary = "This session: Z2 \(sZ2Min)m · Z4–5 \(sZ45Min)m"

        let lockTitle: String
        let lockSub: String
        if let validBpm {
            lockTitle = "\(desc.emoji) \(validBpm) BPM — ZONE \(zIdx) (\(desc.upperName))"
            lockSub = "Target: \(doneMin)/\(targetMin)m · Elapsed \(elapsedText)"
        } else {
            lockTitle = "⚪️ LIVE WORKOUT — ZONE 0 (WAITING HR)"
            lockSub = "Target: \(doneMin)/\(targetMin)m · Elapsed \(elapsedText)"
        }

        return LiveWorkoutHeroPresentation(
            bpm: validBpm,
            bpmText: validBpm.map(String.init) ?? "—",
            zoneIndex: zIdx,
            zoneName: desc.upperName,
            zoneEmoji: desc.emoji,
            zoneBannerText: "ZONE \(zIdx) · \(desc.upperName)",
            zoneBpmRangeText: zoneBpmRange(forZone: zIdx, zones: zones),
            themeRole: role,
            elapsedText: elapsedText,
            sessionZoneSummaryText: sessionSummary,
            targetProgressText: targetProgressText,
            targetProgressFraction: targetFrac,
            lockScreenTitle: lockTitle,
            lockScreenSubtitle: lockSub
        )
    }

    private static func weeklyZone2CompletedPlusSession(weekly: Int, sessionSec: Int) -> Int {
        weekly + (sessionSec / 60)
    }
}

/// LiveContainer-safe local notification throttle (no ActivityKit / Live Activities entitlement required).
public struct WorkoutZoneNotificationThrottle: Equatable, Sendable {
    public let minIntervalSec: Int64
    public private(set) var lastSentSec: Int64?
    public private(set) var lastZone: Int?

    public init(minIntervalSec: Int64 = 30) {
        self.minIntervalSec = max(5, minIntervalSec)
    }

    public mutating func onBpmSample(tsSec: Int64, bpm: Int, zones: WhoopTrainingZones) -> WorkoutZoneNotificationEvent? {
        guard bpm >= WhoopCoreConstants.minPlausibleHr && bpm <= WhoopCoreConstants.maxPlausibleHr else {
            return nil
        }
        let z = WorkoutSessionService.zoneIndex(forBpm: bpm, zones: zones)
        if let lz = lastZone, lz == z { return nil }
        if let ls = lastSentSec, (tsSec - ls) < minIntervalSec { return nil }

        lastZone = z
        lastSentSec = tsSec
        return WorkoutZoneNotificationEvent(
            tsSec: tsSec,
            zoneIndex: z,
            bpm: bpm,
            title: "Zone \(z) · \(bpm) BPM",
            body: z == 0 ? "Below Zone 1 (\(bpm) bpm)" : "Entered Heart Rate Zone \(z) (\(bpm) bpm)"
        )
    }
}

/// Persistent Live Workout Session Service (`0x03` realtime HR toggle, editable `start_ts`/`end_ts`, per-exercise set HR correlation).
public final class WorkoutSessionService {
    private let fitnessDb: Database

    public init(fitnessDb: Database) {
        self.fitnessDb = fitnessDb
    }

    public static func zoneIndex(forBpm bpm: Int, zones: WhoopTrainingZones) -> Int {
        guard zones.boundsBpm.count == 5 else { return 0 }
        if bpm < zones.boundsBpm[0] { return 0 }
        if bpm < zones.boundsBpm[1] { return 1 }
        if bpm < zones.boundsBpm[2] { return 2 }
        if bpm < zones.boundsBpm[3] { return 3 }
        if bpm < zones.boundsBpm[4] { return 4 }
        return 5
    }

    @discardableResult
    public func startSession(
        id: String = UUID().uuidString,
        performedOn: ISODate,
        kind: WhoopCardioSessionKind = .lifting,
        sport: String = "Strength",
        startTs: Int64,
        notes: String? = nil,
        seq: UInt8 = 1,
        profile: WhoopBandProfile = .gen5
    ) throws -> (session: WorkoutSessionRecord, toggleHrFrame: [UInt8]) {
        try fitnessDb.execute("""
            INSERT INTO workout_sessions (id, performed_on, kind, sport, start_ts, notes)
            VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                performed_on = excluded.performed_on,
                kind = excluded.kind,
                sport = excluded.sport,
                start_ts = excluded.start_ts,
                notes = excluded.notes
            """, [.text(id), .text(performedOn.string), .text(kind.rawValue), .text(sport), .int(startTs), .optional(notes)])
        let rec = try requireSession(id: id)
        let frame = WhoopCommands.cmdToggleRealtimeHr(seq: seq, on: true, profile: profile)
        return (rec, frame)
    }

    @discardableResult
    public func finishSession(
        id: String,
        endTs: Int64,
        hrSamples: [(tsSec: Int64, bpm: Int)] = [],
        zones: WhoopTrainingZones? = nil,
        rhr: Double? = nil,
        isFemale: Bool = false,
        seq: UInt8 = 2,
        profile: WhoopBandProfile = .gen5
    ) throws -> (session: WorkoutSessionRecord, toggleHrFrame: [UInt8]) {
        let existing = try requireSession(id: id)
        guard endTs >= existing.startTs else {
            throw ValidationError("Workout end time cannot precede start time")
        }
        let updated = try updateSession(
            id: id,
            performedOn: existing.performedOn,
            kind: existing.kind,
            sport: existing.sport,
            startTs: existing.startTs,
            endTs: endTs,
            longEnduranceExempt: existing.longEnduranceExempt,
            notes: existing.notes,
            hrSamples: hrSamples,
            zones: zones,
            rhr: rhr,
            isFemale: isFemale
        )
        let frame = WhoopCommands.cmdToggleRealtimeHr(seq: seq, on: false, profile: profile)
        return (updated, frame)
    }

    /// Full in-place edit of any workout session (including trimming `endTs` when the user forgot to stop the session!).
    @discardableResult
    public func updateSession(
        id: String,
        performedOn: ISODate,
        kind: WhoopCardioSessionKind,
        sport: String,
        startTs: Int64,
        endTs: Int64?,
        longEnduranceExempt: Bool = false,
        notes: String? = nil,
        hrSamples: [(tsSec: Int64, bpm: Int)] = [],
        zones: WhoopTrainingZones? = nil,
        rhr: Double? = nil,
        isFemale: Bool = false
    ) throws -> WorkoutSessionRecord {
        if let endTs, endTs < startTs {
            throw ValidationError("Workout end time cannot precede start time")
        }
        _ = try requireSession(id: id)

        var avgHr: Int?
        var maxHrVal: Int?
        var zSecs = [0, 0, 0, 0, 0, 0]
        var strainVal: Double?

        if let endTs, !hrSamples.isEmpty {
            let sliced = hrSamples.filter {
                $0.tsSec >= startTs && $0.tsSec <= endTs
                    && WhoopSubstrateGates.plausibleHrOrZero($0.bpm) > 0
            }
            if !sliced.isEmpty {
                let sum = sliced.reduce(0) { $0 + $1.bpm }
                avgHr = Int((Double(sum) / Double(sliced.count)).rounded())
                maxHrVal = sliced.map(\.bpm).max()
                if let zones {
                    for s in sliced {
                        let z = Self.zoneIndex(forBpm: s.bpm, zones: zones)
                        zSecs[z] += 1
                    }
                    if let rhr, Double(zones.maxHrBpm) > rhr + 10.0 {
                        // Minute-mean Banister session TRIMP -> 0..21 Strain
                        var byMin: [Int64: [Int]] = [:]
                        for s in sliced { byMin[s.tsSec / 60, default: []].append(s.bpm) }
                        var trimp = 0.0
                        for (_, bpms) in byMin {
                            let mBpm = Double(bpms.reduce(0, +)) / Double(bpms.count)
                            let x = min(1.0, max(0.0, (mBpm - rhr) / (Double(zones.maxHrBpm) - rhr)))
                            trimp += x * WhoopReadinessAndStrainEngine.banisterY(x, isFemale: isFemale)
                        }
                        strainVal = WhoopReadinessAndStrainEngine.strainFromNetTrimp(trimp)
                    }
                }
            }
        }

        try fitnessDb.execute("""
            UPDATE workout_sessions SET
                performed_on = ?, kind = ?, sport = ?, start_ts = ?, end_ts = ?,
                avg_hr = COALESCE(?, avg_hr), max_hr = COALESCE(?, max_hr), strain = COALESCE(?, strain),
                zone0_sec = ?, zone1_sec = ?, zone2_sec = ?, zone3_sec = ?, zone4_sec = ?, zone5_sec = ?,
                long_endurance_exempt = ?, notes = ?
            WHERE id = ?
            """, [
                .text(performedOn.string), .text(kind.rawValue), .text(sport), .int(startTs), .optional(endTs),
                .optional(avgHr), .optional(maxHrVal), .optional(strainVal),
                .int(Int64(zSecs[0])), .int(Int64(zSecs[1])), .int(Int64(zSecs[2])),
                .int(Int64(zSecs[3])), .int(Int64(zSecs[4])), .int(Int64(zSecs[5])),
                .int(longEnduranceExempt ? 1 : 0), .optional(notes), .text(id),
            ])
        return try requireSession(id: id)
    }

    /// Sessions closer than this are one workout that was stopped by accident.
    public static let splitMergeGapSec: Int64 = 600

    /// The finished session on the same day that touches `session` with a gap under 10 minutes (the nearest one), if any.
    public static func mergeCandidate(for session: WorkoutSessionRecord, among all: [WorkoutSessionRecord]) -> WorkoutSessionRecord? {
        guard session.endTs != nil, session.countsAsWorkout else { return nil }
        return all
            .filter { $0.id != session.id && $0.performedOn == session.performedOn && $0.endTs != nil && $0.countsAsWorkout }
            .compactMap { other -> (WorkoutSessionRecord, Int64)? in
                let gap = Self.gapSec(session, other)
                return gap < splitMergeGapSec ? (other, gap) : nil
            }
            .min { $0.1 < $1.1 }?.0
    }

    private static func gapSec(_ a: WorkoutSessionRecord, _ b: WorkoutSessionRecord) -> Int64 {
        let (first, second) = a.startTs <= b.startTs ? (a, b) : (b, a)
        return max(0, second.startTs - (first.endTs ?? first.startTs))
    }

    /// One session from the earlier start to the later end. The earlier session keeps its id and takes over the exercise logs;
    /// heart rate, zones and Strain come from the strap over the whole span (or, with no heart-rate data, from adding both sessions).
    @discardableResult
    public func mergeSessions(firstId: String, secondId: String, hrSamples: [(tsSec: Int64, bpm: Int)] = [],
                              zones: WhoopTrainingZones? = nil, rhr: Double? = nil, isFemale: Bool = false) throws -> WorkoutSessionRecord {
        let a = try requireSession(id: firstId)
        let b = try requireSession(id: secondId)
        let (first, second) = a.startTs <= b.startTs ? (a, b) : (b, a)
        guard first.performedOn == second.performedOn, let firstEnd = first.endTs, let secondEnd = second.endTs else {
            throw ValidationError("Only finished workouts from the same day can be merged")
        }
        guard Self.gapSec(first, second) < Self.splitMergeGapSec else {
            throw ValidationError("These workouts are 10 minutes or more apart")
        }
        let end = max(firstEnd, secondEnd)
        return try fitnessDb.transaction {
            try fitnessDb.execute("UPDATE set_logs SET session_id = ? WHERE session_id = ?", [.text(first.id), .text(second.id)])
            let notes = [first.notes, second.notes].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
            var merged = try updateSession(
                id: first.id, performedOn: first.performedOn, kind: first.kind, sport: first.sport,
                startTs: first.startTs, endTs: end, longEnduranceExempt: first.longEnduranceExempt || second.longEnduranceExempt,
                notes: notes.isEmpty ? nil : notes, hrSamples: hrSamples, zones: zones, rhr: rhr, isFemale: isFemale)
            if hrSamples.isEmpty {
                let zoneSum = (0..<6).map { first.zoneSeconds[$0] + second.zoneSeconds[$0] }
                let kcal = (first.activeKcal != nil || second.activeKcal != nil) ? (first.activeKcal ?? 0) + (second.activeKcal ?? 0) : nil
                let firstLen = Double(max(1, firstEnd - first.startTs)), secondLen = Double(max(1, secondEnd - second.startTs))
                let avg: Int? = (first.avgHr != nil && second.avgHr != nil)
                    ? Int(((Double(first.avgHr!) * firstLen + Double(second.avgHr!) * secondLen) / (firstLen + secondLen)).rounded())
                    : (first.avgHr ?? second.avgHr)
                try fitnessDb.execute("""
                    UPDATE workout_sessions SET zone0_sec = ?, zone1_sec = ?, zone2_sec = ?, zone3_sec = ?, zone4_sec = ?, zone5_sec = ?,
                        avg_hr = ?, max_hr = ?, strain = ?, active_kcal = ? WHERE id = ?
                    """, [.int(Int64(zoneSum[0])), .int(Int64(zoneSum[1])), .int(Int64(zoneSum[2])), .int(Int64(zoneSum[3])),
                          .int(Int64(zoneSum[4])), .int(Int64(zoneSum[5])), .optional(avg),
                          .optional([first.maxHr, second.maxHr].compactMap { $0 }.max()),
                          .optional([first.strain, second.strain].compactMap { $0 }.max()), .optional(kcal), .text(first.id)])
                merged = try requireSession(id: first.id)
            }
            try deleteSession(id: second.id)
            return merged
        }
    }

    public func deleteSession(id: String) throws {
        try fitnessDb.execute("DELETE FROM workout_sessions WHERE id = ?", [.text(id)])
    }

    public func sessions(on date: ISODate? = nil) throws -> [WorkoutSessionRecord] {
        let rows: [Row]
        if let date {
            rows = try fitnessDb.query("SELECT * FROM workout_sessions WHERE performed_on = ? ORDER BY start_ts DESC", [.text(date.string)])
        } else {
            rows = try fitnessDb.query("SELECT * FROM workout_sessions ORDER BY start_ts DESC")
        }
        return rows.compactMap(Self.decodeRow)
    }

    /// Accepts (and optionally edits start/end/sport/notes of) a pending `AutoWorkoutDetector` proposal.
    @discardableResult
    public func acceptWorkoutProposal(
        proposalId: String,
        analyticsStore: WhoopAnalyticsStore,
        editedStartTs: Int64? = nil,
        editedEndTs: Int64? = nil,
        kind: WhoopCardioSessionKind = .easyCardio,
        sport: String = "Cardio",
        notes: String? = nil,
        nowSec: Int64 = 0,
        zones: WhoopTrainingZones
    ) throws -> WorkoutSessionRecord {
        guard let prop = try analyticsStore.activityProposals().first(where: { $0.id == proposalId }) else {
            throw ValidationError("Proposal not found")
        }
        let sTs = editedStartTs ?? prop.startTs
        let eTs = editedEndTs ?? prop.endTs
        guard let day = ISODate(prop.dayId) else {
            throw ValidationError("Invalid proposal day_id")
        }
        let sessionId = "auto-\(proposalId)"
        _ = try startSession(id: sessionId, performedOn: day, kind: kind, sport: sport, startTs: sTs, notes: notes)
        let updated = try updateSession(
            id: sessionId, performedOn: day, kind: kind, sport: sport, startTs: sTs, endTs: eTs, notes: notes,
            hrSamples: try Self.strapHeartRate(analyticsStore.db, from: sTs, to: eTs), zones: zones
        )
        try analyticsStore.updateProposalStatus(id: proposalId, status: "accepted", editedStartTs: sTs, editedEndTs: eTs, nowSec: nowSec)
        return updated
    }

    /// Saves a detected heart-rate rise as the chosen activity, or dismisses it for Ignore (returns nil).
    @discardableResult
    public func acceptDetectedActivity(proposalId: String, activity: DetectedActivityKind, analyticsStore: WhoopAnalyticsStore,
                                       zones: WhoopTrainingZones, editedStartTs: Int64? = nil, editedEndTs: Int64? = nil,
                                       nowSec: Int64 = 0) throws -> WorkoutSessionRecord? {
        guard let kind = activity.sessionKind else {
            try analyticsStore.updateProposalStatus(id: proposalId, status: "discarded")
            return nil
        }
        return try acceptWorkoutProposal(proposalId: proposalId, analyticsStore: analyticsStore, editedStartTs: editedStartTs,
                                         editedEndTs: editedEndTs, kind: kind, sport: activity.sport, nowSec: nowSec, zones: zones)
    }

    /// Once after the update: confirmed sessions saved before heart rate was kept get it from the strap.
    public func fillMissingHeartRateOnce(whoopDb: Database, zones: WhoopTrainingZones) throws {
        let done = "whoop.session_heart_rate_filled"
        // Waits for strap data: without any, marking it done would leave every session empty for good.
        guard try fitnessDb.query("SELECT 1 AS ok FROM settings WHERE key = ?", [.text(done)]).isEmpty,
              try !whoopDb.query("SELECT 1 AS ok FROM decoded_onehz LIMIT 1").isEmpty else { return }
        for session in try sessions() where session.kind != .lifting && session.avgHr == nil {
            guard let endTs = session.endTs else { continue }
            let samples = try Self.strapHeartRate(whoopDb, from: session.startTs, to: endTs)
            guard !samples.isEmpty else { continue }
            _ = try updateSession(
                id: session.id, performedOn: session.performedOn, kind: session.kind, sport: session.sport,
                startTs: session.startTs, endTs: endTs, longEnduranceExempt: session.longEnduranceExempt,
                notes: session.notes, hrSamples: samples, zones: zones
            )
        }
        try fitnessDb.execute("INSERT INTO settings (key, value) VALUES (?, '1')", [.text(done)])
    }

    private static func strapHeartRate(_ whoopDb: Database, from startTs: Int64, to endTs: Int64) throws -> [(tsSec: Int64, bpm: Int)] {
        try whoopDb.query("SELECT rec_ts, hr FROM decoded_onehz WHERE rec_ts BETWEEN ? AND ? ORDER BY rec_ts",
                          [.int(startTs), .int(endTs)])
            .map { (tsSec: Int64($0.int("rec_ts")), bpm: WhoopSubstrateGates.plausibleHrOrZero($0.optionalInt("hr"))) }
            .filter { $0.bpm > 0 }
    }

    /// Correlates stamped `LoggedSet.loggedAtTs` rows against 1 Hz HR (`[firstSetTs - 30s, lastSetTs + 60s]`) per exercise.
    public static func correlateExerciseHeartRates(
        sets: [LoggedSet],
        hrSamples: [(tsSec: Int64, bpm: Int)],
        zones: WhoopTrainingZones
    ) -> [ExerciseHeartRateSummary] {
        var grouped: [Int: (name: String, tsList: [Int64], count: Int)] = [:]
        var order: [Int] = []
        for s in sets {
            guard let ts = s.loggedAtTs else { continue }
            if grouped[s.exerciseId] == nil {
                order.append(s.exerciseId)
                grouped[s.exerciseId] = (s.exerciseName, [ts], 1)
            } else {
                grouped[s.exerciseId]?.tsList.append(ts)
                grouped[s.exerciseId]?.count += 1
            }
        }

        return order.compactMap { exId -> ExerciseHeartRateSummary? in
            guard let g = grouped[exId], let minTs = g.tsList.min(), let maxTs = g.tsList.max() else { return nil }
            let winStart = minTs - 30
            let winEnd = maxTs + 60
            let pts = hrSamples.filter {
                $0.tsSec >= winStart && $0.tsSec <= winEnd && WhoopSubstrateGates.plausibleHrOrZero($0.bpm) > 0
            }
            var zSecs = [0, 0, 0, 0, 0, 0]
            for p in pts {
                zSecs[zoneIndex(forBpm: p.bpm, zones: zones)] += 1
            }
            let avg = pts.isEmpty ? nil : Int((Double(pts.reduce(0) { $0 + $1.bpm }) / Double(pts.count)).rounded())
            let peak = pts.map(\.bpm).max()
            return ExerciseHeartRateSummary(
                exerciseId: exId,
                exerciseName: g.name,
                windowStartTs: winStart,
                windowEndTs: winEnd,
                setCount: g.count,
                avgHr: avg,
                peakHr: peak,
                zoneSeconds: zSecs
            )
        }
    }

    /// Builds overlaid exercise check-mark pins (`✓`) along a workout's `[startTs, endTs]` HR timeline.
    public static func exerciseTimelinePins(
        sets: [LoggedSet],
        hrSamples: [(tsSec: Int64, bpm: Int)],
        startTs: Int64,
        endTs: Int64
    ) -> [WorkoutExerciseTimelinePin] {
        let validSamples = hrSamples.filter { WhoopSubstrateGates.plausibleHrOrZero($0.bpm) > 0 }
        guard !validSamples.isEmpty else { return [] }
        let sortedSets = sets
            .filter { ($0.loggedAtTs ?? 0) >= (startTs - 300) && ($0.loggedAtTs ?? 0) <= (endTs + 300) }
            .sorted { ($0.loggedAtTs ?? 0) < ($1.loggedAtTs ?? 0) }

        return sortedSets.compactMap { s -> WorkoutExerciseTimelinePin? in
            guard let ts = s.loggedAtTs else { return nil }
            let near = validSamples.filter { abs($0.tsSec - ts) <= 45 }
            let bpm: Int
            if let peakNear = near.map(\.bpm).max() {
                bpm = peakNear
            } else if let closest = validSamples.min(by: { abs($0.tsSec - ts) < abs($1.tsSec - ts) }) {
                bpm = closest.bpm
            } else {
                return nil
            }
            let summary = "\(Int(s.weightKg.rounded()))kg × \(s.reps)"
            return WorkoutExerciseTimelinePin(
                id: s.id,
                exerciseId: s.exerciseId,
                exerciseName: s.exerciseName,
                tsSec: ts,
                setSummary: summary,
                bpmAtPin: bpm
            )
        }
    }

    private func requireSession(id: String) throws -> WorkoutSessionRecord {
        guard let row = try fitnessDb.query("SELECT * FROM workout_sessions WHERE id = ?", [.text(id)]).first,
              let rec = Self.decodeRow(row) else {
            throw ValidationError("Workout session not found")
        }
        return rec
    }

    private static func decodeRow(_ row: Row) -> WorkoutSessionRecord? {
        guard let day = ISODate(row.text("performed_on")) else { return nil }
        return WorkoutSessionRecord(
            id: row.text("id"),
            performedOn: day,
            kind: WhoopCardioSessionKind(rawValue: row.text("kind")) ?? .lifting,
            sport: row.text("sport"),
            startTs: row.optionalInt64("start_ts") ?? 0,
            endTs: row.optionalInt64("end_ts"),
            activeKcal: row.optionalDouble("active_kcal"),
            avgHr: row.optionalInt("avg_hr"),
            maxHr: row.optionalInt("max_hr"),
            strain: row.optionalDouble("strain"),
            zoneSeconds: [
                row.int("zone0_sec"), row.int("zone1_sec"), row.int("zone2_sec"),
                row.int("zone3_sec"), row.int("zone4_sec"), row.int("zone5_sec"),
            ],
            longEnduranceExempt: row.int("long_endurance_exempt") == 1,
            notes: row.optionalText("notes")
        )
    }
}

// MARK: - Non-Blocking Dual-Mode HIIT Engine (`0x13` Gen5 / `0x4F` Gen4 Haptics + `10 s` Hysteresis)

public enum DualModeHiitPhase: String, Equatable, Sendable {
    /// Timed Hold only: the get-ready countdown before a hold.
    case prep = "prep"
    case workOrPushUpper = "work_or_push_upper"
    case restOrRecoverLower = "rest_or_recover_lower"
    case completed = "completed"
}

public struct DualModeHiitEngine: Equatable, Sendable {
    public static let hysteresisCooldownSec: Int64 = 10

    public let preset: HiitPreset
    public let profile: WhoopBandProfile
    public let sessionStartedSec: Int64
    public private(set) var phase: DualModeHiitPhase
    public private(set) var currentRound: Int
    public private(set) var phaseStartedSec: Int64
    public private(set) var lastBuzzSec: Int64?
    private var seq: UInt8 = 10

    public init(preset: HiitPreset, profile: WhoopBandProfile = .gen5, startSec: Int64) {
        self.preset = preset
        self.profile = profile
        self.sessionStartedSec = startSec
        self.phase = preset.mode == .hold ? .prep : .workOrPushUpper
        self.currentRound = 1
        self.phaseStartedSec = startSec
        self.lastBuzzSec = nil
    }

    /// Time-interval tick (`mode == .time`): transitions work <-> rest and returns haptic frame(s) (`0x13` Gen5 / `0x4F` Gen4).
    public mutating func tick(nowSec: Int64) -> [[UInt8]] {
        guard preset.mode == .time || preset.mode == .hold, phase != .completed else { return [] }
        let elapsed = nowSec - phaseStartedSec
        if preset.mode == .hold { return tickHold(elapsed: elapsed, nowSec: nowSec) }
        switch phase {
        case .workOrPushUpper:
            guard elapsed >= Int64(preset.workSec) else { return [] }
            phase = .restOrRecoverLower
            phaseStartedSec = nowSec
            return [emitBuzz(pattern: 2, loop: 2, nowSec: nowSec)]
        case .restOrRecoverLower:
            guard elapsed >= Int64(preset.restSec) else { return [] }
            if currentRound >= preset.rounds {
                phase = .completed
                return [emitBuzz(pattern: 3, loop: 3, nowSec: nowSec)]
            } else {
                currentRound += 1
                phase = .workOrPushUpper
                phaseStartedSec = nowSec
                return [emitBuzz(pattern: 1, loop: 1, nowSec: nowSec)]
            }
        case .completed, .prep:
            return []
        }
    }

    /// Timed Hold: prep, then hold, for each side or set. The strap buzzes at every change; the last hold ends with the long buzz.
    private mutating func tickHold(elapsed: Int64, nowSec: Int64) -> [[UInt8]] {
        switch phase {
        case .prep:
            guard elapsed >= Int64(preset.prepSec) else { return [] }
            phase = .workOrPushUpper
            phaseStartedSec = nowSec
            return [emitBuzz(pattern: 1, loop: 1, nowSec: nowSec)]
        case .workOrPushUpper:
            guard elapsed >= Int64(preset.workSec) else { return [] }
            phaseStartedSec = nowSec
            if currentRound >= preset.rounds {
                phase = .completed
                return [emitBuzz(pattern: 3, loop: 3, nowSec: nowSec)]
            }
            currentRound += 1
            phase = .prep
            return [emitBuzz(pattern: 2, loop: 2, nowSec: nowSec)]
        case .restOrRecoverLower, .completed:
            return []
        }
    }

    /// Checks whether an HR-Threshold `totalDuration` cap has elapsed even between BPM samples.
    public mutating func checkHrDurationCap(nowSec: Int64) -> [[UInt8]] {
        guard preset.mode == .hrThreshold,
              preset.hrGoalMode == .totalDuration,
              phase != .completed else { return [] }
        if (nowSec - sessionStartedSec) >= Int64(preset.totalDurationSec) {
            phase = .completed
            return [emitBuzz(pattern: 3, loop: 3, nowSec: nowSec)]
        }
        return []
    }

    /// HR-Threshold trigger (`mode == .hrThreshold`) with strict `10 s` hysteresis cooldown to prevent rapid-buzz chatter.
    /// Supports `fixedRounds`, `totalDuration` (runs regardless of round count until `totalDurationSec`), and `openUnlimited` (`∞`).
    public mutating func ingestHeartRate(tsSec: Int64, bpm: Int) -> [[UInt8]] {
        guard preset.mode == .hrThreshold, phase != .completed else { return [] }
        let durationCheck = checkHrDurationCap(nowSec: tsSec)
        if !durationCheck.isEmpty {
            return durationCheck
        }
        guard WhoopSubstrateGates.plausibleHrOrZero(bpm) > 0 else { return [] }
        if let last = lastBuzzSec, (tsSec - last) < Self.hysteresisCooldownSec {
            return []
        }

        switch phase {
        case .workOrPushUpper:
            guard bpm >= preset.highBpm else { return [] }
            phase = .restOrRecoverLower
            phaseStartedSec = tsSec
            return [emitBuzz(pattern: 2, loop: 2, nowSec: tsSec)]
        case .restOrRecoverLower:
            guard bpm <= preset.lowBpm else { return [] }
            switch preset.hrGoalMode {
            case .fixedRounds:
                if currentRound >= preset.rounds {
                    phase = .completed
                    return [emitBuzz(pattern: 3, loop: 3, nowSec: tsSec)]
                } else {
                    currentRound += 1
                    phase = .workOrPushUpper
                    phaseStartedSec = tsSec
                    return [emitBuzz(pattern: 1, loop: 1, nowSec: tsSec)]
                }
            case .totalDuration, .openUnlimited:
                currentRound += 1
                phase = .workOrPushUpper
                phaseStartedSec = tsSec
                return [emitBuzz(pattern: 1, loop: 1, nowSec: tsSec)]
            }
        case .completed, .prep:
            return []
        }
    }

    private mutating func emitBuzz(pattern: UInt8, loop: UInt8, nowSec: Int64) -> [UInt8] {
        seq = seq &+ 1
        lastBuzzSec = nowSec
        return WhoopCommands.cmdBuzz(seq: seq, pattern: pattern, overallLoop: loop, profile: profile)
    }
}

// MARK: - Daily Workout History Presenter / Service (Section 4.1)

public struct DailyWorkoutExerciseItem: Identifiable, Equatable, Sendable {
    public let id: Int
    public let exerciseName: String
    public let setsSummary: [String]
    public let firstLoggedTs: Int64?
    public let lastLoggedTs: Int64?
    public let avgHr: Int?
    public let peakHr: Int?
    /// 1, 2, 3... by the time the exercise was completed (its last set). Nil for old workouts logged without a time.
    public let number: Int?
}

/// A numbered circle on the heart-rate curve at the moment an exercise was completed.
public struct DailyWorkoutExercisePin: Identifiable, Equatable, Sendable {
    public var id: Int { number }
    public let number: Int
    public let exerciseName: String
    public let tsSec: Int64
    /// Index of the nearest point on the session's heart-rate curve; nil when there is no curve.
    public let pointIndex: Int?
}

public struct DailyWorkoutHistorySession: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let kind: WhoopCardioSessionKind
    public let startTs: Int64?
    public let endTs: Int64?
    public let exercises: [DailyWorkoutExerciseItem]
    public let pins: [DailyWorkoutExercisePin]
    public let hrPoints: [WhoopIntradayPoint]
    public let zoneRows: [WhoopZoneDurationRow]
    public let avgHr: Int?
    public let maxHr: Int?
    public let strain: Double?
}

public final class DailyWorkoutHistoryService {
    private let fitnessDb: Database
    public init(fitnessDb: Database) { self.fitnessDb = fitnessDb }

    public func availableDates() throws -> [ISODate] {
        let rows = try fitnessDb.query("""
            SELECT performed_on AS d FROM set_logs
            UNION
            SELECT performed_on AS d FROM workout_sessions WHERE sport <> ?
            ORDER BY d DESC
            """, [.text(DetectedActivityKind.postMealWalk.sport)])
        return rows.compactMap { ISODate($0.text("d")) }
    }

    public func sessions(on date: ISODate, whoopDb: Database?, zones: WhoopTrainingZones, calendar: Calendar = .current) throws -> [DailyWorkoutHistorySession] {
        let explicitSessions = try WorkoutSessionService(fitnessDb: fitnessDb).sessions(on: date)
            .filter(\.countsAsWorkout)
            .sorted { $0.startTs < $1.startTs }
        let setRows = try fitnessDb.query("""
            SELECT s.id, s.exercise_id, e.name AS exercise_name, s.weight_kg, s.reps, s.logged_at_ts, s.session_id
            FROM set_logs s
            JOIN exercises e ON e.id = s.exercise_id
            WHERE s.performed_on = ?
            ORDER BY COALESCE(s.logged_at_ts, 0) ASC, s.id ASC
            """, [.text(date.string)])

        if explicitSessions.isEmpty && setRows.isEmpty {
            return []
        }

        struct RawSet {
            let exerciseId: Int
            let exerciseName: String
            let weightKg: Double
            let reps: Int
            let loggedAtTs: Int64?
            let sessionId: String?
        }

        let allSets: [RawSet] = setRows.map { r in
            RawSet(
                exerciseId: r.int("exercise_id"),
                exerciseName: r.text("exercise_name"),
                weightKg: r.double("weight_kg"),
                reps: r.int("reps"),
                loggedAtTs: r.optionalInt64("logged_at_ts"),
                sessionId: r.optionalText("session_id")
            )
        }

        func buildExercises(from sets: [RawSet], hrSamples: [(tsSec: Int64, bpm: Int)]) -> [DailyWorkoutExerciseItem] {
            var order: [Int] = []
            var byId: [Int: [RawSet]] = [:]
            for s in sets {
                if byId[s.exerciseId] == nil { order.append(s.exerciseId) }
                byId[s.exerciseId, default: []].append(s)
            }
            // Completion order (last set), so the list, the numbers and the pins on the curve all agree.
            let lastTs: (Int) -> Int64? = { id in byId[id]?.compactMap(\.loggedAtTs).max() }
            let completionOrder = order.enumerated().sorted { a, b in
                switch (lastTs(a.element), lastTs(b.element)) {
                case let (x?, y?): return x != y ? x < y : a.offset < b.offset
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return a.offset < b.offset
                }
            }.map(\.element)
            var nextNumber = 0
            return completionOrder.compactMap { exId -> DailyWorkoutExerciseItem? in
                guard let group = byId[exId], let first = group.first else { return nil }
                let summaries = group.map { s -> String in
                    let wTxt = s.weightKg == s.weightKg.rounded() ? "\(Int(s.weightKg))" : String(format: "%.1f", s.weightKg)
                    return "\(wTxt) kg × \(s.reps)"
                }
                let tsVals = group.compactMap(\.loggedAtTs)
                let minTs = tsVals.min()
                let maxTs = tsVals.max()
                var avgHr: Int? = nil
                var peakHr: Int? = nil
                if let lo = minTs, let hi = maxTs {
                    let slice = hrSamples.filter { $0.tsSec >= (lo - 30) && $0.tsSec <= (hi + 90) }.map(\.bpm)
                    if !slice.isEmpty {
                        avgHr = Int((Double(slice.reduce(0, +)) / Double(slice.count)).rounded())
                        peakHr = slice.max()
                    }
                }
                if maxTs != nil { nextNumber += 1 }
                return DailyWorkoutExerciseItem(
                    id: exId,
                    exerciseName: first.exerciseName,
                    setsSummary: summaries,
                    firstLoggedTs: minTs,
                    lastLoggedTs: maxTs,
                    avgHr: avgHr,
                    peakHr: peakHr,
                    number: maxTs == nil ? nil : nextNumber
                )
            }
        }

        func buildHrAndZones(startTs: Int64?, endTs: Int64?, fallbackZoneSeconds: [Int]? = nil) -> (
            samples: [(tsSec: Int64, bpm: Int)],
            points: [WhoopIntradayPoint],
            zones: [WhoopZoneDurationRow],
            avg: Int?,
            peak: Int?,
            pointTs: [Int64]
        ) {
            var samples: [(tsSec: Int64, bpm: Int)] = []
            if let whoopDb, let s0 = startTs, let s1 = endTs, s1 > s0 {
                if let rows = try? whoopDb.query(
                    "SELECT rec_ts, hr FROM decoded_onehz WHERE rec_ts >= ? AND rec_ts <= ? AND hr >= 30 AND hr <= 230 ORDER BY rec_ts ASC",
                    [.int(s0), .int(s1)]
                ) {
                    samples = rows.compactMap { r in
                        guard let ts = r.optionalInt64("rec_ts"), let h = r.optionalInt("hr"), h > 0 else { return nil }
                        return (ts, h)
                    }
                }
            }

            var zSec = fallbackZoneSeconds ?? [0, 0, 0, 0, 0, 0]
            if zSec.count < 6 { zSec = [0, 0, 0, 0, 0, 0] }
            if !samples.isEmpty {
                zSec = [0, 0, 0, 0, 0, 0]
                for s in samples {
                    let z = WorkoutSessionService.zoneIndex(forBpm: s.bpm, zones: zones)
                    if z >= 0 && z < 6 { zSec[z] += 1 }
                }
            }

            let totalSec = max(1, zSec.reduce(0, +))
            let b = zones.boundsBpm
            let titles = [
                "Zone 0 (Rest / Easy)", "Zone 1 (Warm-Up)", "Zone 2 (Aerobic)",
                "Zone 3 (Tempo)", "Zone 4 (Threshold)", "Zone 5 (VO2 Max)",
            ]
            let ranges = b.count == 5 ? [
                "<\(b[0]) bpm", "\(b[0])–\(b[1] - 1) bpm", "\(b[1])–\(b[2] - 1) bpm",
                "\(b[2])–\(b[3] - 1) bpm", "\(b[3])–\(b[4] - 1) bpm", "≥\(b[4]) bpm",
            ] : ["", "", "", "", "", ""]

            let zoneRows: [WhoopZoneDurationRow] = (0..<6).map { idx in
                let mins = (zSec[idx] + 30) / 60
                let pct = zSec.reduce(0, +) > 0 ? Int((Double(zSec[idx]) / Double(totalSec) * 100.0).rounded()) : 0
                return WhoopZoneDurationRow(id: idx, title: titles[idx], bpmRangeText: ranges[idx], minutes: mins, pctOfTracked: pct)
            }

            // Downsample 1 Hz samples into ~60 crisp curve points
            var pts: [WhoopIntradayPoint] = []
            var pointTs: [Int64] = []
            if !samples.isEmpty {
                let strideStep = max(1, samples.count / 60)
                let f = DateFormatter()
                f.calendar = calendar
                f.timeZone = calendar.timeZone
                f.dateFormat = "HH:mm"
                var idx = 0
                var i = 0
                while i < samples.count {
                    let chunk = samples[i..<min(samples.count, i + strideStep)]
                    let avgBpm = Double(chunk.reduce(0) { $0 + $1.bpm }) / Double(chunk.count)
                    let lbl = f.string(from: Date(timeIntervalSince1970: TimeInterval(chunk.first!.tsSec)))
                    pts.append(WhoopIntradayPoint(id: idx, label: lbl, value: avgBpm, detail: "\(lbl) · \(Int(avgBpm.rounded())) bpm"))
                    pointTs.append(chunk.first!.tsSec)
                    idx += 1
                    i += strideStep
                }
            }

            let bpms = samples.map(\.bpm)
            let avg = bpms.isEmpty ? nil : Int((Double(bpms.reduce(0, +)) / Double(bpms.count)).rounded())
            let peak = bpms.max()
            return (samples, pts, zoneRows, avg, peak, pointTs)
        }

        func buildPins(from items: [DailyWorkoutExerciseItem], pointTs: [Int64]) -> [DailyWorkoutExercisePin] {
            items.compactMap { item in
                guard let number = item.number, let ts = item.lastLoggedTs else { return nil }
                let nearest = pointTs.enumerated().min { abs($0.element - ts) < abs($1.element - ts) }?.offset
                return DailyWorkoutExercisePin(number: number, exerciseName: item.exerciseName, tsSec: ts, pointIndex: nearest)
            }
        }

        var result: [DailyWorkoutHistorySession] = []
        var consumedSetIndices: Set<Int> = []

        for exp in explicitSessions {
            var matchedSets: [RawSet] = []
            for (idx, s) in allSets.enumerated() where !consumedSetIndices.contains(idx) {
                if s.sessionId == exp.id {
                    matchedSets.append(s)
                    consumedSetIndices.insert(idx)
                } else if exp.kind == .lifting, let ts = s.loggedAtTs,
                          ts >= exp.startTs - 300, ts <= (exp.endTs ?? (exp.startTs + 7200)) + 300 {
                    matchedSets.append(s)
                    consumedSetIndices.insert(idx)
                }
            }
            let endEff = exp.endTs ?? (exp.startTs + 3600)
            let hrBundle = buildHrAndZones(startTs: exp.startTs, endTs: endEff, fallbackZoneSeconds: exp.zoneSeconds)
            let exItems = buildExercises(from: matchedSets, hrSamples: hrBundle.samples)
            result.append(DailyWorkoutHistorySession(
                id: exp.id,
                title: exp.sport.isEmpty ? exp.kind.rawValue.capitalized : exp.sport,
                kind: exp.kind,
                startTs: exp.startTs,
                endTs: exp.endTs,
                exercises: exItems,
                pins: buildPins(from: exItems, pointTs: hrBundle.pointTs),
                hrPoints: hrBundle.points,
                zoneRows: hrBundle.zones,
                avgHr: exp.avgHr ?? hrBundle.avg,
                maxHr: exp.maxHr ?? hrBundle.peak,
                strain: exp.strain
            ))
        }

        let remainingSets = allSets.enumerated().compactMap { consumedSetIndices.contains($0.offset) ? nil : $0.element }
        if !remainingSets.isEmpty {
            let tsList = remainingSets.compactMap(\.loggedAtTs)
            let sStart = tsList.min().map { $0 - 120 }
            let sEnd = tsList.max().map { max($0 + 180, (sStart ?? $0) + 600) }
            let hrBundle = buildHrAndZones(startTs: sStart, endTs: sEnd)
            let exItems = buildExercises(from: remainingSets, hrSamples: hrBundle.samples)
            result.append(DailyWorkoutHistorySession(
                id: "lifting-\(date.string)",
                title: "Strength Session",
                kind: .lifting,
                startTs: sStart,
                endTs: sEnd,
                exercises: exItems,
                pins: buildPins(from: exItems, pointTs: hrBundle.pointTs),
                hrPoints: hrBundle.points,
                zoneRows: hrBundle.zones,
                avgHr: hrBundle.avg,
                maxHr: hrBundle.peak,
                strain: nil
            ))
        }

        return result
    }
}

