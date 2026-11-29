import Foundation

public enum WhoopVo2MaxEstimator: String, Codable, Equatable, Sendable {
    case nes = "nes"
    case uth = "uth"
}

public enum WhoopLongevityReadiness: String, Codable, Equatable, Sendable {
    case estimate = "estimate"
    case ready = "ready"
}

public struct WhoopLongevityDayInput: Equatable, Sendable {
    public let date: String
    public let restingHr: Double?
    /// Canonical `0–21` Strain (automatically normalized to `0–100` Effort via `(strain / 21.0) * 100.0`).
    public let strain0To21: Double?
    public let sleepMinutes: Double?
    public let rmssdMs: Double?
    public let steps: Double?

    public init(date: String, restingHr: Double?, strain0To21: Double?, sleepMinutes: Double?, rmssdMs: Double?, steps: Double?) {
        self.date = date
        self.restingHr = restingHr
        self.strain0To21 = strain0To21
        self.sleepMinutes = sleepMinutes
        self.rmssdMs = rmssdMs
        self.steps = steps
    }

    public var normalizedEffort0To100: Double? {
        guard let s = strain0To21, s.isFinite else { return nil }
        return min(100.0, max(0.0, (s / 21.0) * 100.0))
    }
}

public struct WhoopLongevityFactorBreakdown: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let actualText: String
    public let standardText: String
    /// Positive means younger (protective), negative means older.
    public let yearsYoungerDelta: Double

    public init(id: String, title: String, actualText: String, standardText: String, yearsYoungerDelta: Double) {
        self.id = id
        self.title = title
        self.actualText = actualText
        self.standardText = standardText
        self.yearsYoungerDelta = yearsYoungerDelta
    }
}

public struct WhoopFitnessAgeResult: Equatable, Sendable {
    public let vo2MaxMlKgMin: Double
    public let estimator: WhoopVo2MaxEstimator
    public let see: Double
    public let pai: Double
    public let activeDays: Int
    public let medianRhr: Double
    public let fitnessAge: Double
    public let deltaYearsYounger: Double
    public let readiness: WhoopLongevityReadiness
    public var factorBreakdowns: [WhoopLongevityFactorBreakdown] = []
}

public struct WhoopVitalityResult: Equatable, Sendable {
    public let bodyAge: Double
    public let deltaYearsYounger: Double
    public let vitalityScore: Double
    public let netLogHazard: Double
    public let factorHazards: [String: Double]
    public let factorsUsed: Int
    public var factorBreakdowns: [WhoopLongevityFactorBreakdown] = []
}

public enum WhoopLongevityEngines {
    // MARK: - §4.1 `VO2 Max` (`vo2max_est`) & `Fitness Age` (`fitness_age`)

    public static func physicalActivityIndexFromEffort(activeDaysPerWeek: Int, meanActiveEffort0To100: Double) -> Double {
        let f: Double
        switch activeDaysPerWeek {
        case ..<1: f = 0.0
        case 1: f = 0.5
        case 2: f = 1.0
        case 3, 4: f = 2.5
        default: f = 5.0
        }
        guard f > 0 else { return 0.0 }
        return f * min(3.0, max(0.0, meanActiveEffort0To100 / 30.0))
    }

    public static func computeFitnessAge(
        days7: [WhoopLongevityDayInput],
        chronoAge: Double,
        sex: String,
        waistCm: Double?
    ) -> WhoopFitnessAgeResult? {
        let trimmedSex = sex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard chronoAge > 0, !trimmedSex.isEmpty else { return nil }

        let window = Array(days7.suffix(7))
        let rhrs = window.compactMap { d -> Double? in
            guard let r = d.restingHr, r > 0 else { return nil }
            return r
        }
        guard rhrs.count >= 4, let medRhr = WhoopMath.median(rhrs), medRhr > 0 else { return nil }
        let readiness: WhoopLongevityReadiness = rhrs.count >= 6 ? .ready : .estimate

        let activeEfforts = window.compactMap(\.normalizedEffort0To100).filter { $0 >= 30.0 }
        let meanActive = WhoopMath.mean(activeEfforts) ?? 0.0
        let pai = physicalActivityIndexFromEffort(activeDaysPerWeek: activeEfforts.count, meanActiveEffort0To100: meanActive)

        let isFemale = (trimmedSex.lowercased() == "female")
        // Nes et al. 2011 HUNT3 coefficients
        let intercept = isFemale ? 74.74 : 100.27
        let cAge = isFemale ? 0.247 : 0.296
        let cWc = isFemale ? 0.259 : 0.369
        let cRhr = isFemale ? 0.114 : 0.155
        let cPai = isFemale ? 0.198 : 0.226
        let see = isFemale ? 5.14 : 5.70

        let vo2Max: Double
        let estimator: WhoopVo2MaxEstimator
        if let wc = waistCm, wc > 0 {
            vo2Max = intercept - cAge * chronoAge + cPai * pai - cWc * wc - cRhr * medRhr
            estimator = .nes
        } else {
            vo2Max = 15.3 * ((208.0 - 0.7 * chronoAge) / medRhr)
            estimator = .uth
        }

        let rawFitnessAge = chronoAge + (cRhr * (medRhr - 65.0) - cPai * (pai - 5.0)) / cAge
        let fitnessAge = min(80.0, max(20.0, rawFitnessAge))
        let rhrYearsYounger = -(cRhr * (medRhr - 65.0)) / cAge
        let paiYearsYounger = (cPai * (pai - 5.0)) / cAge
        var faBreakdowns: [WhoopLongevityFactorBreakdown] = [
            WhoopLongevityFactorBreakdown(
                id: "rhr",
                title: "Median Resting HR",
                actualText: String(format: "%.1f bpm", medRhr),
                standardText: "65.0 bpm norm",
                yearsYoungerDelta: rhrYearsYounger
            ),
            WhoopLongevityFactorBreakdown(
                id: "pai",
                title: "Weekly Activity (PAI)",
                actualText: String(format: "%.1f (%d active d)", pai, activeEfforts.count),
                standardText: "5.0 PAI norm",
                yearsYoungerDelta: paiYearsYounger
            ),
        ]
        if let wc = waistCm, wc > 0 {
            let waistNorm = isFemale ? 80.0 : 90.0
            let vo2Impact = -cWc * (wc - waistNorm)
            faBreakdowns.append(WhoopLongevityFactorBreakdown(
                id: "waist",
                title: "Waist Circumference (VO2)",
                actualText: String(format: "%.1f cm", wc),
                standardText: String(format: "≤%.0f cm ref", waistNorm),
                yearsYoungerDelta: vo2Impact / max(0.20, cAge * 10.0)
            ))
        }
        faBreakdowns.append(WhoopLongevityFactorBreakdown(
            id: "vo2",
            title: "Estimated VO2 Max (\(estimator == .nes ? "Nes 2011" : "Uth 2004"))",
            actualText: String(format: "%.1f mL/kg/min", vo2Max),
            standardText: String(format: "±%.1f SEE", see),
            yearsYoungerDelta: chronoAge - fitnessAge
        ))

        return WhoopFitnessAgeResult(
            vo2MaxMlKgMin: vo2Max,
            estimator: estimator,
            see: see,
            pai: pai,
            activeDays: activeEfforts.count,
            medianRhr: medRhr,
            fitnessAge: fitnessAge,
            deltaYearsYounger: chronoAge - fitnessAge,
            readiness: readiness,
            factorBreakdowns: faBreakdowns
        )
    }

    /// Reads the latest Waist circumference from `body_measurements` in `fitness.sqlite` and converts to centimeters.
    public static func latestWaistCm(from fitnessDb: Database) throws -> Double? {
        guard let row = try fitnessDb.query("""
            SELECT inches FROM body_measurements
            WHERE site = 'Waist' COLLATE NOCASE
            ORDER BY measured_on DESC, id DESC LIMIT 1
            """).first else {
            return nil
        }
        let unit = try fitnessDb.query("SELECT unit FROM measurement_targets WHERE site = 'Waist' COLLATE NOCASE")
            .first?.optionalText("unit") ?? "in"
        let raw = row.double("inches")
        guard raw > 0 else { return nil }
        return unit == "cm" ? raw : (raw * 2.54)
    }

    // MARK: - §4.2 `Vitality` (`0–100`) & `Body Age` (`body_age`)

    public static func rmssdNorm(forAge age: Double) -> Double {
        let anchors: [(Double, Double)] = [
            (20, 47.0), (30, 40.0), (40, 33.0), (50, 29.0), (60, 25.0), (70, 22.0), (80, 20.0),
        ]
        if age <= anchors.first!.0 { return anchors.first!.1 }
        if age >= anchors.last!.0 { return anchors.last!.1 }
        for i in 1..<anchors.count {
            let (a0, v0) = anchors[i - 1]
            let (a1, v1) = anchors[i]
            if age <= a1 {
                let t = (age - a0) / (a1 - a0)
                return v0 + t * (v1 - v0)
            }
        }
        return 20.0
    }

    public static func sleepConsistency(sleepHours: [Double]) -> Double? {
        let valid = sleepHours.filter { $0 > 0 }
        guard valid.count >= 3 else { return nil }
        let mu = valid.reduce(0, +) / Double(valid.count)
        guard mu > 1e-9 else { return nil }
        let popVar = valid.reduce(0.0) { $0 + ($1 - mu) * ($1 - mu) } / Double(valid.count)
        let sigmaPop = sqrt(popVar)
        return min(1.0, max(0.0, 1.0 - sigmaPop / mu))
    }

    public static func computeVitality(
        days7: [WhoopLongevityDayInput],
        chronoAge: Double,
        vo2MaxPair: (actual: Double, expected: Double)? = nil
    ) -> WhoopVitalityResult? {
        guard chronoAge > 0 else { return nil }
        let window = Array(days7.suffix(7))
        var hazards: [String: Double] = [:]

        let rhrs = window.compactMap { ($0.restingHr ?? 0) > 0 ? $0.restingHr : nil }
        if let medRhr = WhoopMath.median(rhrs) {
            hazards["rhr"] = ((medRhr - 65.0) / 10.0) * 0.100
        }

        if let pair = vo2MaxPair {
            let clamped = min(4.0, max(-4.0, (pair.expected - pair.actual) / 3.5))
            hazards["vo2max"] = clamped * 0.130
        }

        let sleepHours = window.compactMap { d -> Double? in
            guard let m = d.sleepMinutes, m > 0 else { return nil }
            return m / 60.0
        }
        if let meanSleep = WhoopMath.mean(sleepHours) {
            let dev = min(3.0, max(0.0, max(0.0, abs(meanSleep - 7.5) - 0.5)))
            hazards["sleep"] = dev * 0.110
        }
        if let cons = sleepConsistency(sleepHours: sleepHours) {
            hazards["consistency"] = (0.75 - cons) * 0.450
        }

        let hrvVals = window.compactMap { ($0.rmssdMs ?? 0) > 0 ? $0.rmssdMs : nil }
        if let medRmssd = WhoopMath.median(hrvVals) {
            let norm = rmssdNorm(forAge: chronoAge)
            let clamped = min(1.0, max(-1.0, (norm - medRmssd) / norm))
            hazards["hrv"] = clamped * 0.160
        }

        let stepVals = window.compactMap { ($0.steps ?? -1) >= 0 ? $0.steps : nil }
        if let meanSteps = WhoopMath.mean(stepVals) {
            let cappedSteps = min(11_000.0, max(0.0, meanSteps))
            let clamped = min(4.0, max(-4.0, (7000.0 - cappedSteps) / 1000.0))
            hazards["steps"] = clamped * 0.064
        }

        guard hazards.count >= 3 else { return nil }

        let overlapShrink = 0.75
        let lnHazardPerYear = log(2.0) / 8.0
        let netLnH = overlapShrink * hazards.values.reduce(0, +)
        let deltaAge = netLnH / lnHazardPerYear
        let bodyAge = min(90.0, max(20.0, chronoAge + deltaAge))
        let deltaYounger = chronoAge - bodyAge
        let vitality = min(100.0, max(0.0, 50.0 + 2.5 * deltaYounger))

        var breakdowns: [WhoopLongevityFactorBreakdown] = []
        func yearsForHazard(_ lnH: Double) -> Double {
            -lnH * overlapShrink / lnHazardPerYear
        }
        if let lnH = hazards["rhr"], let medRhr = WhoopMath.median(rhrs) {
            breakdowns.append(WhoopLongevityFactorBreakdown(
                id: "rhr", title: "Resting HR",
                actualText: String(format: "%.1f bpm", medRhr),
                standardText: "65.0 bpm ref",
                yearsYoungerDelta: yearsForHazard(lnH)
            ))
        }
        if let lnH = hazards["hrv"], let medRmssd = WhoopMath.median(hrvVals) {
            let norm = rmssdNorm(forAge: chronoAge)
            breakdowns.append(WhoopLongevityFactorBreakdown(
                id: "hrv", title: "HRV vs Age",
                actualText: String(format: "%.0f ms", medRmssd),
                standardText: String(format: "%.0f ms age norm", norm),
                yearsYoungerDelta: yearsForHazard(lnH)
            ))
        }
        if let lnH = hazards["sleep"], let meanSleep = WhoopMath.mean(sleepHours) {
            breakdowns.append(WhoopLongevityFactorBreakdown(
                id: "sleep", title: "Sleep Hours",
                actualText: String(format: "%.1f h/night", meanSleep),
                standardText: "7.0–8.0 h optimal",
                yearsYoungerDelta: yearsForHazard(lnH)
            ))
        }
        if let lnH = hazards["consistency"], let cons = sleepConsistency(sleepHours: sleepHours) {
            breakdowns.append(WhoopLongevityFactorBreakdown(
                id: "consistency", title: "Sleep Consistency",
                actualText: String(format: "%.0f%%", cons * 100.0),
                standardText: "≥75% regularity",
                yearsYoungerDelta: yearsForHazard(lnH)
            ))
        }
        if let lnH = hazards["steps"], let meanSteps = WhoopMath.mean(stepVals) {
            breakdowns.append(WhoopLongevityFactorBreakdown(
                id: "steps", title: "Daily Steps",
                actualText: "\(Int(meanSteps.rounded())) steps/d",
                standardText: "7,000–11,000 ref",
                yearsYoungerDelta: yearsForHazard(lnH)
            ))
        }
        if let lnH = hazards["vo2max"], let pair = vo2MaxPair {
            breakdowns.append(WhoopLongevityFactorBreakdown(
                id: "vo2max", title: "VO2 Max vs Expected",
                actualText: String(format: "%.1f mL/kg/m", pair.actual),
                standardText: String(format: "%.1f expected", pair.expected),
                yearsYoungerDelta: yearsForHazard(lnH)
            ))
        }

        return WhoopVitalityResult(
            bodyAge: bodyAge,
            deltaYearsYounger: deltaYounger,
            vitalityScore: vitality,
            netLogHazard: netLnH,
            factorHazards: hazards,
            factorsUsed: hazards.count,
            factorBreakdowns: breakdowns
        )
    }
}

// MARK: - ACSM Treadmill VO2 Max Calculator & Editable Store

public struct TreadmillVo2Draft: Equatable, Sendable {
    public var loggedOn: ISODate
    public var speedKmh: Double
    public var gradePct: Double
    public var durationMin: Double
    public var steadyHr: Int?
    public var restingHr: Int?
    public var maxHr: Int?
    public var notes: String?

    public init(loggedOn: ISODate, speedKmh: Double, gradePct: Double, durationMin: Double,
                steadyHr: Int? = nil, restingHr: Int? = nil, maxHr: Int? = nil, notes: String? = nil) {
        self.loggedOn = loggedOn
        self.speedKmh = speedKmh
        self.gradePct = gradePct
        self.durationMin = durationMin
        self.steadyHr = steadyHr
        self.restingHr = restingHr
        self.maxHr = maxHr
        self.notes = notes
    }
}

public struct TreadmillVo2Log: Identifiable, Equatable, Sendable {
    public let id: Int
    public let loggedOn: ISODate
    public let speedKmh: Double
    public let gradePct: Double
    public let durationMin: Double
    public let steadyHr: Int?
    public let restingHr: Int?
    public let maxHr: Int?
    public let vo2MlKgMin: Double
    public let estimatedVo2Max: Double
    public let notes: String?
}

public final class AcsmTreadmillVo2Service {
    private let db: Database

    public init(_ db: Database) {
        self.db = db
    }

    /// ACSM walking (`< 7.2 km/h` = `2.0 m/s`) vs running (`>= 7.2 km/h`) metabolic equation:
    /// - Walk: `VO2 = 0.1 * speed_m_min + 1.8 * speed_m_min * grade + 3.5`
    /// - Run:  `VO2 = 0.2 * speed_m_min + 0.9 * speed_m_min * grade + 3.5`
    /// When submaximal (`steadyHr < maxHr` with known `restingHr`), scales via Swain & Leutholtz `%HRR`:
    /// `VO2_max = (VO2 - 3.5) / %HRR + 3.5`.
    public static func calculate(
        speedKmh: Double,
        gradePct: Double,
        steadyHr: Int? = nil,
        restingHr: Int? = nil,
        maxHr: Int? = nil
    ) -> (vo2MlKgMin: Double, estimatedVo2Max: Double) {
        let speedMPerMin = (speedKmh * 1000.0) / 60.0
        let grade = max(0.0, gradePct) / 100.0
        let isRunning = speedKmh >= 7.2 // 2.0 m/s ACSM walk/run threshold
        let vo2 = isRunning
            ? (0.2 * speedMPerMin + 0.9 * speedMPerMin * grade + 3.5)
            : (0.1 * speedMPerMin + 1.8 * speedMPerMin * grade + 3.5)
        if let shr = steadyHr, let rhr = restingHr, let mhr = maxHr, mhr > rhr, shr > rhr && shr < mhr {
            let hrrFrac = min(1.0, max(0.30, Double(shr - rhr) / Double(mhr - rhr)))
            let estMax = (vo2 - 3.5) / hrrFrac + 3.5
            return (vo2, estMax)
        }
        return (vo2, vo2)
    }

    @discardableResult
    public func addLog(_ draft: TreadmillVo2Draft) throws -> Int {
        try validate(draft)
        let calc = Self.calculate(speedKmh: draft.speedKmh, gradePct: draft.gradePct,
                                  steadyHr: draft.steadyHr, restingHr: draft.restingHr, maxHr: draft.maxHr)
        try db.execute("""
            INSERT INTO treadmill_vo2_logs (
                logged_on, speed_kmh, grade_pct, duration_min, steady_hr, resting_hr, max_hr,
                vo2_ml_kg_min, estimated_vo2max, notes
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [
                .text(draft.loggedOn.string), .double(draft.speedKmh), .double(draft.gradePct),
                .double(draft.durationMin), .optional(draft.steadyHr), .optional(draft.restingHr),
                .optional(draft.maxHr), .double(calc.vo2MlKgMin), .double(calc.estimatedVo2Max),
                .optional(Self.clean(draft.notes)),
            ])
        return db.lastInsertRowID
    }

    public func updateLog(id: Int, _ draft: TreadmillVo2Draft) throws {
        try validate(draft)
        guard !(try db.query("SELECT 1 FROM treadmill_vo2_logs WHERE id = ?", [.int(Int64(id))])).isEmpty else {
            throw ValidationError("Treadmill log not found")
        }
        let calc = Self.calculate(speedKmh: draft.speedKmh, gradePct: draft.gradePct,
                                  steadyHr: draft.steadyHr, restingHr: draft.restingHr, maxHr: draft.maxHr)
        try db.execute("""
            UPDATE treadmill_vo2_logs SET
                logged_on = ?, speed_kmh = ?, grade_pct = ?, duration_min = ?, steady_hr = ?,
                resting_hr = ?, max_hr = ?, vo2_ml_kg_min = ?, estimated_vo2max = ?, notes = ?
            WHERE id = ?
            """, [
                .text(draft.loggedOn.string), .double(draft.speedKmh), .double(draft.gradePct),
                .double(draft.durationMin), .optional(draft.steadyHr), .optional(draft.restingHr),
                .optional(draft.maxHr), .double(calc.vo2MlKgMin), .double(calc.estimatedVo2Max),
                .optional(Self.clean(draft.notes)), .int(Int64(id)),
            ])
    }

    public func deleteLog(id: Int) throws {
        try db.execute("DELETE FROM treadmill_vo2_logs WHERE id = ?", [.int(Int64(id))])
    }

    public func logs() throws -> [TreadmillVo2Log] {
        try db.query("SELECT * FROM treadmill_vo2_logs ORDER BY logged_on DESC, id DESC").compactMap { row in
            guard let day = ISODate(row.text("logged_on")) else { return nil }
            return TreadmillVo2Log(
                id: row.int("id"),
                loggedOn: day,
                speedKmh: row.double("speed_kmh"),
                gradePct: row.double("grade_pct"),
                durationMin: row.double("duration_min"),
                steadyHr: row.optionalInt("steady_hr"),
                restingHr: row.optionalInt("resting_hr"),
                maxHr: row.optionalInt("max_hr"),
                vo2MlKgMin: row.double("vo2_ml_kg_min"),
                estimatedVo2Max: row.double("estimated_vo2max"),
                notes: row.optionalText("notes")
            )
        }
    }

    private func validate(_ draft: TreadmillVo2Draft) throws {
        guard draft.speedKmh.isFinite && draft.speedKmh > 0 else { throw ValidationError("Speed must be > 0 km/h") }
        guard draft.gradePct.isFinite && draft.gradePct >= 0 else { throw ValidationError("Grade cannot be negative") }
        guard draft.durationMin.isFinite && draft.durationMin > 0 else { throw ValidationError("Duration must be > 0 min") }
    }

    private static func clean(_ text: String?) -> String? {
        guard let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }
}

// MARK: - Spec §5.3.2: GPS Outdoor 1-km Split Submaximal VO2 Max (`vo2maxSubmaxEstimate`)

public struct WhoopGpsSplit: Equatable, Sendable {
    public let meters: Double
    public let durationSec: Double
    public let avgHrBpm: Int
    public let startAltM: Double?
    public let endAltM: Double?

    public init(meters: Double, durationSec: Double, avgHrBpm: Int, startAltM: Double? = nil, endAltM: Double? = nil) {
        self.meters = meters
        self.durationSec = durationSec
        self.avgHrBpm = avgHrBpm
        self.startAltM = startAltM
        self.endAltM = endAltM
    }

    public var gradePercent: Double {
        guard meters > 0, let s = startAltM, let e = endAltM else { return 0.0 }
        return ((e - s) / meters) * 100.0
    }
}

public struct WhoopGpsVo2Result: Equatable, Sendable {
    public let vo2MaxMlKgMin: Double
    public let submaxVo2MlKgMin: Double
    public let hrrFraction: Double
    public let confidence: Double
}

public enum WhoopOutdoorGpsVo2Engine {
    public static let minBoutSec: Double = 300.0
    public static let minHrr: Double = 0.40
    public static let maxHrr: Double = 0.90
    public static let runThresholdMps: Double = 2.0

    public static func estimateSubmax(
        boutDurationSec: Double,
        speedMps: Double,
        gradePercent: Double = 0.0,
        avgHrBpm: Int,
        restingHrBpm: Int,
        hrMaxBpm: Int
    ) -> WhoopGpsVo2Result? {
        guard boutDurationSec >= minBoutSec,
              speedMps.isFinite && speedMps > 0,
              (hrMaxBpm - restingHrBpm) >= 20 else {
            return nil
        }
        let hrr = Double(avgHrBpm - restingHrBpm) / Double(hrMaxBpm - restingHrBpm)
        guard hrr >= minHrr && hrr <= maxHrr else { return nil }

        let v = 60.0 * speedMps
        let g = gradePercent / 100.0
        let vo2Sub = speedMps >= runThresholdMps
            ? (0.2 * v + 0.9 * v * g + 3.5)
            : (0.1 * v + 1.8 * v * g + 3.5)
        let vo2Max = 3.5 + (vo2Sub - 3.5) / hrr
        guard vo2Max > 3.5 && vo2Max <= 95.0 else { return nil }
        let conf = min(0.60, max(0.25, 0.60 - 0.25 * (abs(hrr - 0.65) / 0.25)))
        return WhoopGpsVo2Result(vo2MaxMlKgMin: vo2Max, submaxVo2MlKgMin: vo2Sub, hrrFraction: hrr, confidence: conf)
    }

    /// Selects the full 1-km split (`meters >= 999 m`) with the longest steady `durationSec` (`>= 300 s`) and computes `vo2maxSubmaxEstimate`.
    public static func fromOneKmSplits(_ splits: [WhoopGpsSplit], restingHrBpm: Int, hrMaxBpm: Int) -> WhoopGpsVo2Result? {
        let full = splits.filter { $0.meters >= 999.0 && $0.durationSec >= minBoutSec }
        guard let best = full.max(by: { $0.durationSec < $1.durationSec }) else { return nil }
        return estimateSubmax(
            boutDurationSec: best.durationSec,
            speedMps: best.meters / best.durationSec,
            gradePercent: best.gradePercent,
            avgHrBpm: best.avgHrBpm,
            restingHrBpm: restingHrBpm,
            hrMaxBpm: hrMaxBpm
        )
    }
}
