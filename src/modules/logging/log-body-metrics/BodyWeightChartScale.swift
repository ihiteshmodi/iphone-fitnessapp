import Foundation

public struct BodyWeightChartPoint: Equatable, Sendable {
    public let date: ISODate
    public let dateLabel: String
    public let kg: Double
    /// The exact weight for the scrubber readout, two decimals ("65.75 kg").
    public var readout: String { String(format: "%.2f kg", kg) }
}

public struct BodyWeightAxisTick: Equatable, Sendable {
    public let value: Double
    public let label: String
}

public struct BodyWeightChartScale: Equatable, Sendable {
    public let points: [BodyWeightChartPoint]
    public let startDateLabel: String?
    public let endDateLabel: String?
    public let yDomain: ClosedRange<Double>
    public let yTicks: [BodyWeightAxisTick]

    private static let monthShortNames = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ]

    public static func shortDateLabel(_ day: ISODate) -> String {
        let parts = day.string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]) else { return day.string }
        return "\(parts[2]) \(monthShortNames[parts[1] - 1])"
    }

    public static func build(entriesNewestFirst: [BodyWeightEntry]) -> BodyWeightChartScale {
        let chronological = entriesNewestFirst.reversed().map {
            BodyWeightChartPoint(date: $0.date, dateLabel: shortDateLabel($0.date), kg: $0.kg)
        }
        guard let low = chronological.map(\.kg).min(),
              let high = chronological.map(\.kg).max() else {
            return BodyWeightChartScale(
                points: [],
                startDateLabel: nil,
                endDateLabel: nil,
                yDomain: 60.0...80.0,
                yTicks: []
            )
        }

        let span = high - low
        let pad = span < 0.001 ? 0.5 : max(span * 0.15, 0.3)
        let lower = pyRound(low - pad, 1)
        let upper = pyRound(high + pad, 1)
        let safeUpper = upper > lower ? upper : lower + 1.0
        let mid = pyRound((lower + safeUpper) / 2.0, 1)

        let tickValues = [lower, mid, safeUpper]
        let ticks = tickValues.map { v in
            BodyWeightAxisTick(value: v, label: String(format: "%.1f kg", v))
        }

        return BodyWeightChartScale(
            points: chronological,
            startDateLabel: chronological.first?.dateLabel,
            endDateLabel: chronological.last?.dateLabel,
            yDomain: lower...safeUpper,
            yTicks: ticks
        )
    }
}
