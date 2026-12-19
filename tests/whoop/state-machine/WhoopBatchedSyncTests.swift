import XCTest
@testable import FitnessCore

final class WhoopBatchedSyncTests: XCTestCase {
    private let nowMs: Int64 = 1_795_700_000_000
    private let baseTs: UInt32 = 1_795_000_000

    private func frame(_ inner: [UInt8]) -> [UInt8] {
        WhoopFraming.buildFrame(inner, profile: .gen5)
    }

    private func v18(index: Int) -> [UInt8] {
        var inner = [UInt8](repeating: 0, count: 112)
        inner[0] = WhoopPacketType.historicalData
        inner[1] = 18
        inner[3] = UInt8(index & 0xFF)
        let ts = baseTs + UInt32(index)
        inner[7] = UInt8(ts & 0xFF); inner[8] = UInt8((ts >> 8) & 0xFF)
        inner[9] = UInt8((ts >> 16) & 0xFF); inner[10] = UInt8((ts >> 24) & 0xFF)
        inner[14] = 62
        return frame(inner)
    }

    private func historyStart() -> [UInt8] {
        frame([WhoopPacketType.metadata, 0x01, WhoopMetaSubType.historyStart.rawValue])
    }

    private func historyEnd(expected: Int, token: [UInt8]) -> [UInt8] {
        var inner: [UInt8] = [WhoopPacketType.metadata, 0x02, WhoopMetaSubType.historyEnd.rawValue]
        inner += [0, 0, 0, 0, 0, 0]
        inner += [UInt8(expected & 0xFF), UInt8((expected >> 8) & 0xFF), UInt8((expected >> 16) & 0xFF), 0]
        inner += token
        return frame(inner)
    }

    private let token: [UInt8] = [0xAA, 0xBB, 0xCC, 0xDD, 0x01, 0x02, 0x03, 0x04]

    func testSixtyThousandRowBurstIsStoredInBatchesOf500WithoutHoldingItAllInMemory() throws {
        let store = try WhoopStore.inMemory()
        var coord = WhoopSessionCoordinator(profile: .gen5, deviceID: "band")
        _ = coord.onLinkReady()
        let total = 60_000
        var peakPending = 0

        _ = try coord.receiveRawDataFromStrap(historyStart(), store: store, nowMs: nowMs)
        for i in 0..<total {
            _ = try coord.receiveRawDataFromStrap(v18(index: i), store: store, nowMs: nowMs)
            peakPending = max(peakPending, coord.pendingRowCount)
            if i == 499 {
                XCTAssertEqual(try store.count("decoded_onehz"), 500, "A full batch is stored as soon as it fills")
                XCTAssertNil(try store.cursorValue("strap_trim"), "The strap is not told to trim before HISTORY_END")
            }
        }
        XCTAssertLessThanOrEqual(peakPending, WhoopSessionCoordinator.syncFlushBatchSize)

        let out = try coord.receiveRawDataFromStrap(historyEnd(expected: total, token: token), store: store, nowMs: nowMs)

        XCTAssertEqual(try store.count("decoded_onehz"), total)
        XCTAssertEqual(try store.cursorValue("strap_trim"), "aabbccdd01020304")
        XCTAssertEqual(coord.lastAckVerdict, WhoopTrimAckVerdict.send.rawValue)
        let ack = try XCTUnwrap(out.txFrames.compactMap { WhoopFraming.parseFrame($0, profile: .gen5) }.first)
        XCTAssertEqual(Array(ack.body.prefix(1)), [0x01])
        XCTAssertEqual(coord.syncProgress.recordsSyncedThisSession, total)
    }

    func testBurstWhoseRowsAllFlushedEarlyStillGetsAPositiveAck() throws {
        let store = try WhoopStore.inMemory()
        var coord = WhoopSessionCoordinator(profile: .gen5, deviceID: "band")
        _ = coord.onLinkReady()
        let total = WhoopSessionCoordinator.syncFlushBatchSize * 2

        _ = try coord.receiveRawDataFromStrap(historyStart(), store: store, nowMs: nowMs)
        for i in 0..<total { _ = try coord.receiveRawDataFromStrap(v18(index: i), store: store, nowMs: nowMs) }
        XCTAssertEqual(coord.pendingRowCount, 0)
        _ = try coord.receiveRawDataFromStrap(historyEnd(expected: total, token: token), store: store, nowMs: nowMs)

        XCTAssertEqual(try store.count("decoded_onehz"), total)
        XCTAssertEqual(coord.lastAckVerdict, WhoopTrimAckVerdict.send.rawValue)
        XCTAssertEqual(try store.cursorValue("strap_trim"), "aabbccdd01020304")
    }

    func testErrorInBatch3KeepsBatches1And2StoredSendsNegativeAckAndResyncHasNoDuplicates() throws {
        let store = try WhoopStore.inMemory()
        let failingTs = Int(baseTs) + 1_200
        try store.db.execute("""
            CREATE TEMP TRIGGER fail_batch_3 BEFORE INSERT ON decoded_onehz
            WHEN NEW.rec_ts = \(failingTs)
            BEGIN SELECT RAISE(ABORT, 'disk full'); END
            """)
        let total = 2_000

        var coord = WhoopSessionCoordinator(profile: .gen5, deviceID: "band")
        _ = coord.onLinkReady()
        _ = try coord.receiveRawDataFromStrap(historyStart(), store: store, nowMs: nowMs)
        for i in 0..<total { _ = try coord.receiveRawDataFromStrap(v18(index: i), store: store, nowMs: nowMs) }
        let out = try coord.receiveRawDataFromStrap(historyEnd(expected: total, token: token), store: store, nowMs: nowMs)

        XCTAssertEqual(try store.count("decoded_onehz"), 1_000)
        XCTAssertEqual(try store.cursorValue("rec_ts_hw"), String(Int(baseTs) + 999))
        XCTAssertNil(try store.cursorValue("strap_trim"))
        XCTAssertEqual(coord.lastAckVerdict, WhoopTrimAckVerdict.blockedCommitFailed.rawValue)
        let nack = try XCTUnwrap(out.txFrames.compactMap { WhoopFraming.parseFrame($0, profile: .gen5) }.first)
        XCTAssertEqual(Array(nack.body.prefix(2)), [0x00, 0x00])

        try store.db.execute("DROP TRIGGER fail_batch_3")
        var again = WhoopSessionCoordinator(profile: .gen5, deviceID: "band")
        _ = again.onLinkReady()
        _ = try again.receiveRawDataFromStrap(historyStart(), store: store, nowMs: nowMs)
        for i in 0..<total { _ = try again.receiveRawDataFromStrap(v18(index: i), store: store, nowMs: nowMs) }
        _ = try again.receiveRawDataFromStrap(historyEnd(expected: total, token: token), store: store, nowMs: nowMs)

        XCTAssertEqual(try store.count("decoded_onehz"), total)
        XCTAssertEqual(try store.cursorValue("strap_trim"), "aabbccdd01020304")
    }

    func testProgressRefreshIsLimitedToFourPerSecondButAlwaysOnFinish() {
        var throttle = WhoopProgressThrottle()
        var shown = 0
        for i in 0..<60_000 where throttle.shouldPublish(nowMs: nowMs + Int64(i / 6), force: false) { shown += 1 }
        XCTAssertLessThanOrEqual(shown, 41, "60,000 packets over 10 s: at most 4 refreshes a second")
        XCTAssertGreaterThanOrEqual(shown, 30)

        XCTAssertTrue(throttle.shouldPublish(nowMs: nowMs + 10_000, force: true), "Finish always refreshes")
        XCTAssertFalse(throttle.shouldPublish(nowMs: nowMs + 10_100, force: false))
        XCTAssertTrue(throttle.shouldPublish(nowMs: nowMs + 10_250, force: false))
    }
}
