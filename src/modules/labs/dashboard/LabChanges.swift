import Foundation

/// Which draws a "Changes" comparison looks at.
public enum LabChangeRange: Equatable {
    /// First-ever draw to the latest.
    case overall
    /// The latest draw against the one before it.
    case lastDraw
    /// The latest draw against the one N draws earlier (N = 1 is the same as `.lastDraw`).
    case lastDraws(Int)
    case custom(from: ISODate, to: ISODate)
}

/// The five-way reading collapsed to the words the Changes view shows.
public enum LabChangeStatus: Equatable {
    case optimal, suboptimal, labLow, labHigh

    public var title: String {
        switch self {
        case .optimal: return "Optimal"
        case .suboptimal: return "Suboptimal"
        case .labLow: return "Lab Low"
        case .labHigh: return "Lab High"
        }
    }
}

public struct LabMarkerChange: Equatable, Identifiable {
    public var id: String { marker.id }
    public let marker: LabMarker
    public let first: LabResult
    public let last: LabResult
    public let firstStatus: LabChangeStatus
    public let lastStatus: LabChangeStatus
    /// The marker's results inside the range, oldest first, in the marker's default unit.
    public let points: [TrendPoint]
    /// The reading of the newest result: the graph's zone bands are built from it, as on the marker page.
    public let lastReading: LabReading
}

public struct LabChanges: Equatable {
    public let deteriorated: [LabMarkerChange]
    public let improved: [LabMarkerChange]
    /// The first and last draw date that were compared; nil when no draws fall in the range.
    public let from: ISODate?
    public let to: ISODate?
    public let drawCount: Int

    public static func build(range: LabChangeRange, draws: [LabDraw], results: [LabResult], catalogue: LabCatalogue,
                             preferences: LabPreferences, genotypes: [GenotypeEntry] = [],
                             overrides: [String: LabMarkerOverride] = [:]) -> LabChanges {
        let window = drawsInRange(range, draws)
        let order = Dictionary(uniqueKeysWithValues: window.enumerated().map { ($0.element.id, $0.offset) })
        let visible = Set(catalogue.visibleMarkers(for: preferences.sex).map(\.id))
        let byMarker = Dictionary(grouping: results.filter { order[$0.drawID] != nil && visible.contains($0.markerID) }, by: \.markerID)

        var deteriorated: [LabMarkerChange] = []
        var improved: [LabMarkerChange] = []
        for (markerID, found) in byMarker {
            let inOrder = found.sorted { (order[$0.drawID]!, $0.id) < (order[$1.drawID]!, $1.id) }
            guard let marker = catalogue.marker(markerID), let first = inOrder.first, let last = inOrder.last,
                  first.drawID != last.drawID else { continue }
            func status(_ result: LabResult) -> (LabChangeStatus, LabReading)? {
                let draft = window[order[result.drawID]!].draft
                let reading = LabReader.read(result: result, marker: marker, preferences: preferences, draw: draft,
                                             genotypes: genotypes, personalOverride: overrides[markerID])
                let words = changeStatus(LabLatestSnapshot.classify(result: result, marker: marker, reading: reading, sex: preferences.sex))
                return words.map { ($0, reading) }
            }
            guard let (firstStatus, _) = status(first), let (lastStatus, lastReading) = status(last),
                  (firstStatus == .optimal) != (lastStatus == .optimal) else { continue }
            let points = inOrder.compactMap { result in
                (result.defaultValue ?? (result.defaultUnit == nil ? result.value : nil)).map { TrendPoint(date: result.date, value: $0) }
            }
            let change = LabMarkerChange(marker: marker, first: first, last: last, firstStatus: firstStatus,
                                         lastStatus: lastStatus, points: points, lastReading: lastReading)
            if firstStatus == .optimal { deteriorated.append(change) } else { improved.append(change) }
        }
        let byName = { (a: LabMarkerChange, b: LabMarkerChange) in a.marker.name < b.marker.name }
        return LabChanges(deteriorated: deteriorated.sorted(by: byName), improved: improved.sorted(by: byName),
                          from: window.first?.draft.date, to: window.last?.draft.date, drawCount: window.count)
    }

    /// Oldest first. "Last N draws" means the latest draw and the N draws before it.
    private static func drawsInRange(_ range: LabChangeRange, _ draws: [LabDraw]) -> [LabDraw] {
        let ordered = draws.sorted { ($0.draft.date, $0.id) < ($1.draft.date, $1.id) }
        switch range {
        case .overall: return ordered
        case .lastDraw: return Array(ordered.suffix(2))
        case .lastDraws(let count): return Array(ordered.suffix(max(count, 1) + 1))
        case .custom(let from, let to): return ordered.filter { $0.draft.date >= from && $0.draft.date <= to }
        }
    }

    /// Nil when the marker has no optimal band or lab range to judge against: it cannot be called better or worse.
    private static func changeStatus(_ classification: LabRangeClassification) -> LabChangeStatus? {
        switch classification {
        case .optimal: return .optimal
        case .withinLabBelowOptimal, .withinLabAboveOptimal, .disputed, .low, .high: return .suboptimal
        case .belowLabRange: return .labLow
        case .aboveLabRange: return .labHigh
        case .withinLabNoOptimal, .recorded: return nil
        }
    }

    public static func build(range: LabChangeRange, catalogue: LabCatalogue, draws service: LabDrawService,
                             preferences: LabPreferences, genotypes: [GenotypeEntry] = [],
                             overrides: [String: LabMarkerOverride] = [:]) throws -> LabChanges {
        let draws = try service.draws()
        let results = try draws.flatMap { try service.results(inDraw: $0.id) }
        return build(range: range, draws: draws, results: results, catalogue: catalogue,
                     preferences: preferences, genotypes: genotypes, overrides: overrides)
    }
}
