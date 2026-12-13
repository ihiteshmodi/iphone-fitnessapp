import Foundation

public struct LabAssayContext: Equatable {
    public var sex: LabSex
    public var reproductiveStatus: LabReproductiveStatus?
    public var onTRTOrHRT: Bool
    public var onSteroids: Bool
    public var usesBiotin: Bool

    public init(preferences: LabPreferences, usesBiotin: Bool = false) {
        self.init(sex: preferences.sex, reproductiveStatus: preferences.reproductiveStatus, onTRTOrHRT: preferences.onTRTOrHRT,
                  onSteroids: preferences.activeMedications.contains(.corticosteroid), usesBiotin: usesBiotin)
    }

    public init(sex: LabSex, reproductiveStatus: LabReproductiveStatus? = nil, onTRTOrHRT: Bool = false,
                onSteroids: Bool = false, usesBiotin: Bool = false) {
        self.sex = sex
        self.reproductiveStatus = reproductiveStatus
        self.onTRTOrHRT = onTRTOrHRT
        self.onSteroids = onSteroids
        self.usesBiotin = usesBiotin
    }
}

public struct LabAssayAdvice: Equatable {
    public enum Level: Int, Equatable { case required, preferred, standard }

    public let matrix: String
    public let preferredAssay: String
    public let targetPopulation: String
    public let assayPitfall: String
    public let level: Level
    public let contextNotes: [String]
}

public enum LabAssayAdvisor {
    /// Methods that fit this person, required first, then preferred, then the routine ones. Methods written for the other sex are dropped.
    public static func advice(for marker: LabMarker, context: LabAssayContext) -> [LabAssayAdvice] {
        marker.specimens.enumerated()
            .filter { fitsSex($0.element.targetPopulation, context.sex) }
            .map { index, spec in (index, LabAssayAdvice(
                matrix: spec.matrix, preferredAssay: spec.preferredAssay, targetPopulation: spec.targetPopulation,
                assayPitfall: spec.assayPitfall, level: level(of: spec, context), contextNotes: notes(of: spec, context)))
            }
            .sorted { ($0.1.level.rawValue, $0.0) < ($1.1.level.rawValue, $1.0) }
            .map(\.1)
    }

    /// True when the routine method would mislead this person, so the draw needs a specific request.
    public static func isSpecialDraw(_ marker: LabMarker, context: LabAssayContext) -> Bool {
        advice(for: marker, context: context).contains { $0.level != .standard }
    }

    private static let maleWord = try! NSRegularExpression(pattern: #"(?<![a-z])males?\b"#, options: .caseInsensitive)

    private static func hasMale(_ text: String) -> Bool {
        maleWord.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func hasFemale(_ text: String) -> Bool { text.range(of: "female", options: .caseInsensitive) != nil }

    private static func fitsSex(_ population: String, _ sex: LabSex) -> Bool {
        let male = hasMale(population), female = hasFemale(population)
        switch sex {
        case .any: return true
        case .male: return male || !female
        case .female: return female || !male
        }
    }

    private static func level(of spec: LabSpecimenAssay, _ context: LabAssayContext) -> LabAssayAdvice.Level {
        let text = spec.preferredAssay + " " + spec.assayPitfall
        if let audience = requiredAudience(in: text) {
            return appliesToYou(audience, context) ? .required : .standard
        }
        if mandatoryWording(in: text) { return .required }
        return isSpecialMethod(spec) ? .preferred : .standard
    }

    /// "Required" on its own, or a collection rule ("must be collected in a chilled tube"); not "must be interpreted" or "required in these scenarios".
    private static func mandatoryWording(in text: String) -> Bool {
        text.range(of: #"\brequired\b(?! (in|if|when|for|only|to|by)\b)|\bmust be (collected|chilled|kept|drawn)\b"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func requiredAudience(in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"required for ([^;.]+)"#, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    private static func appliesToYou(_ audience: String, _ context: LabAssayContext) -> Bool {
        switch context.sex {
        case .male: return hasMale(audience)
        case .female:
            guard hasFemale(audience) else { return false }
            guard audience.range(of: "postmenopausal", options: .caseInsensitive) != nil else { return true }
            return context.reproductiveStatus == .postmenopausal || context.reproductiveStatus == .postmenopausalHRT
        case .any: return true
        }
    }

    /// The vault's lead method is a specific one (not "X or LC-MS/MS" as an option), or the sample is red cells.
    private static func isSpecialMethod(_ spec: LabSpecimenAssay) -> Bool {
        if spec.matrix.caseInsensitiveCompare("RBC") == .orderedSame { return true }
        let lead = spec.preferredAssay.lowercased()
            .components(separatedBy: CharacterSet(charactersIn: ";(")).first?
            .components(separatedBy: " or ").first ?? ""
        return ["equilibrium dialysis", "chilled", "ultrasensitive", "high-sensitivity", "lc-ms", "tandem mass"].contains { lead.contains($0) }
    }

    private static func notes(of spec: LabSpecimenAssay, _ context: LabAssayContext) -> [String] {
        var notes: [String] = []
        let population = spec.targetPopulation.lowercased(), pitfall = spec.assayPitfall.lowercased()
        if context.onTRTOrHRT, population.contains("trt") || population.contains("hrt") {
            notes.append("You are on TRT/HRT: this is the monitoring method the vault describes for you.")
        }
        if context.usesBiotin, pitfall.contains("biotin") {
            notes.append("You take biotin: stop it before the draw, it distorts this assay.")
        }
        if context.onSteroids, ["steroid", "glucocorticoid", "prednis"].contains(where: pitfall.contains) {
            notes.append("You take steroids: they change this result, tell the lab.")
        }
        return notes
    }
}
