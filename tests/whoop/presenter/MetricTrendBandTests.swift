import XCTest
@testable import FitnessCore

/// Scenarios from metric-trend-bands.feature.
final class MetricTrendBandTests: XCTestCase {
    private var db: Database!
    private var store: MetricTrendBandStore { MetricTrendBandStore(db) }

    override func setUpWithError() throws { db = try Database.inMemory() }

    private func bundle(_ id: String = "tst_min", low: Double? = 6.2, high: Double? = 7.8) -> WhoopMetricTrendBundle {
        WhoopMetricTrendBundle(definition: WhoopMetricDefinition(id: id, title: id, unit: "h", category: "Sleep"),
                               points: [], median28d: low, bandLow: low, bandHigh: high)
    }

    private func band(_ id: String = "tst_min", low: Double? = 6.2, high: Double? = 7.8,
                      unit: TemperatureUnitPreference = .celsius) throws -> MetricTrendBand {
        try store.band(for: bundle(id, low: low, high: high), tempUnit: unit)
    }

    private func customSleep(_ lower: String = "5.0", _ upper: String = "8.0") throws {
        try store.setMode(.custom, metricId: "tst_min")
        try store.saveLimits(lower: lower, upper: upper, metricId: "tst_min", tempUnit: .celsius)
    }

    private func assertLines(_ band: MetricTrendBand, _ low: Double?, _ high: Double?, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(band.low ?? -1, low ?? -1, accuracy: 0.0001, file: file, line: line)
        XCTAssertEqual(band.high ?? -1, high ?? -1, accuracy: 0.0001, file: file, line: line)
    }

    func testAMetricStartsOnDefaultWithThe28DayBand() throws {
        let band = try band()

        XCTAssertEqual(band.mode, .standard)
        assertLines(band, 6.2, 7.8)
    }

    func testCustomStartsFromTheCurrentDefaultBand() throws {
        try store.setMode(.custom, metricId: "tst_min")

        let band = try band()

        XCTAssertEqual(band.mode, .custom)
        XCTAssertEqual([band.lowText, band.highText], ["6.2", "7.8"])
        assertLines(band, 6.2, 7.8)
    }

    func testSavedLimitsAreDrawnAndRememberedAcrossDefaultAndReopening() throws {
        try customSleep()
        assertLines(try band(), 5, 8)

        try store.setMode(.standard, metricId: "tst_min")
        assertLines(try band(), 6.2, 7.8)

        try store.setMode(.custom, metricId: "tst_min")
        let reopened = try MetricTrendBandStore(db).band(for: bundle(), tempUnit: .celsius)
        assertLines(reopened, 5, 8)
        XCTAssertEqual([reopened.lowText, reopened.highText], ["5", "8"])
        XCTAssertEqual(try db.query("SELECT key FROM settings WHERE key = 'app_default.trend_band.tst_min'").count, 1)
    }

    func testSavingProfileAndDefaultsKeepsTheLimits() throws {
        try customSleep()
        let defaults = AppDefaultsStore(db)

        try defaults.save(try defaults.load())

        let kept = try band()
        XCTAssertEqual(kept.mode, .custom)
        assertLines(kept, 5, 8)
    }

    func testTemperatureLimitsFollowTheUnit() throws {
        try store.setMode(.custom, metricId: "skin_temp")
        try store.saveLimits(lower: "33.0", upper: "35.0", metricId: "skin_temp", tempUnit: .celsius)

        let fahrenheit = try band("skin_temp", unit: .fahrenheit)
        assertLines(fahrenheit, 91.4, 95)
        XCTAssertEqual([fahrenheit.lowText, fahrenheit.highText], ["91.4", "95"])

        try store.saveLimits(lower: "89.6", upper: "93.2", metricId: "skin_temp_adc", tempUnit: .fahrenheit)
        assertLines(try band("skin_temp_adc"), 32, 34)
    }

    func testLimitsThatAreNotInOrderAreRefusedAndTheOldOnesKept() throws {
        try customSleep()

        for (lower, upper) in [("8.0", "8.0"), ("9.0", "8.0")] {
            XCTAssertThrowsError(try customSleep(lower, upper)) {
                XCTAssertEqual(($0 as? ValidationError)?.message, "Lower must be below upper")
            }
        }
        assertLines(try band(), 5, 8)
    }

    func testLimitsThatAreNotNumbersAreRefusedAndACommaIsADecimalPoint() throws {
        try customSleep("5,5", "8")

        for (lower, upper) in [("", "8"), ("5", "eight"), ("nan", "8")] {
            XCTAssertThrowsError(try customSleep(lower, upper)) {
                XCTAssertEqual(($0 as? ValidationError)?.message, "Enter both limits as numbers")
            }
        }
        assertLines(try band(), 5.5, 8)
    }

    func testAMetricWithoutADefaultBandOpensCustomWithEmptyFields() throws {
        try store.setMode(.custom, metricId: "hrr_bpm")

        let band = try band("hrr_bpm", low: nil, high: nil)

        XCTAssertEqual([band.lowText, band.highText], ["", ""])
        XCTAssertNil(band.low)
        XCTAssertNil(band.high)
    }

    func testChangingOneMetricLeavesTheOthersAlone() throws {
        try customSleep()

        let deep = try band("deep_min", low: 1.1, high: 1.6)

        XCTAssertEqual(deep.mode, .standard)
        assertLines(deep, 1.1, 1.6)
    }
}
