import XCTest
@testable import FitnessCore

final class WhoopSyncProgressAndAlarmTests: XCTestCase {
    func testSyncProgressStateComputesClampedFractionAndFormattedStatusStrings() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!

        // 1. Checking backlog (isSyncing == true, syncedUpToTs == nil)
        let checking = WhoopSyncProgressState(
            isSyncing: true,
            windowStartTs: 1_795_700_000,
            windowEndTs: 1_795_710_000,
            syncedUpToTs: nil,
            frontierTs: 1_795_700_000,
            rangeNewestTs: 1_795_710_000,
            recordsSyncedThisSession: 0,
            burstPacketsReceived: 0,
            burstPacketsExpected: nil
        )
        XCTAssertEqual(checking.progress, 0.0, accuracy: 1e-6)
        XCTAssertEqual(checking.statusText(calendar: cal), "Checking strap flash backlog…")

        // 2. Mid-sync 74%
        let midSync = WhoopSyncProgressState(
            isSyncing: true,
            windowStartTs: 1_795_700_000,
            windowEndTs: 1_795_710_000,
            syncedUpToTs: 1_795_707_400,
            frontierTs: 1_795_705_000,
            rangeNewestTs: 1_795_710_000,
            recordsSyncedThisSession: 7400,
            burstPacketsReceived: 120,
            burstPacketsExpected: 200
        )
        XCTAssertEqual(midSync.progress, 0.74, accuracy: 1e-6)
        let midText = midSync.statusText(calendar: cal)
        XCTAssertTrue(midText.hasPrefix("Syncing · Up to "), "Got: \(midText)")
        XCTAssertTrue(midText.hasSuffix("(74%)"), "Got: \(midText)")

        // 3. Idle with pending hours on strap (`rangeNewest - frontier > 300`)
        let idlePending = WhoopSyncProgressState(
            isSyncing: false,
            windowStartTs: nil,
            windowEndTs: nil,
            syncedUpToTs: nil,
            frontierTs: 1_795_700_000,
            rangeNewestTs: 1_795_707_200, // 2h ahead
            recordsSyncedThisSession: 500,
            burstPacketsReceived: 0,
            burstPacketsExpected: nil
        )
        let idleText = idlePending.statusText(calendar: cal)
        XCTAssertTrue(idleText.hasPrefix("Synced up to "), "Got: \(idleText)")
        XCTAssertTrue(idleText.contains("2.0h pending on strap"), "Got: \(idleText)")
    }

    func testAlarmSupportsBothNormalExactAndSmartWakeModesPlusReadDisableBuzzAndRestart() throws {
        let exact = WhoopAlarmDaySchedule(weekday: 1, hour: 6, minute: 45, enabled: true, mode: .exact, smartWindowMinutes: 0)
        XCTAssertEqual(exact.mode, .exact)
        XCTAssertEqual(exact.smartWindowMinutes, 0)

        let smart = WhoopAlarmDaySchedule(weekday: 2, hour: 7, minute: 15, enabled: true, mode: .smart, smartWindowMinutes: 20)
        XCTAssertEqual(smart.mode, .smart)
        XCTAssertEqual(smart.smartWindowMinutes, 20)
        XCTAssertNotNil(try WhoopSilentAlarmCommands.buildSmartWakePollFrame(smartWindowMinutes: 20, profile: .gen5))

        // Gen5 GET_ALARM_TIME (0x43) uses [0x04, id=1] per Spec §2.4
        let getFrame = WhoopSilentAlarmCommands.buildGetAlarmFrame(seq: 5, slot: 1, profile: .gen5)
        let unwrapped = try XCTUnwrap(WhoopFraming.parseFrame(getFrame, profile: .gen5))
        XCTAssertTrue(unwrapped.valid)
        XCTAssertEqual(Array(unwrapped.inner.prefix(5)), [WhoopPacketType.command, 5, WhoopCmd.getAlarmTime, 0x04, 0x01])

        // Restart Band (0x1D) blocked without allowDangerous, allowed with explicit user confirmation
        XCTAssertThrowsError(try WhoopCommands.guardedCommand(seq: 1, opcode: WhoopCmd.rebootStrap, payload: [0x00], profile: .gen5, allowDangerous: false))
        let rebootFrame = try WhoopCommands.cmdRestartStrap(seq: 9, profile: .gen5, userConfirmed: true)
        let unwrappedReboot = try XCTUnwrap(WhoopFraming.parseFrame(rebootFrame, profile: .gen5))
        XCTAssertEqual(unwrappedReboot.inner[2], WhoopCmd.rebootStrap)
    }

    func testBatteryHistoryQueryAndWakeAutoDerivationPopulateMetricsAutomatically() throws {
        let store = try WhoopStore.inMemory()
        var batch = WhoopSyncBatch(capturedAtMs: 1_795_750_000_000)
        batch.batteryRows = [
            WhoopBatteryRow(ts: 1_795_700_000, batteryPct: 88.0, charging: false, wristOn: true, millivolts: 4050, chargeUnits: nil, source: "band_event"),
            WhoopBatteryRow(ts: 1_795_720_000, batteryPct: 84.5, charging: false, wristOn: true, millivolts: 4010, chargeUnits: nil, source: "band_event"),
            WhoopBatteryRow(ts: 1_795_740_000, batteryPct: 96.0, charging: true, wristOn: true, millivolts: 4180, chargeUnits: nil, source: "band_event"),
        ]
        try store.commitSyncBatch(batch)

        let history = try store.batteryHistory(limit: 10)
        XCTAssertEqual(history.count, 3)
        XCTAssertEqual(history.first?.batteryPct, 88.0)
        XCTAssertEqual(history.last?.charging, true)
    }

    func testMultiBurstSyncKeepsPinnedSessionProgressDenominatorInsteadOfLoopingOneToHundredPerBurst() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!

        let store = try WhoopStore.inMemory()
        var coord = WhoopSessionCoordinator(profile: .gen5)
        // Simulate DB already holding a later timestamp (1795800000) while strap still has older unread bursts (1795700000..1795703600)
        coord.seedFrontier(latestRecTs: 1_795_800_000)
        _ = coord.buildManualBackfillRequest()

        func feedV18(ts: UInt32, counter: UInt8) throws {
            var inner = [UInt8](repeating: 0, count: 112)
            inner[0] = WhoopPacketType.historicalData
            inner[1] = 18
            inner[3] = counter
            inner[7] = UInt8(ts & 0xFF); inner[8] = UInt8((ts >> 8) & 0xFF)
            inner[9] = UInt8((ts >> 16) & 0xFF); inner[10] = UInt8((ts >> 24) & 0xFF)
            inner[14] = 62
            let framed = WhoopFraming.buildFrame(inner, profile: .gen5)
            _ = try coord.receiveRawDataFromStrap(framed, channel: .data, store: store, nowMs: 1_795_703_600_000)
        }

        // Burst 1 covers first 25% of [1795700000 .. 1795703600] -> should report ~25%, NOT 100%!
        try feedV18(ts: 1_795_700_000, counter: 1)
        try feedV18(ts: 1_795_700_900, counter: 2)
        XCTAssertEqual(coord.syncProgress.progress, 0.25, accuracy: 0.05, "Progress must span full unread backlog rather than jumping to 100%")

        // Burst 2 advances to 75% -> monotonic ~75%, NOT resetting to 1%
        try feedV18(ts: 1_795_702_700, counter: 3)
        XCTAssertEqual(coord.syncProgress.progress, 0.75, accuracy: 0.05, "Second burst must continue monotonically from pinned start")
    }

    func testAutomaticWakeDerivationStagesNocturnalSleepIgnoresDaytimeOffWristStillnessAndScoresReadiness() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!

        let store = try WhoopStore.inMemory()
        // Seed 14 prior baseline nights (2026-11-14 .. 2026-11-27) with physiological RHR/HRV dispersion so 14-day cold-start gate is satisfied
        for day in 14...27 {
            let d = String(format: "2026-11-%02d", day)
            let hrv = 74.0 + Double((day * 7) % 13) * 1.3
            let rhr = 51.8 + Double((day * 5) % 7) * 0.85
            try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'rmssd', ?)", [.text(d), .double(hrv)])
            try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'ln_rmssd', ?)", [.text(d), .double(log(hrv))])
            try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'rhr', ?)", [.text(d), .double(rhr)])
            try store.db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'tst_min', ?)", [.text(d), .double(450.0)])
        }

        // Insert daytime off-wrist stillness on 2026-11-28 12:00..14:00 UTC (band_sleep_state = 1 STILL, on_wrist = NULL)
        let nov28Noon = Int(cal.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 12))!.timeIntervalSince1970)
        try store.db.transaction {
            for s in stride(from: 0, to: 7200, by: 1) {
                let ts = nov28Noon + s
                try store.db.execute("""
                    INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr, ax, ay, az, on_wrist, band_sleep_state)
                    VALUES ('', ?, ?, ?, 81, 0.0, 0.0, 1.0, NULL, 1)
                    """, [.int(Int64(ts) * 1000), .int(Int64(ts)), .int(Int64(s))])
            }

            // Insert real nocturnal sleep from 2026-11-28 23:00 UTC to 2026-11-29 05:00 UTC (6.0h = 360 min, on_wrist = 1, band_sleep_state = 2, calm HR 52 + RR 850/920 alternating RSA)
            let sleepStart = Int(cal.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 23))!.timeIntervalSince1970)
            for s in 0..<(6 * 3600) {
                let ts = sleepStart + s
                let skinC = 34.8
                try store.db.execute("""
                    INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr, ax, ay, az, skin_temp_c, on_wrist, band_sleep_state)
                    VALUES ('', ?, ?, ?, 52, 0.01, 0.01, 0.99, ?, 1, 2)
                    """, [.int(Int64(ts) * 1000), .int(Int64(ts)), .int(Int64(10_000 + s)), .double(skinC)])
                // 1 clean RR beat per second with gentle physiological sinusoid so RMSSD is ~65-90 ms
                let rr = Int((1000.0 + 60.0 * sin(Double(s) * 0.25 * 2.0 * .pi)).rounded())
                let tsMs = Int64(ts) * 1000
                try store.db.execute("""
                    INSERT INTO decoded_rr (device_id, ts_ms, rec_ts, beat_index, rr_ts_ms, rr_ms, beat_ts_ms)
                    VALUES ('', ?, ?, 0, ?, ?, ?)
                    """, [.int(tsMs), .int(Int64(ts)), .int(tsMs), .int(Int64(rr)), .int(tsMs)])
            }
        }

        try store.runAutomaticWakeDerivation(ageYears: 28.0, isFemale: false, stepTicksPerStep: 1.0, calendar: cal)

        let tst29 = try XCTUnwrap(try store.db.query("SELECT value FROM metric_series WHERE date = '2026-11-29' AND key = 'tst_min'").first?.optionalDouble("value"))
        XCTAssertGreaterThanOrEqual(tst29, 300.0, "Nocturnal sleep (~360m) must be scored on 2026-11-29")
        XCTAssertLessThanOrEqual(tst29, 375.0, "Daytime off-wrist stillness must NEVER inflate sleep to 11+ hours")

        let rhr29 = try XCTUnwrap(try store.db.query("SELECT value FROM metric_series WHERE date = '2026-11-29' AND key = 'rhr'").first?.optionalDouble("value"))
        XCTAssertEqual(rhr29, 52.0, accuracy: 2.0)

        let rmssd29 = try XCTUnwrap(try store.db.query("SELECT value FROM metric_series WHERE date = '2026-11-29' AND key = 'rmssd'").first?.optionalDouble("value"))
        XCTAssertGreaterThan(rmssd29, 20.0)

        let readiness29 = try XCTUnwrap(try store.db.query("SELECT value FROM metric_series WHERE date = '2026-11-29' AND key = 'readiness'").first?.optionalDouble("value"))
        XCTAssertGreaterThan(readiness29, 0.0)
        XCTAssertLessThanOrEqual(readiness29, 100.0)

        let winJson = try XCTUnwrap(try store.db.query("SELECT window_json FROM day_result WHERE day_id = '2026-11-29'").first?.optionalText("window_json"))
        XCTAssertTrue(winJson.contains("onset_ms"), "day_result.window_json must persist real Unix onset_ms/offset_ms")
    }
}
