import Foundation

/// Cutoffs the owner set for every computed ratio, so a ratio never reads "lab range unknown". These are the owner's numbers, not the vault's.
/// Each zone list runs from the lowest values upward; a value belongs to the first zone whose upper limit it does not pass.
public enum LabRatioCutoffs {
    private struct Zone {
        let upTo: Double
        let inclusive: Bool
        let status: MarkerStatus
    }

    private struct Cutoffs {
        let zones: [Zone]
        /// What lies above the last limit.
        let above: MarkerStatus
        /// Multiplies the stored value before comparing (Free T3:rT3 is stored times 100).
        let scale: Double
    }

    private static func zones(_ list: [(Double, Bool, MarkerStatus)], above: MarkerStatus, scale: Double = 1) -> Cutoffs {
        Cutoffs(zones: list.map { Zone(upTo: $0.0, inclusive: $0.1, status: $0.2) }, above: above, scale: scale)
    }

    private static func cutoffs(markerID: String, sex: LabSex) -> Cutoffs? {
        switch markerID {
        case "homa-ir": return zones([(1.0, false, .optimal), (2.5, true, .suboptimalHigh)], above: .clinicallyHigh)
        case "tg-hdl": return zones([(1.5, false, .optimal), (3.0, true, .suboptimalHigh)], above: .clinicallyHigh)
        // The owner's 0.15 and 0.20, on the app's times-100 scale.
        case "ft3-rt3": return zones([(15, false, .clinicallyLow), (20, true, .suboptimalLow)], above: .optimal)
        case "nlr": return zones([(1.0, false, .suboptimalLow), (2.0, true, .optimal), (3.0, true, .suboptimalHigh)], above: .clinicallyHigh)
        case "mlr": return zones([(0.1, false, .suboptimalLow), (0.3, true, .optimal), (0.4, true, .suboptimalHigh)], above: .clinicallyHigh)
        case "tsat": return zones([(20, false, .clinicallyLow), (25, false, .suboptimalLow), (35, true, .optimal), (45, true, .suboptimalHigh)], above: .clinicallyHigh)
        case "bun-creatinine": return zones([(10, false, .suboptimalLow), (20, true, .optimal), (25, true, .suboptimalHigh)], above: .clinicallyHigh)
        // The owner gave no limit below 0.7: it reads suboptimal, never clinical.
        case "ast-alt": return zones([(0.7, false, .suboptimalLow), (1.0, true, .optimal), (2.0, true, .suboptimalHigh)], above: .clinicallyHigh)
        case "corrected-calcium": return zones([(8.5, false, .clinicallyLow), (9.0, false, .suboptimalLow), (10.0, true, .optimal), (10.5, true, .suboptimalHigh)], above: .clinicallyHigh)
        case "t-e2": return zones([(12, false, .clinicallyLow), (20, false, .suboptimalLow), (30, true, .optimal), (45, true, .suboptimalHigh)], above: .clinicallyHigh)
        // No clinical high was given: above 0.45 is suboptimal.
        case "quicki": return zones([(0.30, false, .clinicallyLow), (0.34, false, .suboptimalLow), (0.45, true, .optimal)], above: .suboptimalHigh)
        case "free-androgen-index":
            if sex == .female { return zones([(0.5, false, .suboptimalLow), (5.0, true, .optimal), (8.0, true, .suboptimalHigh)], above: .clinicallyHigh) }
            return zones([(25, false, .clinicallyLow), (35, false, .suboptimalLow), (90, true, .optimal), (120, true, .suboptimalHigh)], above: .clinicallyHigh)
        case "lh-fsh": return zones([(0.3, false, .clinicallyLow), (0.5, false, .suboptimalLow), (2.0, true, .optimal), (2.5, true, .suboptimalHigh)], above: .clinicallyHigh)
        case "sodium-potassium": return zones([(25, false, .clinicallyLow), (28, false, .suboptimalLow), (33, true, .optimal), (38, true, .suboptimalHigh)], above: .clinicallyHigh)
        default: return nil
        }
    }

    /// nil when the owner set no cutoffs for this marker.
    public static func status(markerID: String, value: Double, sex: LabSex) -> MarkerStatus? {
        guard let cutoffs = cutoffs(markerID: markerID, sex: sex) else { return nil }
        let scaled = value * cutoffs.scale
        for zone in cutoffs.zones where zone.inclusive ? scaled <= zone.upTo : scaled < zone.upTo { return zone.status }
        return cutoffs.above
    }

    public static func hasCutoffs(markerID: String) -> Bool { cutoffs(markerID: markerID, sex: .male) != nil }

    /// The zones as limits in the stored unit, for display and export.
    public static func limits(markerID: String, sex: LabSex) -> [(upTo: Double, status: MarkerStatus)]? {
        cutoffs(markerID: markerID, sex: sex).map { cutoffs in cutoffs.zones.map { ($0.upTo / cutoffs.scale, $0.status) } + [(.infinity, cutoffs.above)] }
    }

    /// Background zones for a ratio's trend chart: green optimal, amber suboptimal, red clinical.
    public static func trendBands(markerID: String, sex: LabSex) -> [LabTrendBand]? {
        guard let cutoffs = cutoffs(markerID: markerID, sex: sex) else { return nil }
        func kind(_ status: MarkerStatus) -> LabTrendBand.Kind { status == .optimal ? .optimal : (status.isClinical ? .clinical : .suboptimal) }
        var bands: [LabTrendBand] = []
        var low: Double?
        for zone in cutoffs.zones {
            let high = zone.upTo / cutoffs.scale
            bands.append(LabTrendBand(kind: kind(zone.status), low: low, high: high))
            low = high
        }
        bands.append(LabTrendBand(kind: kind(cutoffs.above), low: low, high: nil))
        return bands
    }
}
