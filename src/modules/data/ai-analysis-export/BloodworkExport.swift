import Foundation

/// The bloodwork sections of the AI-analysis export: draws with context and readings, and the active patterns.
struct BloodworkExport {
    private let db: Database
    private let catalogue: LabCatalogue
    private let today: ISODate
    private let draws: LabDrawService
    private let preferences: LabPreferences
    private let genotypes: [GenotypeEntry]

    init(db: Database, catalogue: LabCatalogue, today: ISODate) throws {
        self.db = db
        self.catalogue = catalogue
        self.today = today
        draws = LabDrawService(db, catalogue: catalogue)
        preferences = try LabSettings(db).load()
        genotypes = try GeneticsService(db, catalogue: catalogue).entries()
    }

    /// The draws inside the range. With none inside, every marker's newest result on or before the end date, grouped under the draw
    /// it came from and tagged as outside the window.
    func draws(span: (from: ISODate, to: ISODate, label: String), selection: AiMarkerSelection) throws -> Any {
        // Newest first; a draw with no results yet holds nothing to report.
        let upToEnd = try draws.draws().filter { $0.draft.date <= span.to }
            .map { (draw: $0, rows: try draws.results(inDraw: $0.id)) }
            .filter { !$0.rows.isEmpty }
        guard !upToEnd.isEmpty else { return AiAnalysisExportService.nothingRecorded(by: span.to) }
        let inRange = upToEnd.filter { $0.draw.draft.date >= span.from }
        let isBaseline = inRange.isEmpty
        var seen: Set<String> = []
        let newestFirst = isBaseline ? upToEnd.map { (draw: $0.draw, rows: $0.rows.filter { seen.insert($0.markerID).inserted }) } : inRange
        let results = newestFirst.reversed().map { ($0.draw, $0.rows) }
        let allowed = try allowedMarkers(selection, results: results)
        let listed: [[String: Any]] = results.compactMap { draw, rows in
            let kept = rows.filter { allowed.contains($0.markerID) }
            guard !kept.isEmpty else { return nil }
            var object: [String: Any] = ["date": draw.draft.date.string, "time": draw.draft.time ?? NSNull(), "lab": draw.draft.lab ?? NSNull(),
                                         "context": context(draw.draft), "results": kept.compactMap { resultObject($0, draw: draw.draft) }]
            if isBaseline { object.merge(Self.baselineTags(asOf: draw.draft.date)) { _, new in new } }
            return object
        }
        guard listed.isEmpty else { return listed }
        let looked = isBaseline ? "the newest results on or before \(span.to.string)" : "the draws from \(span.from.string) to \(span.to.string)"
        return ["note": "No chosen marker in \(looked)"]
    }

    static func baselineTags(asOf date: ISODate) -> [String: Any] {
        ["as_of_date": date.string, "outside_export_window": true]
    }

    private func allowedMarkers(_ selection: AiMarkerSelection, results: [(LabDraw, [LabResult])]) throws -> Set<String> {
        let everything = Set(results.flatMap { $0.1.map(\.markerID) })
        switch selection {
        case .all: return everything
        case .handPicked(let ids): return everything.intersection(ids)
        case .outOfOptimal:
            // Newest result of each marker (draws are oldest first).
            var newest: [String: (LabResult, LabDraw)] = [:]
            for (draw, rows) in results { for row in rows { newest[row.markerID] = (row, draw) } }
            return Set(newest.compactMap { id, pair in
                guard let marker = catalogue.marker(id) else { return nil }
                let status = LabReader.read(result: pair.0, marker: marker, preferences: preferences, draw: pair.1.draft, genotypes: genotypes).markerStatus
                return status != nil && status != .optimal ? id : nil
            })
        }
    }

    private func context(_ d: LabDrawDraft) -> [String: Any] {
        func value(_ v: Any?) -> Any { v ?? NSNull() }
        return ["fasted_hours": value(d.fastedHours), "trained_hard_72h": value(d.trainedHard72h), "alcohol_last_5_days": value(d.alcohol5d),
                "biotin_stopped": value(d.biotinStopped), "iron_stopped": value(d.ironStopped), "ill_recently": value(d.illRecently),
                "poor_sleep": value(d.poorSleep), "acute_stress": value(d.acuteStress), "recent_vaccine_or_surgery": value(d.recentVaccineOrSurgery),
                "cycle_day": value(d.cycleDay), "cycle_phase": value(d.cyclePhase), "medications_noted": value(d.medsNoted), "note": value(d.note)]
    }

    private func resultObject(_ result: LabResult, draw: LabDrawDraft) -> [String: Any]? {
        guard let marker = catalogue.marker(result.markerID) else { return nil }
        let reading = LabReader.read(result: result, marker: marker, preferences: preferences, draw: draw, genotypes: genotypes)
        // The vault's standard range, kept apart from what the lab printed on this draw.
        let vaultStandard = LabReader.clinicalBounds(stratum: reading.activeStratum, result: nil, marker: marker, sex: preferences.sex)
        let optimal = reading.activeStratum.map { ($0.optimalLow, $0.optimalHigh) } ?? (reading.optimalBands.first?.low, reading.optimalBands.first?.high)
        let hasVaultStandard = vaultStandard.low != nil || vaultStandard.high != nil
        let hasPrinted = result.labLow != nil || result.labHigh != nil
        func range(_ low: Double?, _ high: Double?) -> [String: Any] {
            ["low": low.map { $0 as Any } ?? NSNull(), "high": high.map { $0 as Any } ?? NSNull()]
        }
        var row: [String: Any] = [
            "marker_id": marker.id, "name": marker.name, "value": result.defaultValue ?? result.value, "unit": result.defaultUnit ?? result.unit,
            "calculated": result.isCalculated,
            "status": reading.markerStatus?.rawValue ?? NSNull(),
            "vault_standard_range": range(vaultStandard.low, vaultStandard.high),
            "vault_optimal_range": range(optimal.0, optimal.1),
            "lab_printed_range": range(result.labLow, result.labHigh),
            "range_used_for_status": LabRatioCutoffs.hasCutoffs(markerID: marker.id) ? "owner_ratio_cutoffs"
                : (hasVaultStandard ? "vault_standard_range" : (hasPrinted ? "lab_printed_range" : "none")),
            "vault_low_high_bands": lowHighBands(reading: reading),
        ]
        if hasPrinted { row["lab_printed_unit"] = result.unit }
        if let limits = LabRatioCutoffs.limits(markerID: marker.id, sex: preferences.sex) {
            // Each zone runs up to its limit (inclusive or not as the owner wrote them); the last has no upper limit.
            row["owner_ratio_zones"] = limits.map { ["up_to": $0.upTo.isFinite ? $0.upTo as Any : NSNull(), "status": $0.status.rawValue] as [String: Any] }
        }
        if let text = result.textValue { row["text_value"] = text }
        return row
    }

    /// The bands the vault itself names low or high: the ones that make a value count as low or high even inside the standard range.
    private func lowHighBands(reading: LabReading) -> [[String: Any]] {
        func bound(_ value: Double?) -> Any { value.map { $0 as Any } ?? NSNull() }
        if let stratum = reading.activeStratum {
            return stratum.bands.filter { ["low", "critical_low", "high", "critical_high"].contains($0.tier.lowercased()) && !($0.min == nil && $0.max == nil) }
                .map { ["tier": $0.tier, "min": bound($0.min), "max": bound($0.max)] }
        }
        return reading.bands.filter { ($0.kind == "low" || $0.kind == "high") && $0.condition == nil }
            .map { ["tier": $0.kind, "min": bound($0.low), "max": bound($0.high)] }
    }

    /// Named patterns and discordances on the newest value of each marker on or before the end date. When that data is all older
    /// than the range, both carry its date and the outside-window tag; with nothing to list they say so in words.
    func findings(span: (from: ISODate, to: ISODate, label: String)) throws -> (patterns: [String: Any], discordances: [String: Any]) {
        guard let newest = try draws.latestResultsSnapshot(upTo: span.to).byMarker.values.map(\.date).max() else {
            let nothing = AiAnalysisExportService.nothingRecorded(by: span.to)
            return (nothing, nothing)
        }
        let snapshot = try LabLatestSnapshot.build(catalogue: catalogue, db: db, draws: draws, preferences: preferences, genotypes: genotypes, upTo: span.to)
        let tags = newest < span.from ? Self.baselineTags(asOf: newest) : [:]
        func section(_ lists: [String: [[String: Any]]], none: String) -> [String: Any] {
            let filled = lists.filter { !$0.value.isEmpty }
            let body: [String: Any] = filled.isEmpty ? ["note": "No \(none) in the newest results (data up to \(newest.string))"] : filled
            return body.merging(tags) { _, new in new }
        }
        return (section(["patterns": snapshot.activePatterns.map { ["name": $0.name, "draw_date": $0.drawDate.string,
                                                                    "phenotypes": $0.matchedPhenotypes.map(\.name)] },
                         "simple_patterns": snapshot.simplePatterns.map { ["name": $0.name, "markers": $0.markerIDs, "detail": $0.detail] }],
                        none: "named patterns"),
                section(["discordances": snapshot.discordances.map { ["title": $0.title, "detail": $0.detail] }], none: "discordances"))
    }
}
