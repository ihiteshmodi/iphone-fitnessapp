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
        return bands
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
