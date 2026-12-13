import XCTest
@testable import FitnessCore

/// Scenarios from calories-weight-explorer.feature. The week is Mon 2026-11-02 ... Sun 2026-11-08.
final class CaloriesWeightExplorerTests: XCTestCase {
    private let days = (2...8).map { ISODate("2026-11-0\($0)")! }
    private let totals: [Double] = [2_000, 3_000, 2_500, 2_500, 2_500, 2_500, 2_500]
    private let weights: [ISODate: Double] = [
        ISODate("2026-11-02")!: 80.00, ISODate("2026-11-03")!: 80.40, ISODate("2026-11-04")!: 80.20, ISODate("2026-11-05")!: 80.60,
        ISODate("2026-11-06")!: 80.30, ISODate("2026-11-07")!: 80.10, ISODate("2026-11-08")!: 80.50,
    ]

    private func breakdowns(extras: [Int: Double] = [:]) -> [(ISODate, CalorieBreakdown)] {
        zip(days, totals).enumerated().map { index, pair in
            let extra = extras[index] ?? 0
            return (pair.0, CalorieBreakdown(total: pair.1, planned: pair.1 - extra, extra: extra, extraCount: extra > 0 ? 1 : 0))
        }
    }

    func testNextDayShowsTheFollowingMorningsWeightAndNothingAfterTheLastDay() {
        let chart = CaloriesWeightChart(days: breakdowns(), weights: weights, alignment: .nextDay)

        let tuesday = chart.points[1]
        XCTAssertEqual(tuesday.breakdown.total, 3_000)
        XCTAssertEqual(tuesday.weightKg, 80.20)
        XCTAssertNil(chart.points[6].weightKg)
    }

    func testSameDayShowsTheWeightOfTheSameDay() {
        let chart = CaloriesWeightChart(days: breakdowns(), weights: weights, alignment: .sameDay)

        XCTAssertEqual(chart.points[1].weightKg, 80.40)
        XCTAssertEqual(chart.points[6].weightKg, 80.50)
    }

    func testWeightIsStretchedBetweenItsOwnLowestAndHighestValueWhateverTheCalories() {
        let chart = CaloriesWeightChart(days: breakdowns(), weights: weights, alignment: .sameDay)

        XCTAssertEqual(chart.line(.weight)[0], 0)
        XCTAssertEqual(chart.line(.weight)[3], 1)
        XCTAssertEqual(try XCTUnwrap(chart.line(.weight)[6]), 5.0 / 6.0, accuracy: 0.0001)
    }

    func testALineWithNoSpreadSitsInTheMiddle() {
        let flat = Dictionary(uniqueKeysWithValues: days.map { ($0, 80.0) })
        let chart = CaloriesWeightChart(days: breakdowns(), weights: flat, alignment: .sameDay)

        XCTAssertEqual(chart.line(.weight), Array(repeating: 0.5, count: 7))
    }

    func testTotalPlannedAndExtraShareOneCalorieScale() {
        let chart = CaloriesWeightChart(days: breakdowns(extras: [1: 300]), weights: weights, alignment: .sameDay)

        // Scale runs from the lowest of all three lines (0 extra) to the highest (3,000 total).
        XCTAssertEqual(try XCTUnwrap(chart.line(.extra)[1]), 0.1, accuracy: 0.0001)
        XCTAssertEqual(chart.line(.total)[1], 1)
        XCTAssertEqual(try XCTUnwrap(chart.line(.total)[0]), 2_000.0 / 3_000.0, accuracy: 0.0001)
        XCTAssertEqual(chart.line(.extra)[0], 0)
    }

    func testExtraOnlyScalesTheExtraLineOnItsOwnAndMarksDaysWithExtraFood() {
        let chart = CaloriesWeightChart(days: breakdowns(extras: [1: 300, 3: 100]), weights: weights, alignment: .sameDay, lines: [.extra, .weight])

        XCTAssertEqual(chart.line(.extra)[1], 1)
        XCTAssertEqual(try XCTUnwrap(chart.line(.extra)[3]), 1.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(chart.points.filter(\.hasExtras).map(\.date), [days[1], days[3]])
        XCTAssertEqual(chart.visibleLines, [.extra, .weight])
    }

    func testOnlyTheLinesSwitchedOnAreDrawnAndTheCalorieScaleFollowsThem() {
        let chart = CaloriesWeightChart(days: breakdowns(extras: [1: 300]), weights: weights, alignment: .sameDay, lines: [.total, .weight])

        XCTAssertEqual(chart.visibleLines, [.total, .weight])
        // Without Extra on, the calorie scale runs from the lowest to the highest Total.
        XCTAssertEqual(chart.line(.total)[0], 0)
        XCTAssertEqual(chart.line(.total)[1], 1)
    }

    func testAllFourLinesAreOnByDefaultInDrawingOrder() {
        let chart = CaloriesWeightChart(days: breakdowns(), weights: weights, alignment: .sameDay)

        XCTAssertEqual(chart.visibleLines, [.total, .planned, .extra, .weight])
    }
}

final class CalorieBreakdownTests: XCTestCase {
    func testABaselineDayWithAnExtraSplitsIntoPlannedAndExtra() throws {
        let db = try Database.inMemory()
        let service = CalorieService(db)
        try service.setDefault(calories: 2_500, from: date("2026-11-01"))
        let biscuit = try FoodLibrary(db).add(FoodDraft(name: "Biscuit", unit: "unit", baseQuantity: 1, carbs: 75))
        try DietDayService(db).addExtra(foodID: biscuit, .amount(1), on: date("2026-11-03"))

        let withExtra = try XCTUnwrap(try service.breakdown(on: date("2026-11-03")))
        let plain = try XCTUnwrap(try service.breakdown(on: date("2026-11-04")))

        XCTAssertEqual(withExtra.planned, 2_500)
        XCTAssertEqual(try XCTUnwrap(withExtra.extra), 300, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(withExtra.total), 2_800, accuracy: 0.5)
        XCTAssertEqual(withExtra.extraCount, 1)
        XCTAssertEqual(plain, CalorieBreakdown(total: 2_500, planned: 2_500, extra: 0, extraCount: 0))
    }

    func testATypedDayIsAllTotalAndADayWithNothingKnownIsNil() throws {
        let db = try Database.inMemory()
        let service = CalorieService(db)
        try service.saveCalories(on: date("2026-11-03"), calories: 2_900)

        let typed = try XCTUnwrap(try service.breakdown(on: date("2026-11-03")))

        XCTAssertEqual(typed.total, 2_900)
        XCTAssertNil(typed.planned)
        XCTAssertNil(try service.breakdown(on: date("2026-10-01")))
    }
}
