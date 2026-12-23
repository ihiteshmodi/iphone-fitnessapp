import Foundation

/// The two lines the Metric Explorer daily trend draws: the 28-day personal band, or the owner's own limits.
public struct MetricTrendBand: Equatable, Sendable {
    public enum Mode: String, CaseIterable, Sendable {
        case standard = "default"
        case custom

        public var title: String { self == .standard ? "Default" : "Custom" }
    }

    public let mode: Mode
    /// In the unit shown on the chart; nil when there is nothing to draw.
    public let low: Double?
    public let high: Double?

    public var lowText: String { low.map(LabInsightsRule.number) ?? "" }
    public var highText: String { high.map(LabInsightsRule.number) ?? "" }
}

/// Remembers each metric's Default | Custom choice and limits. Temperature limits are stored in °C.
public struct MetricTrendBandStore {
    /// Profile & Defaults rewrites the other `app_default.` keys on save and must leave these alone.
    static let keyPrefix = "app_default.trend_band."
    private static let temperatureMetrics: Set<String> = ["skin_temp", "skin_temp_adc"]
    private let db: Database

    public init(_ db: Database) { self.db = db }

    public func band(for trend: WhoopMetricTrendBundle, tempUnit: TemperatureUnitPreference) throws -> MetricTrendBand {
        let id = trend.definition.id
        let choice = try load(id)
        // Until limits are saved, Custom shows the current 28-day band as its starting point.
        guard choice.mode == .custom, let limits = choice.limits else {
            return MetricTrendBand(mode: choice.mode, low: trend.bandLow, high: trend.bandHigh)
        }
        func shown(_ value: Double) -> Double { Self.temperatureMetrics.contains(id) ? tempUnit.convert(celsius: value) : value }
        return MetricTrendBand(mode: .custom, low: shown(limits.low), high: shown(limits.high))
    }

    public func setMode(_ mode: MetricTrendBand.Mode, metricId: String) throws {
        try store(mode, limits: try load(metricId).limits, metricId: metricId)
    }

    /// Saves limits typed in the unit shown. A refused entry leaves the earlier limits in place.
    public func saveLimits(lower: String, upper: String, metricId: String, tempUnit: TemperatureUnitPreference) throws {
        func number(_ text: String) -> Double? {
            Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
                .flatMap { $0.isFinite ? $0 : nil }
        }
        guard let low = number(lower), let high = number(upper) else { throw ValidationError("Enter both limits as numbers") }
        guard low < high else { throw ValidationError("Lower must be below upper") }
        func stored(_ value: Double) -> Double { Self.temperatureMetrics.contains(metricId) ? tempUnit.celsius(from: value) : value }
        try store(.custom, limits: (stored(low), stored(high)), metricId: metricId)
    }

    private func load(_ metricId: String) throws -> (mode: MetricTrendBand.Mode, limits: (low: Double, high: Double)?) {
        let value = try db.query("SELECT value FROM settings WHERE key = ?", [.text(Self.keyPrefix + metricId)]).first?.text("value") ?? ""
        let parts = value.split(separator: ";").map(String.init)
        let mode = parts.first.flatMap(MetricTrendBand.Mode.init(rawValue:)) ?? .standard
        guard parts.count == 3, let low = Double(parts[1]), let high = Double(parts[2]) else { return (mode, nil) }
        return (mode, (low, high))
    }

    private func store(_ mode: MetricTrendBand.Mode, limits: (low: Double, high: Double)?, metricId: String) throws {
        let value = ([mode.rawValue] + (limits.map { [String($0.low), String($0.high)] } ?? [])).joined(separator: ";")
        try db.execute("INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                       [.text(Self.keyPrefix + metricId), .text(value)])
    }
}
