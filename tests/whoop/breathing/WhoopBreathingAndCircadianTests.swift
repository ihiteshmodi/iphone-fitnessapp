import XCTest
@testable import FitnessCore

final class WhoopBreathingAndCircadianTests: XCTestCase {
    func testCatalogContainsPhysiologicalSighFourSevenEightBoxResonanceAndFullNoopEdgeSet() {
        let all = WhoopBreathProtocolCatalog.all
        XCTAssertGreaterThanOrEqual(all.count, 22)
        XCTAssertNotNil(all.first { $0.id == "physiological_sigh" })
        XCTAssertNotNil(all.first { $0.id == "four_seven_eight" })
        XCTAssertNotNil(all.first { $0.id == "box_4_4_4_4" })
        XCTAssertNotNil(all.first { $0.id == "coherence_5_5" })

        let box = all.first { $0.id == "box_4_4_4_4" }!
        XCTAssertEqual(box.cycleDurationMs, 16_000)
        let snap0 = box.phaseAt(elapsedMs: 1_000)
        XCTAssertEqual(snap0.kind, .inhale)
        XCTAssertEqual(snap0.hapticLoops, 1)
        let snapHold = box.phaseAt(elapsedMs: 5_000)
        XCTAssertEqual(snapHold.kind, .holdIn)
        XCTAssertEqual(snapHold.hapticLoops, 0)
        let snapEx = box.phaseAt(elapsedMs: 9_000)
        XCTAssertEqual(snapEx.kind, .exhale)
        XCTAssertEqual(snapEx.hapticLoops, 2)
    }

    func testMcCratySpectralCardiacCoherenceScoresEntrainedSineRsaHigh() {
        // Simulate 90 seconds of beats oscillating cleanly at 0.10 Hz (6 breaths/min, Resonance)
        var rrMs: [Double] = []
        var rrTsMs: [Int64] = []
        var tMs: Double = 0
        while tMs < 90_000 {
            let phase = 2.0 * Double.pi * 0.10 * (tMs / 1000.0)
            let rr = 900.0 + 110.0 * sin(phase)
            tMs += rr
            rrMs.append(rr)
            rrTsMs.append(Int64(tMs.rounded()))
        }
        let res = WhoopCardiacCoherenceEngine.compute(rrMs: rrMs, rrTsMs: rrTsMs, pacedHz: 0.10)
        XCTAssertNotNil(res)
        XCTAssertGreaterThan(res?.score ?? 0, 55.0)
        XCTAssertEqual(res?.onPace, true)
    }

    func testHrDownPacerRampsDeltaAndThreeProcessAlertnessFindsAfternoonTrough() {
        XCTAssertEqual(WhoopHrDownPacer.targetBpm(currentHr: 84, elapsedSec: 0), 81.0, accuracy: 0.01)
        XCTAssertEqual(WhoopHrDownPacer.targetBpm(currentHr: 84, elapsedSec: 120), 76.0, accuracy: 0.01)

        let forecast = WhoopAlertnessForecastEngine.compute(wakeLocalHour: 7.0, sleepDurationHours: 7.5)
        XCTAssertNotNil(forecast)
        XCTAssertGreaterThan(forecast!.points.count, 30)
        // Shape is strictly unitless [0, 1]
        XCTAssertEqual(forecast!.points.map(\.value).min() ?? -1, 0.0, accuracy: 1e-6)
        XCTAssertEqual(forecast!.points.map(\.value).max() ?? -1, 1.0, accuracy: 1e-6)
        XCTAssertFalse(forecast!.troughLabel.isEmpty)
    }

    func testBaevskyStressWakeConsistencyNapComplianceAndTemperatureConversion() {
        // High variability sleep beats -> low Baevsky stress; tight sympathetic beats -> higher stress
        let calmBeats = (0..<60).map { i in 1000.0 + Double((i % 5) * 35) }
        let tenseBeats = (0..<60).map { i in 620.0 + Double(i % 2) * 4.0 }
        let calmStress = WhoopStressCurveEngine.baevskyStressScore(rrMs: calmBeats) ?? 100
        let tenseStress = WhoopStressCurveEngine.baevskyStressScore(rrMs: tenseBeats) ?? 0
        XCTAssertLessThan(calmStress, tenseStress)

        // Wake consistency: weekday 07:00 (420m) vs weekend 09:30 (570m) -> >= 120m jet lag flagged
        let wakes: [(isWeekend: Bool, wakeMinuteOfDay: Int)] = [
            (false, 420), (false, 425), (false, 415), (false, 420), (false, 422),
            (true, 565), (true, 575),
        ]
        let wakeEval = WhoopWakeAndNapComplianceEngine.evaluateWakeConsistency(wakes)
        XCTAssertTrue(wakeEval.weekendJetLagFlagged)
        XCTAssertGreaterThanOrEqual(wakeEval.weekendDriftMinutes, 140)

        // Nap compliance: 18 min at 13:00 on normal sleep -> compliant; 45 min at 16:30 -> non-compliant
        let goodPowerNap = WhoopWakeAndNapComplianceEngine.evaluateNap(durationMin: 18, startMinuteOfDay: 13 * 60, sleepDeprived: false)
        XCTAssertTrue(goodPowerNap.compliant)
        let badLateNap = WhoopWakeAndNapComplianceEngine.evaluateNap(durationMin: 45, startMinuteOfDay: 16 * 60 + 30, sleepDeprived: false)
        XCTAssertFalse(badLateNap.compliant)
        let recoveryNap = WhoopWakeAndNapComplianceEngine.evaluateNap(durationMin: 90, startMinuteOfDay: 11 * 60, sleepDeprived: true)
        XCTAssertTrue(recoveryNap.compliant)

        // Skin temperature unit formatting (°C and °F)
        XCTAssertEqual(TemperatureUnitPreference.celsius.format(celsius: 36.5), "36.5 °C")
        XCTAssertEqual(TemperatureUnitPreference.fahrenheit.format(celsius: 36.5), "97.7 °F")
    }

    func testTwentyFourMetricTrendsUsesNaturalUnitsHoursForSleepAndWearPctForBreathingCvAndDynamicTemp() throws {
        let db = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: db)

        for d in 20...26 {
            let ds = "2026-11-\(d)"
            try db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'tst_min', 467.0)", [.text(ds)])
            try db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'deep_min', 72.0)", [.text(ds)])
            try db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'rem_min', 150.0)", [.text(ds)])
            try db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'light_min', 245.0)", [.text(ds)])
            try db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'worn_min', 1436.0)", [.text(ds)])
            try db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'brv_cv', 0.0895)", [.text(ds)])
            try db.execute("INSERT INTO metric_series (date, key, value) VALUES (?, 'skin_temp_adc', 3505.0)", [.text(ds)])
        }

        let start = ISODate("2026-11-20")!
        let end = ISODate("2026-11-26")!

        let tst = try WhoopMetricsExplorerService.loadTrend(whoopDb: db, metricId: "tst_min", startDate: start, endDate: end)
        XCTAssertEqual(tst.definition.unit, "h")
        XCTAssertEqual(tst.points.last?.value ?? 0, 467.0 / 60.0, accuracy: 0.02)

        let deep = try WhoopMetricsExplorerService.loadTrend(whoopDb: db, metricId: "deep_min", startDate: start, endDate: end)
        XCTAssertEqual(deep.definition.unit, "h")
        XCTAssertEqual(deep.points.last?.value ?? 0, 1.20, accuracy: 0.02)

        let worn = try WhoopMetricsExplorerService.loadTrend(whoopDb: db, metricId: "worn_min", startDate: start, endDate: end)
        XCTAssertEqual(worn.definition.unit, "h")
        XCTAssertEqual(worn.points.last?.value ?? 0, 1436.0 / 60.0, accuracy: 0.02)

        let brv = try WhoopMetricsExplorerService.loadTrend(whoopDb: db, metricId: "brv_cv", startDate: start, endDate: end)
        XCTAssertEqual(brv.definition.unit, "%")
        XCTAssertEqual(brv.points.last?.value ?? 0, 8.95, accuracy: 0.02)

        let tempF = try WhoopMetricsExplorerService.loadTrend(whoopDb: db, metricId: "skin_temp_adc", startDate: start, endDate: end, tempUnit: .fahrenheit)
        XCTAssertEqual(tempF.definition.unit, "°F")
    }

    func testExplorerIncludesHeartRateAndSkinTempWithIntradayBinningAndWakingPostMealPlus25mFocus() throws {
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        let fitnessDb = try Database.inMemory()

        XCTAssertTrue(WhoopMetricsExplorerService.catalogue.contains { $0.id == "heart_rate" })
        XCTAssertTrue(WhoopMetricsExplorerService.catalogue.contains { $0.id == "skin_temp" })

        let day = try XCTUnwrap(ISODate("2026-11-30"))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let bounds = try XCTUnwrap(WhoopSubstrateGates.calendarDayBounds(for: day, calendar: cal))

        // Wake at 05:02 (min 302), Meal 1 at 11:30 (min 690)
        let wakeSec = bounds.dayStartSec + 302 * 60
        try whoopDb.execute(
            "INSERT INTO day_result (day_id, algo_version, payload_json, window_json, computed_at) VALUES ('2026-11-30', 133, '{}', ?, ?)",
            [.text("{\"onset_ms\":\((bounds.dayStartSec - 7200) * 1000),\"offset_ms\":\(wakeSec * 1000)}"), .int(wakeSec)]
        )
        try fitnessDb.execute("INSERT INTO diet_meal_times (day, meal, ate_at) VALUES ('2026-11-30', 'Lunch', '11:30')")

        // Populate 1 Hz HR & skin_temp_c across 11:00..12:30 (minutes 660..750)
        // Specifically at +25m post-meal (11:55 -> min 715): HR = 84 bpm, skin_temp_c = 34.8 C
        for m in 660...750 {
            let ts = bounds.dayStartSec + Int64(m * 60 + 10)
            let bpm = (m == 715) ? 84 : 70
            let tempC = (m == 715) ? 34.8 : 34.1
            try whoopDb.execute(
                "INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr, skin_temp_c) VALUES ('', ?, ?, ?, ?, ?)",
                [.int(ts * 1000), .int(ts), .int(Int64(m)), .int(Int64(bpm)), .double(tempC)]
            )
        }

        // Verify 1m / 5m / 10m / 15m / 30m binning in Explorer
        let binned5m = try WhoopWakingPostMealEngine.loadIntradaySeries(
            whoopDb: whoopDb, on: day, binning: .m5, tempUnit: .celsius, calendar: cal
        )
        XCTAssertFalse(binned5m.buckets.isEmpty)

        // Build full Waking & Post-Meal Inspector model and focus on Lunch (11:30 -> min 690)
        let inspector = try WhoopWakingPostMealEngine.buildInspector(
            whoopDb: whoopDb, fitnessDb: fitnessDb, on: day, binning: .m1, tempUnit: .fahrenheit, calendar: cal
        )
        let mealPill = try XCTUnwrap(inspector.events.mealMarkers.first)
        let focused = inspector.focusing(onEvent: mealPill, resolution: .m1)

        // Window spans 1 hour around 11:30 (11:15..12:14 -> 60 1m buckets) and locks scrubber at +25 min (11:55 -> min 715)!
        XCTAssertEqual(focused.visibleBuckets.count, 60)
        let selectedBucket = try XCTUnwrap(focused.selectedBucket)
        XCTAssertEqual(selectedBucket.startMinuteOfDay, 715)
        XCTAssertEqual(selectedBucket.avgHrBpm ?? 0, 84, accuracy: 0.5)
        XCTAssertEqual(selectedBucket.avgTempDisplay ?? 0, 34.8 * 9.0 / 5.0 + 32.0, accuracy: 0.1)
    }
}
