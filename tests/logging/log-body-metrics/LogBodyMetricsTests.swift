import XCTest
@testable import FitnessCore

final class LogBodyMetricsTests: XCTestCase {
    private var db: Database!
    private var log: LogBodyMetrics!

    override func setUpWithError() throws {
        db = try Database.inMemory()
        log = LogBodyMetrics(db)
    }

    func testLogsBodyWeightAndTheCalorieTargetSeesIt() throws {
        try log.logWeight(kg: 64.0, on: "2026-10-14")
        try log.logWeight(kg: 63.9, on: "2026-10-23")

        let stored = try XCTUnwrap(try log.recentWeights().first)
        XCTAssertEqual(stored.kg, 63.9)
        XCTAssertEqual(stored.date, date("2026-10-23"))
        let averages = try CalorieService(db).weeklyAverages()
        XCTAssertEqual(averages.latestWeighIn, date("2026-10-23"))
        XCTAssertEqual(averages.currentAverageKg, 63.9, accuracy: 1e-9)
    }

    func testLogsAMeasurementForABodySite() throws {
        try MeasurementService(db).logReading(site: "Waist", inches: 30.2, on: "2026-10-23")

        let detail = try MeasurementService(db).detail(site: "Waist")
        XCTAssertEqual(detail.current, 30.2)
        XCTAssertEqual(detail.history.map(\.date), [date("2026-10-23")])
    }

    func testSettingATargetMeasuresProgressAgainstIt() throws {
        let measurements = MeasurementService(db)
        try measurements.logReading(site: "Left Calf", inches: 14.0, on: "2026-10-23")

        try measurements.setTarget(site: "Left Calf", inches: 15.31)

        XCTAssertEqual(try measurements.detail(site: "Left Calf").target, 15.31)
        XCTAssertEqual(try measurements.progress().first?.target, 15.31)
    }

    func testRejectsInvalidEntries() throws {
        XCTAssertThrowsError(try log.logWeight(kg: 0, on: "2026-10-23")) { error in
            XCTAssertEqual(error as? ValidationError, ValidationError("Body weight must be above 0"))
        }
        XCTAssertThrowsError(try MeasurementService(db).logReading(site: "Waist", inches: -1, on: "2026-10-23")) { error in
            XCTAssertEqual(error as? ValidationError, ValidationError("Measurement must be above 0"))
        }
        XCTAssertThrowsError(try log.logWeight(kg: 63.9, on: "2027-02-30")) { error in
            XCTAssertEqual(error as? ValidationError, ValidationError("Date is not valid"))
        }
        XCTAssertEqual(try db.query("SELECT COUNT(*) AS n FROM body_weights").first?.int("n"), 0)
        XCTAssertEqual(try db.query("SELECT COUNT(*) AS n FROM body_measurements").first?.int("n"), 0)
    }

    func testRecentWeightsAreNewestFirstAndLimited() throws {
        try log.logWeight(kg: 64.0, on: "2026-10-21")
        try log.logWeight(kg: 63.8, on: "2026-10-23")
        try log.logWeight(kg: 63.9, on: "2026-10-22")

        XCTAssertEqual(try log.recentWeights(limit: 2).map(\.kg), [63.8, 63.9])
    }

    func testUpdatingAMissingEntryIsRejected() throws {
        XCTAssertThrowsError(try log.updateWeight(id: 42, kg: 70)) { error in
            XCTAssertEqual(error as? ValidationError, ValidationError("Entry not found"))
        }
    }

    func testBodyWeightChartScaleBuildsMonthAwareDateLabelsAndPaddedKgTicksIncludingFlatWeights() throws {
        try log.logWeight(kg: 75.8, on: "2026-10-30")
        try log.logWeight(kg: 75.2, on: "2026-11-05")
        try log.logWeight(kg: 74.6, on: "2026-11-12")

        let entries = try log.recentWeights(limit: 14)
        let scale = BodyWeightChartScale.build(entriesNewestFirst: entries)

        XCTAssertEqual(scale.points.map(\.dateLabel), ["30 Oct", "5 Nov", "12 Nov"])
        XCTAssertEqual(scale.startDateLabel, "30 Oct")
        XCTAssertEqual(scale.endDateLabel, "12 Nov")
        XCTAssertEqual(scale.yTicks.count, 3)
        XCTAssertLessThan(scale.yDomain.lowerBound, 74.6)
        XCTAssertGreaterThan(scale.yDomain.upperBound, 75.8)
        XCTAssertTrue(scale.yTicks.allSatisfy { $0.label.hasSuffix(" kg") })

        // Flat weigh-in series should never collapse into a zero-height domain
        let flat = [
            BodyWeightEntry(id: 2, date: date("2026-11-12"), kg: 75.0),
            BodyWeightEntry(id: 1, date: date("2026-11-10"), kg: 75.0),
        ]
        let flatScale = BodyWeightChartScale.build(entriesNewestFirst: flat)
        XCTAssertEqual(flatScale.yDomain.lowerBound, 74.5, accuracy: 0.01)
        XCTAssertEqual(flatScale.yDomain.upperBound, 75.5, accuracy: 0.01)
        XCTAssertEqual(flatScale.yTicks.map(\.label), ["74.5 kg", "75.0 kg", "75.5 kg"])
    }

    func testTheScrubberReadoutShowsTheExactTwoDecimalWeight() {
        let entries = [BodyWeightEntry(id: 3, date: date("2026-11-12"), kg: 66.0), BodyWeightEntry(id: 2, date: date("2026-11-10"), kg: 65.75),
                       BodyWeightEntry(id: 1, date: date("2026-11-08"), kg: 65.8)]

        XCTAssertEqual(BodyWeightChartScale.build(entriesNewestFirst: entries).points.map(\.readout), ["65.80 kg", "65.75 kg", "66.00 kg"])
    }
}

final class MorningWeightTests: XCTestCase {
    func testTheEarliestWeighInOfADayIsItsMorningWeightWithinTheRange() throws {
        let db = try Database.inMemory()
        let log = LogBodyMetrics(db)
        try log.logWeight(kg: 80.1, on: date("2026-11-02"))
        try log.logWeight(kg: 79.4, on: date("2026-11-02"))
        try log.logWeight(kg: 80.6, on: date("2026-11-03"))
        try log.logWeight(kg: 81.0, on: date("2026-11-09"))

        let morning = try log.morningWeights(from: date("2026-11-02"), to: date("2026-11-08"))

        XCTAssertEqual(morning, [date("2026-11-02"): 80.1, date("2026-11-03"): 80.6])
    }
}
