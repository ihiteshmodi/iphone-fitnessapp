import Darwin
import XCTest
@testable import FitnessCore

final class WhoopBackupTests: XCTestCase {
    private var dir: URL!
    private let today = ISODate("2026-12-19")!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("whoop-backup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    // MARK: Fixtures

    /// A small WHOOP database on disk holding a little of everything the backup must keep.
    private func makeSource(named name: String = "source") throws -> URL {
        let url = dir.appendingPathComponent("\(name).sqlite")
        let store = try WhoopStore(try Database(path: url.path))
        try store.db.transaction {
            for i in 0..<3_000 {
                try store.db.execute("INSERT INTO decoded_onehz (ts_ms, rec_ts, counter, hr) VALUES (?, ?, ?, ?)",
                                     [.int(Int64(1_795_000_000_000 + i * 1000)), .int(Int64(1_795_000_000 + i)), .int(Int64(i)), .int(Int64(60 + i % 40))])
            }
            for i in 0..<500 {
                try store.db.execute("INSERT INTO decoded_rr (device_id, ts_ms, rec_ts, beat_index, rr_ms) VALUES ('d', ?, ?, 0, ?)",
                                     [.int(Int64(1_795_000_000_000 + i * 1000)), .int(Int64(1_795_000_000 + i)), .int(Int64(800 + i % 50))])
            }
            for i in 0..<200 {
                try store.db.execute("INSERT INTO samples (device_id, ts, counter, hr, hex) VALUES ('', ?, ?, 61, ?)",
                                     [.int(Int64(1_795_000_000 + i)), .int(Int64(i)), .text(String(repeating: "ab", count: 300))])
            }
            for i in 0..<20 {
                try store.db.execute("INSERT INTO events (device_id, hex, event_id, ts, captured_at) VALUES ('', ?, 7, ?, 1795000000)", [.text("0\(i)ff"), .int(Int64(1_795_000_000 + i))])
            }
            try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES ('2026-11-26', 'readiness', 51.35)")
            try store.db.execute("INSERT INTO sync_cursor (name, value, updated_at) VALUES ('strap_trim', '1122334455667788', 1795000000)")
        }
        return url
    }

    private func tableNames(_ db: Database) throws -> [String] {
        try db.query("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name").map { $0.text("name") }
    }

    private func count(_ db: Database, _ table: String) throws -> Int {
        try db.query("SELECT COUNT(*) AS c FROM \"\(table)\"").first?.int("c") ?? 0
    }

    /// Every table of `a` holds exactly the rows of the same table in `b` (no row only on one side), except the `except` tables.
    private func assertSameRows(_ a: URL, _ b: URL, except: Set<String> = [], file: StaticString = #filePath, line: UInt = #line) throws {
        let db = try Database(path: a.path)
        try db.execute("ATTACH DATABASE ? AS other", [.text(b.path)])
        for table in try tableNames(db) where !except.contains(table) {
            let onlyHere = try db.query("SELECT COUNT(*) AS c FROM (SELECT * FROM main.\"\(table)\" EXCEPT SELECT * FROM other.\"\(table)\")").first?.int("c")
            let onlyThere = try db.query("SELECT COUNT(*) AS c FROM (SELECT * FROM other.\"\(table)\" EXCEPT SELECT * FROM main.\"\(table)\")").first?.int("c")
            XCTAssertEqual(onlyHere, 0, "\(table): rows only in the first", file: file, line: line)
            XCTAssertEqual(onlyThere, 0, "\(table): rows only in the second", file: file, line: line)
            let n1 = try count(db, table)
            let n2 = try db.query("SELECT COUNT(*) AS c FROM other.\"\(table)\"").first?.int("c")
            XCTAssertEqual(n1, n2, "\(table): row count", file: file, line: line)
        }
    }

    private func freshLocation(_ name: String) throws -> AppDatabaseLocation {
        let folder = dir.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return AppDatabaseLocation(directory: folder)
    }

    private func exportBackup(_ variant: WhoopBackupVariant, from source: URL, progress: @escaping (WhoopBackupProgress) -> Void = { _ in }) throws -> URL {
        let out = dir.appendingPathComponent("out-\(UUID().uuidString)", isDirectory: true)
        return try WhoopBackupExporter().export(sourcePath: source.path, variant: variant, today: today, to: out, progress: progress)
    }

    private func unpack(_ gz: URL) throws -> URL {
        let plain = dir.appendingPathComponent("unpacked-\(UUID().uuidString).sqlite")
        try GzipFile.decompress(from: gz, to: plain)
        return plain
    }

    // MARK: Export

    func testFullBackupIsNamedByDateAndUnpacksToTheSameRowsInEveryTable() throws {
        let source = try makeSource()

        let gz = try exportBackup(.full, from: source)

        XCTAssertEqual(gz.lastPathComponent, "whoop-2026-12-19.sqlite.gz")
        XCTAssertTrue(GzipFile.hasGzipHeader(gz))
        try assertSameRows(source, try unpack(gz))
    }

    func testSlimBackupEmptiesOnlyRawFramesSamplesAndEvents() throws {
        let source = try makeSource()

        let gz = try exportBackup(.slim, from: source)
        let unpacked = try unpack(gz)

        XCTAssertEqual(gz.lastPathComponent, "whoop-2026-12-19-slim.sqlite.gz")
        let db = try Database(path: unpacked.path)
        for emptied in ["raw_archive_frames", "samples", "events"] { XCTAssertEqual(try count(db, emptied), 0, emptied) }
        XCTAssertEqual(try count(db, "decoded_onehz"), 3_000)
        XCTAssertEqual(try count(db, "decoded_rr"), 500)
        try assertSameRows(source, unpacked, except: ["raw_archive_frames", "samples", "events"])
    }

    func testTheLiveDatabaseIsNotChangedByAnExport() throws {
        let source = try makeSource()
        let before = try Data(contentsOf: source)

        _ = try exportBackup(.slim, from: source)

        XCTAssertEqual(try Data(contentsOf: source), before)
    }

    func testProgressGoesPreparingThenRisingPercentToHundredThenChecking() throws {
        let source = try makeSource()
        var seen: [WhoopBackupProgress] = []

        _ = try exportBackup(.full, from: source) { seen.append($0) }

        XCTAssertEqual(seen.first, .preparing)
        XCTAssertEqual(seen.last, .checking)
        let percents: [Int] = seen.compactMap { if case .compressing(let p) = $0 { return p } else { return nil } }
        XCTAssertEqual(percents, percents.sorted())
        XCTAssertEqual(percents.last, 100)
        XCTAssertEqual(seen.filter { $0 == .checking }.count, 1)
        XCTAssertEqual(seen.filter { $0 == .preparing }.count, 1)
    }

    func testTheStatusLinesNameEachPhase() {
        XCTAssertEqual(WhoopBackupProgress.preparing.statusText(elapsedSeconds: 12), "Preparing a safe copy… 12 s")
        XCTAssertEqual(WhoopBackupProgress.compressing(percent: 42).statusText(), "Compressing 42%")
        XCTAssertEqual(WhoopBackupProgress.compressing(percent: 140).statusText(), "Compressing 100%")
        XCTAssertEqual(WhoopBackupProgress.checking.statusText(), "Checking the file…")
    }

    func testABackupThatDoesNotUnpackCleanlyIsNeverReturnedAndLeavesNothingBehind() throws {
        let source = try makeSource()
        let out = dir.appendingPathComponent("damaged-out", isDirectory: true)
        var exporter = WhoopBackupExporter()
        exporter.beforeSelfCheck = { gz in
            var bytes = try Data(contentsOf: gz)
            bytes[bytes.count / 2] ^= 0xFF
            try bytes.write(to: gz)
        }

        XCTAssertThrowsError(try exporter.export(sourcePath: source.path, variant: .full, today: today, to: out, progress: { _ in }))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: out.path), [])
    }

    func testABackupWithADifferentRowCountIsRefusedByTheSelfCheck() throws {
        let source = try makeSource()
        let other = try makeSource(named: "other")
        try Database(path: other.path).execute("DELETE FROM decoded_onehz WHERE rec_ts < 1795000100")
        let out = dir.appendingPathComponent("mismatch-out", isDirectory: true)
        var exporter = WhoopBackupExporter()
        exporter.beforeSelfCheck = { gz in try GzipFile.compress(from: other, to: gz) }

        XCTAssertThrowsError(try exporter.export(sourcePath: source.path, variant: .full, today: today, to: out, progress: { _ in })) { error in
            XCTAssertTrue((error as? ValidationError)?.message.contains("decoded_onehz") == true, "\(error)")
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: out.path), [])
    }

    // MARK: Import

    func testFullBackupImportsBackWithEveryRowAndSavesTheOldDatabaseFirst() throws {
        let source = try makeSource()
        let gz = try exportBackup(.full, from: source)
        let location = try freshLocation("app")
        let service = WhoopDatabaseFileService(location: location)
        _ = try service.openOrCreateLiveStore()

        try service.importDatabase(from: gz, today: today)

        try assertSameRows(source, service.databaseURL, except: ["sync_cursor"])
        let cursors = try Database(path: service.databaseURL.path)
        XCTAssertEqual(try cursors.query("SELECT value FROM sync_cursor WHERE name = 'strap_trim'").first?.text("value"), "1122334455667788")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: location.backupsDirectory.path), ["whoop-before-import-2026-12-19-1.sqlite"])
    }

    func testSlimBackupImportsAndKeepsTheDecodedTables() throws {
        let source = try makeSource()
        let gz = try exportBackup(.slim, from: source)
        let service = WhoopDatabaseFileService(location: try freshLocation("slim-app"))

        try service.importDatabase(from: gz, today: today)

        let store = try XCTUnwrap(try service.openLiveStore())
        XCTAssertEqual(try store.count("decoded_onehz"), 3_000)
        XCTAssertEqual(try store.count("decoded_rr"), 500)
        XCTAssertEqual(try store.count("raw_archive_frames"), 0)
    }

    func testGzipIsRecognisedByItsFirstBytesNotItsName() throws {
        let source = try makeSource()
        let gz = try exportBackup(.full, from: source)
        let renamedGzip = dir.appendingPathComponent("backup.db")
        try FileManager.default.copyItem(at: gz, to: renamedGzip)
        let plainNamedGz = dir.appendingPathComponent("backup.sqlite.gz")
        try FileManager.default.copyItem(at: source, to: plainNamedGz)

        for file in [renamedGzip, plainNamedGz] {
            let service = WhoopDatabaseFileService(location: try freshLocation("by-header-\(file.lastPathComponent)"))
            try service.importDatabase(from: file, today: today)
            XCTAssertEqual(try XCTUnwrap(try service.openLiveStore()).count("decoded_onehz"), 3_000, file.lastPathComponent)
        }
    }

    func testBadFilesAreRefusedAndTheLiveDatabaseStaysByteForByteTheSame() throws {
        let source = try makeSource()
        let gz = try exportBackup(.full, from: source)
        let good = try Data(contentsOf: gz)
        var flipped = good
        flipped[flipped.count / 2] ^= 0xFF
        let textGz = dir.appendingPathComponent("text.gz")
        let textPlain = dir.appendingPathComponent("text.txt")
        try Data(String(repeating: "not a database ", count: 500).utf8).write(to: textPlain)
        try GzipFile.compress(from: textPlain, to: textGz)

        let candidates: [(String, URL)] = [
            ("corrupted", try write(flipped, "corrupted.sqlite.gz")),
            ("truncated", try write(good.prefix(good.count / 2), "truncated.sqlite.gz")),
            ("empty", try write(Data(), "empty.sqlite.gz")),
            ("text file", textPlain),
            ("gz of text", textGz),
        ]
        let location = try freshLocation("live")
        let service = WhoopDatabaseFileService(location: location)
        try FileManager.default.copyItem(at: source, to: service.databaseURL)
        let live = try Data(contentsOf: service.databaseURL)

        for (label, file) in candidates {
            XCTAssertThrowsError(try service.importDatabase(from: file, today: today), label)
            XCTAssertEqual(try Data(contentsOf: service.databaseURL), live, "\(label): live database changed")
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: location.directory.path).sorted(), ["whoop.sqlite"], "\(label): left files behind")
        }
    }

    func testADatabaseThatFailsTheIntegrityCheckIsRefused() throws {
        let source = try makeSource()
        var bytes = try Data(contentsOf: source)
        // Overwrite a data page in the middle (past the header, so the file still looks like a database).
        for i in stride(from: bytes.count / 2, to: bytes.count / 2 + 4096, by: 1) { bytes[i] = 0xAB }
        let broken = try write(bytes, "broken.sqlite")
        let location = try freshLocation("integrity")
        let service = WhoopDatabaseFileService(location: location)
        try FileManager.default.copyItem(at: source, to: service.databaseURL)
        let live = try Data(contentsOf: service.databaseURL)

        XCTAssertThrowsError(try service.importDatabase(from: broken, today: today))
        XCTAssertEqual(try Data(contentsOf: service.databaseURL), live)
    }

    func testAnImportedBackupFileIsListedAmongTheFilesFoundInDocuments() throws {
        let source = try makeSource()
        let gz = try exportBackup(.full, from: source)
        let location = try freshLocation("listing")
        try FileManager.default.copyItem(at: gz, to: location.directory.appendingPathComponent(gz.lastPathComponent))

        let found = WhoopDatabaseFileService(location: location).filesInDocuments()

        XCTAssertEqual(found.map(\.lastPathComponent), ["whoop-2026-12-19.sqlite.gz"])
    }

    func testMergingFromABackupFileAddsItsHistoryWithoutOverwritingLiveRows() throws {
        let source = try makeSource()
        let gz = try exportBackup(.full, from: source)
        let service = WhoopDatabaseFileService(location: try freshLocation("merge"))
        let live = try service.openOrCreateLiveStore()

        let result = try service.mergeDatabase(from: gz, into: live, nowSec: 1_795_900_000)

        XCTAssertEqual(result.addedOneHzRows, 3_000)
        XCTAssertEqual(try live.count("decoded_onehz"), 3_000)
    }

    // MARK: Real size

    func testRealSizeCopyRoundTripsWithFlatMemoryAndMonotonicProgress() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let localdata = root.appendingPathComponent("localdata")
        let real = (try? FileManager.default.contentsOfDirectory(atPath: localdata.path))?
            .filter { $0.hasPrefix("whoop-") && $0.hasSuffix(".sqlite") }.sorted().last
        try XCTSkipUnless(real != nil && ProcessInfo.processInfo.environment["WHOOP_REAL_SIZE"] == "1",
                          "set WHOOP_REAL_SIZE=1 with a whoop-*.sqlite in localdata/ to run the real-size round-trip")

        let copy = dir.appendingPathComponent("real-copy.sqlite")
        try FileManager.default.copyItem(at: localdata.appendingPathComponent(try XCTUnwrap(real)), to: copy)
        let peakBefore = Self.peakResidentBytes()
        var percents: [Int] = []

        let gz = try exportBackup(.full, from: copy) { if case .compressing(let p) = $0 { percents.append(p) } }
        let service = WhoopDatabaseFileService(location: try freshLocation("real-app"))
        try service.importDatabase(from: gz, today: today)

        let growth = Self.peakResidentBytes() - peakBefore
        XCTAssertLessThan(growth, 300 * 1_048_576, "peak memory grew by \(growth / 1_048_576) MB")
        XCTAssertEqual(percents, percents.sorted())
        XCTAssertEqual(percents.last, 100)
        try assertSameRows(copy, service.databaseURL)
        let gzBytes = try XCTUnwrap(try FileManager.default.attributesOfItem(atPath: gz.path)[.size] as? Int)
        let rawBytes = try XCTUnwrap(try FileManager.default.attributesOfItem(atPath: copy.path)[.size] as? Int)
        XCTAssertLessThan(gzBytes, rawBytes / 2)
    }

    private static func peakResidentBytes() -> Int {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Int(usage.ru_maxrss)
    }

    private func write(_ data: Data, _ name: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }
}
