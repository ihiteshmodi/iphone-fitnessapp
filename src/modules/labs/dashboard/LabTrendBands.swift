import Foundation

/// A horizontal zone behind a marker's trend line. A nil bound runs to the edge of the chart.
public struct LabTrendBand: Equatable {
    public enum Kind: Equatable { case optimal, suboptimal, clinical }

    public let kind: Kind
    public let low: Double?
    public let high: Double?

    public init(kind: Kind, low: Double?, high: Double?) {
        self.kind = kind
        self.low = low
        self.high = high
    }
}

/// Green = optimal, amber = inside the lab range but outside optimal, red = outside the lab range (only when the lab range is known).
public enum LabTrendBands {
    public static func build(marker: LabMarker, sex: LabSex, reading: LabReading?) -> [LabTrendBand] {
        if let ratio = LabRatioCutoffs.trendBands(markerID: marker.id, sex: sex) { return ratio }
        let standard = LabReader.clinicalBounds(stratum: reading?.activeStratum, result: nil, marker: marker, sex: sex)
        let optimal = optimalBounds(marker: marker, sex: sex, stratum: reading?.activeStratum)
        guard standard.low != nil || standard.high != nil || optimal.low != nil || optimal.high != nil else { return [] }

        var bands: [LabTrendBand] = []
        func add(_ kind: LabTrendBand.Kind, _ low: Double?, _ high: Double?) {
            if let low, let high, low >= high { return }
            bands.append(LabTrendBand(kind: kind, low: low, high: high))
        }
        let hasOptimal = optimal.low != nil || optimal.high != nil
        if let low = standard.low { add(.clinical, nil, low) }
        if hasOptimal, let optimalLow = optimal.low { add(.suboptimal, standard.low, optimalLow) }
        if hasOptimal { add(.optimal, optimal.low, optimal.high) }
        if hasOptimal, let optimalHigh = optimal.high { add(.suboptimal, optimalHigh, standard.high) }
        if let high = standard.high { add(.clinical, high, nil) }
        return turningTaggedBandsGreen(bands, stratum: reading?.activeStratum)
    }

    /// Bands the vault itself tags optimal or acceptable are green even where they lie outside the optimal range; neighbouring green zones merge.
    private static func turningTaggedBandsGreen(_ bands: [LabTrendBand], stratum: LabStratum?) -> [LabTrendBand] {
        guard let stratum else { return bands }
        let tagged = stratum.bands.filter { ["optimal", "acceptable"].contains($0.tier.lowercased()) && !($0.min == nil && $0.max == nil) }
        guard !tagged.isEmpty else { return bands }
        var result: [LabTrendBand] = []
        for band in bands {
            guard band.kind == .suboptimal else { result.append(band); continue }
            // Cut the amber zone around each tagged interval.
            var pieces: [(Double?, Double?, LabTrendBand.Kind)] = [(band.low, band.high, .suboptimal)]
            for tag in tagged {
                pieces = pieces.flatMap { piece -> [(Double?, Double?, LabTrendBand.Kind)] in
                    guard piece.2 == .suboptimal else { return [piece] }
                    let lo = [piece.0, tag.min].compactMap { $0 }.max(), hi = [piece.1, tag.max].compactMap { $0 }.min()
                    if let lo, let hi, lo >= hi { return [piece] }
                    var out: [(Double?, Double?, LabTrendBand.Kind)] = []
                    if let tagMin = tag.min, piece.0 == nil || tagMin > piece.0! { out.append((piece.0, tagMin, .suboptimal)) }
                    out.append((lo, hi, .optimal))
                    if let tagMax = tag.max, piece.1 == nil || tagMax < piece.1! { out.append((tagMax, piece.1, .suboptimal)) }
                    return out
                }
            }
            result += pieces.map { LabTrendBand(kind: $0.2, low: $0.0, high: $0.1) }
        }
        var merged: [LabTrendBand] = []
        for band in result {
            if let last = merged.last, last.kind == .optimal, band.kind == .optimal, last.high == band.low {
                merged[merged.count - 1] = LabTrendBand(kind: .optimal, low: last.low, high: band.high)
            } else { merged.append(band) }
        }
        return merged
    }

    private static func optimalBounds(marker: LabMarker, sex: LabSex, stratum: LabStratum?) -> (low: Double?, high: Double?) {
        if let stratum, stratum.optimalLow != nil || stratum.optimalHigh != nil { return (stratum.optimalLow, stratum.optimalHigh) }
        let toDefault = { (bound: Double?, unit: String?) -> Double? in
            guard let bound else { return nil }
            guard let unit else { return marker.isUnitlessRatio ? bound : nil }
            return marker.toDefault(bound, unit: unit)
        }
        let bands = marker.visibleBands(for: sex).filter {
            $0.kind == "optimal" && $0.condition == nil && $0.values == nil && ($0.unit != nil || marker.isUnitlessRatio)
        }
        guard !bands.isEmpty else { return (nil, nil) }
        let low = bands.contains { $0.low == nil } ? nil : bands.compactMap { toDefault($0.low, $0.unit) }.min()
        let high = bands.contains { $0.high == nil } ? nil : bands.compactMap { toDefault($0.high, $0.unit) }.max()
        return (low, high)
    }
}
