import Foundation

/// What a pattern's signature rules may look at, taken from the latest results across the draws.
struct PatternInputs {
    let sex: LabSex
    let isSmoker: Bool
    let isEnduranceAthlete: Bool
    let results: [String: LabResult]
    /// Older results per marker, newest first, for rules that need a repeat test (sustained hs-CRP).
    let history: [String: [LabResult]]
    let status: (String) -> MarkerStatus?
    let standardRange: (String) -> (low: Double?, high: Double?)

    func value(_ id: String) -> Double? { results[id].map { $0.defaultValue ?? $0.value } }
}

/// The exact numeric signatures of the six pattern engines, transcribed from `patterns.json` (`diagnostic_logic.primary_signature`).
/// Each rule lists the numbers it cites so a test can check them against the vault text. A pattern fires only when its signature
/// holds; suboptimal drift inside the lab range never satisfies a "low" or "high" condition on its own.
enum LabPatternSignatureRules {
    static let citedNumbers: [String: [String]] = [
        "thyroid-conversion": ["1.0", "2.5", "1.4", "3.0", "15", "0.15"],
        "hpa-axis-dysregulation": ["20", "10", "5"],
        "inflammation-cascade": ["1.0"],
        "iron-and-inflammation": ["30", "50", "150", "200", "250"],
        "metabolic-dysfunction-cluster": ["1.5", "2.0", "95", "5.4", "25"],
        "your-heart-risk-putting-the-markers-together": ["100", "125", "50", "1.0", "120", "130", "0"],
    ]

    /// nil when this pattern has no explicit rule (a catalogue from another source), so the caller reads its text.
    static func matches(slug: String, _ inputs: PatternInputs) -> Bool? {
        switch slug {
        case "thyroid-conversion": return thyroidConversion(inputs)
        case "hpa-axis-dysregulation": return hpaAxis(inputs)
        case "inflammation-cascade": return inflammationCascade(inputs)
        case "iron-and-inflammation": return ironAndInflammation(inputs)
        case "metabolic-dysfunction-cluster": return metabolicCluster(inputs)
        case "your-heart-risk-putting-the-markers-together": return heartRisk(inputs)
        default: return nil
        }
    }

    // MARK: 02.14.01

    private static func thyroidConversion(_ i: PatternInputs) -> Bool {
        guard let tsh = i.value("tsh"), let t4 = i.value("free-t4"), let t3 = i.value("free-t3"), let rt3 = i.value("reverse-t3"), rt3 > 0
        else { return false }
        return (1.0...2.5).contains(tsh) && (1.0...1.4).contains(t4) && t3 < 3.0 && rt3 > 15 && t3 / rt3 < 0.15
    }

    // MARK: 02.14.02

    enum Diurnal { case flattened, reversed }

    static func diurnal(_ i: PatternInputs) -> Diurnal? {
        let text = (i.results["salivary-cortisol"]?.textValue ?? "").lowercased()
        if text.contains("flat") { return .flattened }
        if text.contains("revers") || text.contains("elevated evening") { return .reversed }
        return nil
    }

    private static func hpaAxis(_ i: PatternInputs) -> Bool {
        guard let cortisol = i.value("cortisol") else { return false }
        let dhea = i.value("dhea-s")
        let dheaWithinRange = dhea != nil && !(i.status("dhea-s")?.isClinical ?? false)
        let dheaLow: Bool = {
            guard let dhea else { return false }
            if i.status("dhea-s") == .clinicallyLow { return true }
            let range = i.standardRange("dhea-s")
            guard let low = range.low, let high = range.high, high > low else { return false }
            return dhea <= low + 0.25 * (high - low)
        }()
        let adapting = cortisol > 20 && dheaWithinRange
        // The ratio is "elevated" whenever cortisol is above 20 and DHEA-S is in its bottom quartile; patterns.json gives it no number of its own.
        let unableToAdapt = cortisol > 20 && dheaLow
        let exhausted = cortisol < 10 && dheaLow && diurnal(i) == .flattened
        let reversedRhythm = cortisol <= 20 && diurnal(i) == .reversed
        return adapting || unableToAdapt || exhausted || reversedRhythm
    }

    // MARK: 02.14.03

    private static func inflammationCascade(_ i: PatternInputs) -> Bool {
        guard let crp = i.value("hs-crp"), crp > 1.0, sustained(crp: i), i.value("ferritin") != nil,
              i.status("ferritin")?.isHigh == true, i.value("tsat") != nil, !(i.status("tsat")?.isClinical ?? false)
        else { return false }
        return true
    }

    /// The vault's wording: sustained on 2 consecutive tests 2 - 4 weeks apart, so a second hs-CRP above 1.0 mg/L taken 14 to 28 days before the latest.
    private static func sustained(crp i: PatternInputs) -> Bool {
        guard let latest = i.results["hs-crp"] else { return false }
        return (i.history["hs-crp"] ?? []).contains { earlier in
            guard earlier.id != latest.id else { return false }
            let gap = latest.date.days(since: earlier.date)
            return gap >= 14 && gap <= 28 && (earlier.defaultValue ?? earlier.value) > 1.0
        }
    }

    // MARK: 02.14.04

    private static func ironAndInflammation(_ i: PatternInputs) -> Bool {
        guard let ferritin = i.value("ferritin") else { return false }
        let lowLimit = i.isEnduranceAthlete ? 50.0 : 30.0
        let highLimit = i.sex == .female ? 150.0 : 200.0
        return ferritin < lowLimit || ferritin > highLimit
    }

    // MARK: 02.14.05

    private static func metabolicCluster(_ i: PatternInputs) -> Bool {
        var met = 0
        if let homa = i.value("homa-ir") ?? product(i.value("glucose"), i.value("fasting-insulin")).map({ $0 / 405 }), homa > 1.5 { met += 1 }
        if let tgHdl = i.value("tg-hdl") ?? quotient(i.value("triglycerides"), i.value("hdl-c")), tgHdl > 2.0 { met += 1 }
        if let glucose = i.value("glucose"), glucose >= 95 { met += 1 }
        if let a1c = i.value("hba1c"), a1c > 5.4 { met += 1 }
        if let alt = i.value("alt"), alt > 25 { met += 1 }
        return met >= 2
    }

    private static func product(_ a: Double?, _ b: Double?) -> Double? {
        guard let a, let b else { return nil }
        return a * b
    }

    private static func quotient(_ a: Double?, _ b: Double?) -> Double? {
        guard let a, let b, b != 0 else { return nil }
        return a / b
    }

    // MARK: 02.15.01

    private static func heartRisk(_ i: PatternInputs) -> Bool {
        if let apob = i.value("apob"), apob >= 100 { return true }
        if let lpa = i.results["lp-a"] ?? i.results["lpa"] {
            let value = lpa.defaultValue ?? lpa.value
            if lpa.unit.lowercased() == "mg/dl" ? value >= 50 : value >= 125 { return true }
        }
        if let crp = i.value("hs-crp"), crp >= 1.0 { return true }
        if let bp = i.results["blood-pressure"], bp.value >= 120 || (bp.secondaryValue ?? 0) >= 80 { return true }
        if i.isSmoker { return true }
        if let cac = i.results["cac-score"], cac.unit == "AU", cac.value > 0 { return true }
        return false
    }
}
