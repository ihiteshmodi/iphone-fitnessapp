import XCTest
@testable import FitnessCore

/// Scenarios from heart-rate-explorer.feature. Times are UTC so the days are fixed: today is 2026-11-26.
final class HeartRateExplorerTests: XCTestCase {
    private var store: WhoopStore!
    private var calendar = Calendar(identifier: .gregorian)
    private let dayA = ISODate("2026-11-24")!
    private let dayB = ISODate("2026-11-25")!
    private let today = ISODate("2026-11-26")!

    override func setUpWithError() throws {
        calendar.timeZone = TimeZone(identifier: "UTC")!
        store = try WhoopStore.inMemory()
        try seed(dayA, fromHour: 0, seconds: 3_600, bpm: 60)
        try seed(dayB, fromHour: 1, seconds: 3_600, bpm: 80)
        try seed(today, fromHour: 0, seconds: 1_800, bpm: 100)
    }

    private func dayStart(_ day: ISODate) -> Int64 { WhoopSubstrateGates.calendarDayBounds(for: day, calendar: calendar)!.dayStartSec }

    private func seed(_ day: ISODate, fromHour: Int, seconds: Int, bpm: Int) throws {
        let start = dayStart(day) + Int64(fromHour * 3_600)
        for s in 0..<seconds {
            let ts = start + Int64(s)
            try store.db.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, ?)",
                                 [.int(ts * 1000), .int(ts), .int(ts), .int(Int64(bpm))])
        }
    }

    private func series(_ range: HeartRateRange, _ bin: HeartRateBin, focusDay: ISODate? = nil) throws -> HeartRateExplorerSeries {
        try HeartRateExplorer.series(whoopDb: store.db, range: range, bin: bin, focusDay: focusDay, today: today,
                                     nowSec: dayStart(today) + 2_700, calendar: calendar)
    }

    func testTodayInFifteenMinuteBinsAveragesEachBinAndLabelsTheAverageLine() throws {
        let result = try series(.today, .fifteenMinutes)

        XCTAssertEqual(result.bins.map(\.avgBpm), [100, 100])
        XCTAssertEqual(result.bins.map(\.startSec), [dayStart(today), dayStart(today) + 900])
        XCTAssertEqual(try XCTUnwrap(result.averageBpm), 100, accuracy: 0.01)
        XCTAssertEqual(result.averageLabel, "Today's Average")
    }

    func testSevenDaysInHourBinsUsesTheBaselineLabelAndTheMeanOfEverySample() throws {
        let result = try series(.sevenDays, .oneHour)

        XCTAssertEqual(result.bins.map(\.avgBpm), [60, 80, 100])
        XCTAssertEqual(try XCTUnwrap(result.averageBpm), 76, accuracy: 0.01)
        XCTAssertEqual(result.averageLabel, "7-Day Baseline")
        XCTAssertEqual(try series(.thirtyDays, .oneHour).averageLabel, "30-Day Baseline")
    }

    func testThePersonalNormalBandIsMeanPlusOrMinusOneStandardDeviationOfThirtyDayFifteenMinuteBins() throws {
        let result = try series(.today, .oneHour)

        XCTAssertEqual(try XCTUnwrap(result.normalLow), 76 - 14.967, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(result.normalHigh), 76 + 14.967, accuracy: 0.01)
    }

    func testOneMinuteAndFiveMinuteBinsAreOnlyOfferedForASingleDay() throws {
        XCTAssertEqual(HeartRateExplorer.allowedBins(range: .sevenDays, zoomedToDay: false), [.fifteenMinutes, .thirtyMinutes, .oneHour])
        XCTAssertEqual(HeartRateExplorer.allowedBins(range: .thirtyDays, zoomedToDay: false), [.fifteenMinutes, .thirtyMinutes, .oneHour])
        XCTAssertEqual(HeartRateExplorer.allowedBins(range: .today, zoomedToDay: false), HeartRateBin.allCases)
        XCTAssertEqual(HeartRateExplorer.allowedBins(range: .sevenDays, zoomedToDay: true), HeartRateBin.allCases)
    }

    func testZoomingToADayShowsThatDayInOneMinuteBins() throws {
        let result = try series(.sevenDays, .oneMinute, focusDay: dayB)

        XCTAssertEqual(result.bins.count, 60)
        XCTAssertTrue(result.bins.allSatisfy { $0.avgBpm == 80 })
        XCTAssertEqual(result.averageLabel, "Day Average")
    }

    func testHourBinsStartOnTheLocalHourInAHalfHourTimeZone() throws {
        var india = calendar
        india.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let start = WhoopSubstrateGates.calendarDayBounds(for: today, calendar: india)!.dayStartSec
        let db = try WhoopStore.inMemory().db
        for s in 0..<3_600 {
            let ts = start + 3_600 + Int64(s)
            try db.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, 90)", [.int(ts * 1000), .int(ts), .int(ts)])
        }

        let result = try HeartRateExplorer.series(whoopDb: db, range: .today, bin: .oneHour, focusDay: nil, today: today, nowSec: start + 9_000, calendar: india)

        XCTAssertEqual(result.bins.map(\.startSec), [start + 3_600])
    }

    func testNoDataGivesNoBinsAndNoBand() throws {
        let empty = try HeartRateExplorer.series(whoopDb: try WhoopStore.inMemory().db, range: .sevenDays, bin: .oneHour, focusDay: nil, today: today,
                                                 nowSec: dayStart(today) + 2_700, calendar: calendar)

        XCTAssertTrue(empty.bins.isEmpty)
        XCTAssertNil(empty.averageBpm)
        XCTAssertNil(empty.normalLow)
    }
}
