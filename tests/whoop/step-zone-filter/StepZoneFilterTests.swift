import XCTest
@testable import FitnessCore

final class StepZoneFilterTests: XCTestCase {
    private let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 115, 135, 155, 175], maxHrBpm: 190)

    private func store() throws -> WhoopStore {
        let store = try WhoopStore.inMemory()
        let rows: [(Int64, Int, Int, Int, Int)] = [(1000, 1, 70, 100, 1), (1005, 2, 72, 110, 1), (1010, 3, 118, 130, 1), (1020, 4, 165, 160, 2)]
        for (ts, counter, hr, steps, cls) in rows {
            try store.db.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr, step_count, activity_class) VALUES ('', ?, ?, ?, ?, ?, ?)",
                                 [.int(ts * 1000), .int(ts), .int(Int64(counter)), .int(Int64(hr)), .int(Int64(steps)), .int(Int64(cls))])
        }
        return store
    }

    private func steps(_ selected: Set<Int>) throws -> Int {
        try WhoopStepsEngine.stepsForDay(whoopDb: try store().db, startSec: 990, endSec: 1030, zones: zones, selectedZones: selected)
    }

    func testAllZonesCountUntilTheOwnerChooses() throws {
        XCTAssertEqual(try steps(Set(0...5)), 60)
    }

    func testOnlyTheChosenZonesCount() throws {
        XCTAssertEqual(try steps([1, 2]), 20)
        XCTAssertEqual(try steps(Set(1...5)), 50)
        XCTAssertEqual(try steps([0]), 10)
    }

    func testTheChoiceIsRememberedAndNeverEmptyOrOutOfRange() throws {
        let defaults = AppDefaultsStore(try Database.inMemory())
        XCTAssertEqual(try defaults.load().stepZones, Set(0...5))

        try defaults.setStepZones([1, 2])
        XCTAssertEqual(try defaults.load().stepZones, [1, 2])
        XCTAssertThrowsError(try defaults.setStepZones([]))
        XCTAssertThrowsError(try defaults.setStepZones([6]))
        XCTAssertEqual(try defaults.load().stepZones, [1, 2])
    }
}
