import XCTest
@testable import FitnessCore

final class WhoopSubstrateTests: XCTestCase {
    func testAtomicCommitReplacesOneHzCleansOrphanRRBeatsDeduplicatesArchiveAndUpdatesSyncCursor() throws {
        let store = try WhoopStore.inMemory()

        // Batch 1: second 1795113155 with 3 RR beats + battery + backlog
        var v18First = [UInt8](repeating: 0, count: 112)
        v18First[0] = WhoopPacketType.historicalData
        v18First[1] = 18
        // counter = 100
        v18First[3] = 100
        // unix = 1795113155 (0x6B000083)
        let ts: UInt32 = 1_795_113_155
        v18First[7] = UInt8(ts & 0xFF)
        v18First[8] = UInt8((ts >> 8) & 0xFF)
        v18First[9] = UInt8((ts >> 16) & 0xFF)
        v18First[10] = UInt8((ts >> 24) & 0xFF)
        // subsec = 27197
        v18First[11] = UInt8(27197 & 0xFF)
        v18First[12] = UInt8((27197 >> 8) & 0xFF)
        v18First[14] = 60 // HR
        v18First[15] = 3  // 3 RR beats: 800, 820, 840
        for (i, rr) in [800, 820, 840].enumerated() {
            v18First[16 + 2 * i] = UInt8(rr & 0xFF)
            v18First[17 + 2 * i] = UInt8((rr >> 8) & 0xFF)
        }
        let sample1 = try XCTUnwrap(WhoopGen5Decoder.decodeV18(v18First))

        let batch1 = WhoopSyncBatch(
            gen5Samples: [sample1],
            batteryRows: [WhoopBatteryRow(ts: Int(ts), batteryPct: 81.5, charging: false, wristOn: true, millivolts: 4010, chargeUnits: nil, source: "band_event")],
            backlogRows: [WhoopBacklogRow(ts: Int(ts), written: 1200, used: 40, capacity: 131072, trimPage: 1198, wrapCount: 2, freeRecords: 1900000, deviceFamily: "gen5")],
            trimTokenHex: "0102030405060708",
            capturedAtMs: 1_795_113_200_000)
        try store.commitSyncBatch(batch1)

        XCTAssertEqual(try store.count("decoded_onehz"), 1)
        XCTAssertEqual(try store.count("decoded_rr"), 3)
        XCTAssertEqual(try store.cursorValue("strap_trim"), "0102030405060708")
        XCTAssertEqual(try store.cursorValue("rec_ts_hw"), "1795113155")

        // Batch 2: re-delivers SAME second 1795113155 with only 2 RR beats (839, 876) and HR = 0 (off-skin -> NULL in DB), plus duplicate raw v26 archive
        var v18Second = v18First
        v18Second[3] = 101 // newer counter
        v18Second[14] = 0  // HR = 0 -> stored as NULL!
        v18Second[15] = 2  // 2 RR beats -> old beat_index = 2 MUST be deleted!
        for (i, rr) in [839, 876].enumerated() {
            v18Second[16 + 2 * i] = UInt8(rr & 0xFF)
            v18Second[17 + 2 * i] = UInt8((rr >> 8) & 0xFF)
        }
        let sample2 = try XCTUnwrap(WhoopGen5Decoder.decodeV18(v18Second))
        let rawV26 = Data([0x2F, 0x1A, 0x80, 0x01, 0x02, 0x03, 0x04])
        let archive = WhoopRawArchiveRow(counter: 102, packetType: 0x2F, recTs: Int(ts), capturedAtMs: 1_795_113_210_000, reason: "undecodable_rec_v26", frame: rawV26)

        let batch2 = WhoopSyncBatch(
            gen5Samples: [sample2],
            archives: [archive, archive], // duplicate SHA-1 in same batch -> 1 stored
            liveCoverageSpans: [WhoopLiveCoverageRow(startTs: Int(ts), endTs: Int(ts) + 60, steps: 42, day: "2026-11-20", source: "band")],
            trimTokenHex: "a0a700000a000000",
            capturedAtMs: 1_795_113_210_000)
        try store.commitSyncBatch(batch2)

        XCTAssertEqual(try store.count("decoded_onehz"), 1)
        let oneHzRow = try XCTUnwrap(try store.db.query("SELECT hr, counter FROM decoded_onehz WHERE rec_ts = ?", [.int(Int64(ts))]).first)
        XCTAssertNil(oneHzRow.optionalInt("hr"), "HR = 0 must persist as SQL NULL, never 0")
        XCTAssertEqual(oneHzRow.int("counter"), 101)

        // Verify orphan beat_index = 2 was atomically deleted and beat_ts_ms matches oracle [1795113154953, 1795113155829]
        let rrRows = try store.db.query("SELECT beat_index, rr_ms, beat_ts_ms FROM decoded_rr WHERE rec_ts = ? ORDER BY beat_index", [.int(Int64(ts))])
        XCTAssertEqual(rrRows.map { $0.int("beat_index") }, [0, 1])
        XCTAssertEqual(rrRows.map { $0.int("rr_ms") }, [839, 876])
        XCTAssertEqual(rrRows.compactMap { $0.optionalInt64("beat_ts_ms") }, [1795113154953, 1795113155829])

        XCTAssertEqual(try store.count("raw_archive_frames"), 1, "SHA-1 unique constraint deduplicates raw archive")
        XCTAssertEqual(try store.count("live_coverage"), 1)
        XCTAssertEqual(try store.cursorValue("strap_trim"), "a0a700000a000000")
        XCTAssertEqual(try store.cursorValue("counter_hw"), "101")
    }

    func testOpensAndSummarizesRealOpenStrapExportDatabaseAndExportsCleanSnapshot() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let exportDB = root.appendingPathComponent("docs/design/whoop_protocol/openstrap_export_1795700891234.db")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: exportDB.path), "openstrap_export DB not present")

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("whoop-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileSvc = WhoopDatabaseFileService(location: AppDatabaseLocation(directory: tempDir))
        try fileSvc.importDatabase(from: exportDB)

        let store = try XCTUnwrap(try fileSvc.openLiveStore())
        let summary = try store.summary()

        XCTAssertEqual(summary.oneHzCount, 547_574)
        XCTAssertEqual(summary.rrCount, 328_371)
        XCTAssertEqual(summary.rawArchiveCount, 121_686)
        XCTAssertEqual(summary.liveCoverageCount, 126)
        XCTAssertEqual(summary.latestRecTs, 1_795_666_401)
        XCTAssertEqual(summary.strapTrimHex, "a0a700000a000000")

        let exportedURL = try WhoopBackupExporter().export(sourcePath: store.db.path, variant: .full, today: date("2026-11-26"), to: tempDir, progress: { _ in })
        XCTAssertEqual(exportedURL.lastPathComponent, "whoop-2026-11-26.sqlite.gz")
        XCTAssertTrue(FileManager.default.fileExists(atPath: exportedURL.path))
    }

    func testProvenanceTracksLiveAppSyncedRowsAndNonDestructivelyMergesOpenStrapHistoryWithoutOverwritingLiveRows() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("whoop-merge-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileSvc = WhoopDatabaseFileService(location: AppDatabaseLocation(directory: tempDir))
        let liveStore = try fileSvc.openOrCreateLiveStore()

        // 1. Sync 2 live seconds (1795750966 with HR 72, 1795750967 with HR 74) directly in FitnessApp
        func makeV18(ts: UInt32, counter: UInt8, hr: UInt8, rr: Int) throws -> WhoopGen5HistorySample {
            var b = [UInt8](repeating: 0, count: 112)
            b[0] = WhoopPacketType.historicalData
            b[1] = 18
            b[3] = counter
            b[7] = UInt8(ts & 0xFF); b[8] = UInt8((ts >> 8) & 0xFF)
            b[9] = UInt8((ts >> 16) & 0xFF); b[10] = UInt8((ts >> 24) & 0xFF)
            b[11] = 0x00; b[12] = 0x40
            b[14] = hr
            b[15] = 1
            b[16] = UInt8(rr & 0xFF); b[17] = UInt8((rr >> 8) & 0xFF)
            return try XCTUnwrap(WhoopGen5Decoder.decodeV18(b))
        }

        let live1 = try makeV18(ts: 1_795_750_966, counter: 201, hr: 72, rr: 830)
        let live2 = try makeV18(ts: 1_795_750_967, counter: 202, hr: 74, rr: 810)
        try liveStore.commitSyncBatch(WhoopSyncBatch(
            deviceID: "",
            gen5Samples: [live1, live2],
            trimTokenHex: "c1be00000a000000",
            capturedAtMs: 1_795_751_000_000))

        let preMergeSummary = try liveStore.summary()
        XCTAssertEqual(preMergeSummary.oneHzCount, 2)
        XCTAssertEqual(preMergeSummary.appSyncedOneHzCount, 2)
        XCTAssertEqual(preMergeSummary.importedBaselineOneHzCount, 0)
        XCTAssertEqual(preMergeSummary.lastAppSyncAtSec, 1_795_751_000)

        // 2. Build an external historical DB with older second 1795100000 (HR 58) + overlapping second 1795750966 (stale HR 60)
        let extPath = tempDir.appendingPathComponent("openstrap-old.db")
        do {
            let extStore = try WhoopStore(try Database(path: extPath.path))
            let histOld = try makeV18(ts: 1_795_100_000, counter: 10, hr: 58, rr: 1020)
            let histOverlapStale = try makeV18(ts: 1_795_750_966, counter: 99, hr: 60, rr: 999)
            try extStore.commitSyncBatch(WhoopSyncBatch(
                deviceID: "",
                gen5Samples: [histOld, histOverlapStale],
                trimTokenHex: "0000000000000001",
                capturedAtMs: 1_795_100_010_000))
        }

        // 3. Non-destructively merge external history into liveStore
        let mergeRes = try fileSvc.mergeDatabase(from: extPath, into: liveStore, nowSec: 1_795_751_100)
        XCTAssertEqual(mergeRes.addedOneHzRows, 1, "Only the non-overlapping historical second is inserted")
        XCTAssertEqual(mergeRes.addedRrRows, 1)

        // Verify overlapping live second 1795750966 kept live HR 72 (not overwritten by stale 60!) and live strap_trim stayed intact
        let keptHr = try liveStore.db.query("SELECT hr FROM decoded_onehz WHERE rec_ts = 1795750966").first?.int("hr")
        XCTAssertEqual(keptHr, 72)

        let postSummary = try liveStore.summary()
        XCTAssertEqual(postSummary.oneHzCount, 3)
        XCTAssertEqual(postSummary.appSyncedOneHzCount, 2)
        XCTAssertEqual(postSummary.importedBaselineOneHzCount, 1)
        XCTAssertEqual(postSummary.importedBaselineMaxRecTs, 1_795_750_966)
        XCTAssertEqual(postSummary.strapTrimHex, "c1be00000a000000")
    }

    func testCreateSlimBundledCopyStripsArchiveAndLegacyTablesWhilePreservingPhysiologyAndMetrics() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("whoop-slim-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let srcURL = tempDir.appendingPathComponent("full-whoop.sqlite")
        do {
            let srcStore = try WhoopStore(try Database(path: srcURL.path))
            var b = [UInt8](repeating: 0, count: 112)
            b[0] = WhoopPacketType.historicalData; b[1] = 18; b[3] = 1
            let ts: UInt32 = 1_795_700_000
            b[7] = UInt8(ts & 0xFF); b[8] = UInt8((ts >> 8) & 0xFF); b[9] = UInt8((ts >> 16) & 0xFF); b[10] = UInt8((ts >> 24) & 0xFF)
            b[14] = 61; b[15] = 1; b[16] = 0x20; b[17] = 0x03
            let s = try XCTUnwrap(WhoopGen5Decoder.decodeV18(b))
            let arch = WhoopRawArchiveRow(counter: 2, packetType: 0x2F, recTs: Int(ts), capturedAtMs: 1_795_700_000_000, reason: "debug", frame: Data(repeating: 0xAB, count: 2048))
            try srcStore.commitSyncBatch(WhoopSyncBatch(gen5Samples: [s], archives: [arch], trimTokenHex: "1122334455667788", capturedAtMs: 1_795_700_001_000))
            try srcStore.db.execute("INSERT INTO metric_series (date, key, value) VALUES ('2026-11-26', 'readiness', 51.35)")
            try srcStore.db.execute("""
                INSERT INTO day_result (day_id, algo_version, payload_json, window_json, computed_at, readiness)
                VALUES ('2026-11-26', 124, '{}', '{"onset_ms":1795622820000,"offset_ms":1795655730000}', 1795660000, 51.35)
                """)
            try srcStore.db.execute("INSERT INTO samples (device_id, ts, counter, hr, hex) VALUES ('', 1795700000, 1, 61, ?)", [.text(String(repeating: "a", count: 4096))])
        }

        let slimURL = tempDir.appendingPathComponent("slim-whoop.sqlite")
        let fileSvc = WhoopDatabaseFileService(location: AppDatabaseLocation(directory: tempDir))
        try fileSvc.createSlimBundledCopy(from: srcURL, to: slimURL)

        let slimStore = try WhoopStore(try Database(path: slimURL.path))
        XCTAssertEqual(try slimStore.count("decoded_onehz"), 1)
        XCTAssertEqual(try slimStore.count("decoded_rr"), 1)
        XCTAssertEqual(try slimStore.count("raw_archive_frames"), 0, "Raw debug wire archive must be emptied in slimmed bundle")
        let legacySamplesCount = try slimStore.db.query("SELECT COUNT(*) AS c FROM samples").first?.int("c")
        XCTAssertEqual(legacySamplesCount, 0, "Duplicate legacy samples rows must be cleared in slimmed bundle")
        let rVal = try slimStore.db.query("SELECT value FROM metric_series WHERE date = '2026-11-26' AND key = 'readiness'").first?.optionalDouble("value")
        XCTAssertEqual(rVal ?? 0, 51.35, accuracy: 0.01)
        let drCount = try slimStore.db.query("SELECT COUNT(*) AS c FROM day_result WHERE day_id = '2026-11-26'").first?.int("c")
        XCTAssertEqual(drCount, 1)
        XCTAssertEqual(try slimStore.cursorValue("strap_trim"), "1122334455667788")
    }

    func testMergeDatabaseCopiesMetricSeriesAndDayResultWithoutOverwritingLiveScores() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("whoop-merge-metrics-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileSvc = WhoopDatabaseFileService(location: AppDatabaseLocation(directory: tempDir))
        let liveStore = try fileSvc.openOrCreateLiveStore()
        try liveStore.db.execute("INSERT INTO metric_series (date, key, value) VALUES ('2026-11-29', 'readiness', 74.0)")

        let extURL = tempDir.appendingPathComponent("bundled.sqlite")
        do {
            let extStore = try WhoopStore(try Database(path: extURL.path))
            try extStore.db.execute("INSERT INTO metric_series (date, key, value) VALUES ('2026-11-26', 'readiness', 51.35)")
            try extStore.db.execute("INSERT INTO metric_series (date, key, value) VALUES ('2026-11-29', 'readiness', 40.0)")
            try extStore.db.execute("""
                INSERT INTO day_result (day_id, algo_version, payload_json, window_json, computed_at, readiness)
                VALUES ('2026-11-26', 124, '{}', '{"onset_ms":1795622820000,"offset_ms":1795655730000}', 1795660000, 51.35)
                """)
        }

        _ = try fileSvc.mergeDatabase(from: extURL, into: liveStore, nowSec: 1_795_900_000)

        let nov26 = try liveStore.db.query("SELECT value FROM metric_series WHERE date = '2026-11-26' AND key = 'readiness'").first?.optionalDouble("value")
        let nov29 = try liveStore.db.query("SELECT value FROM metric_series WHERE date = '2026-11-29' AND key = 'readiness'").first?.optionalDouble("value")
        let dr26 = try liveStore.db.query("SELECT COUNT(*) AS c FROM day_result WHERE day_id = '2026-11-26'").first?.int("c")
        XCTAssertEqual(nov26 ?? 0, 51.35, accuracy: 0.01)
        XCTAssertEqual(nov29 ?? 0, 74.0, accuracy: 0.01, "Live readiness on overlapping day must not be overwritten")
        XCTAssertEqual(dr26, 1)
    }

    func testTheLatestRowInspectorsNeverScanOrSortTheWholeOneHzOrRRTable() throws {
        let store = try WhoopStore.inMemory()

        for sql in ["SELECT device_id, ts_ms, rec_ts, hr FROM decoded_onehz ORDER BY ts_ms DESC LIMIT 5",
                    "SELECT * FROM decoded_rr ORDER BY ts_ms DESC, beat_index DESC LIMIT 5"] {
            let plan = try store.db.query("EXPLAIN QUERY PLAN \(sql)").map { $0.text("detail") }.joined(separator: " | ")
            XCTAssertFalse(plan.contains("TEMP B-TREE"), "\(sql) sorts the whole table: \(plan)")
        }
    }
}
