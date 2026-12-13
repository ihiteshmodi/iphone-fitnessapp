import XCTest
@testable import FitnessCore

final class DbProfilerTests: XCTestCase {
    private var profiler: DbCallProfiler!
    private var db: Database!

    override func setUpWithError() throws {
        profiler = DbCallProfiler(capacity: 5)
        db = try Database.inMemory()
        db.profiler = profiler
        try db.execute("CREATE TABLE t (id INTEGER PRIMARY KEY, name TEXT)")
        profiler.clear()
        profiler.isEnabled = true
    }

    func testAReadIsListedWithItsCallerRowsAndTime() throws {
        for n in 1...3 { try db.execute("INSERT INTO t (name) VALUES (?)", [.text("row \(n)")]) }
        profiler.clear()

        _ = try db.query("SELECT * FROM t")

        let call = try XCTUnwrap(profiler.recent().first)
        XCTAssertEqual(call.kind, .read)
        XCTAssertEqual(call.rowCount, 3)
        XCTAssertTrue(call.sql.hasPrefix("SELECT * FROM t"))
        XCTAssertTrue(call.caller.contains("DbProfilerTests"), call.caller)
        XCTAssertTrue(call.caller.contains("testAReadIsListedWithItsCallerRowsAndTime"), call.caller)
        XCTAssertGreaterThanOrEqual(call.milliseconds, 0)
        XCTAssertFalse(call.failed)
    }

    func testAWriteIsListedWithTheRowsItChanged() throws {
        try db.execute("INSERT INTO t (name) VALUES (?)", [.text("one")])

        let call = try XCTUnwrap(profiler.recent().first)
        XCTAssertEqual(call.kind, .write)
        XCTAssertEqual(call.rowCount, 1)
    }

    func testAFailedCallIsListedAsFailed() {
        XCTAssertThrowsError(try db.query("SELECT * FROM missing_table"))

        XCTAssertEqual(profiler.recent().first?.failed, true)
    }

    func testOffMeansNothingIsRecorded() throws {
        profiler.isEnabled = false

        _ = try db.query("SELECT * FROM t")

        XCTAssertTrue(profiler.recent().isEmpty)
    }

    func testOnlyTheNewestCallsAreKeptNewestFirst() throws {
        for n in 1...8 { _ = try db.query("SELECT \(n) AS n") }

        XCTAssertEqual(profiler.recent().map { $0.sql }, (4...8).reversed().map { "SELECT \($0) AS n" })
    }

    func testNothingIsActiveOnceCallsFinish() throws {
        _ = try db.query("SELECT 1")

        XCTAssertTrue(profiler.active().isEmpty)
    }

    func testAnActiveCallShowsWhileItRuns() {
        let token = profiler.begin(sql: "SELECT slow", database: "x.sqlite", caller: "Test.run()")

        XCTAssertEqual(profiler.active().map(\.sql), ["SELECT slow"])
        profiler.end(token, kind: .read, rowCount: 0, failed: false)
        XCTAssertTrue(profiler.active().isEmpty)
        XCTAssertEqual(profiler.recent().count, 1)
    }
}
