import XCTest
@testable import FitnessCore

final class WhoopWorkoutAndHiitTests: XCTestCase {
    func testLiveWorkoutSessionSetTimestampCorrelationZoneThrottleAndEditableEndTs() throws {
        let fitnessDb = try Database.inMemory()
        let service = WorkoutSessionService(fitnessDb: fitnessDb)
        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [110, 130, 150, 170, 185], maxHrBpm: 195)
        let day = try XCTUnwrap(ISODate("2026-11-27"))

        // Start session -> emits 0x03 realtime HR ON
        let started = try service.startSession(id: "sess-1", performedOn: day, kind: .lifting, sport: "Strength", startTs: 1_000, profile: .gen5)
        let startFrame = try XCTUnwrap(WhoopFraming.parseFrame(started.toggleHrFrame, profile: .gen5))
        XCTAssertEqual(startFrame.opcode, WhoopCmd.toggleRealtimeHr)
        XCTAssertEqual(startFrame.body.first, 0x01)

        // Log 2 sets of Bench Press stamped at t=1200 and t=1400
        let logger = LogSets(fitnessDb)
        _ = try logger.logSets(
            .named("Barbell Bench Press", muscle: "Chest"),
            on: day,
            sets: [
                SetEntry(weightKg: 80, reps: 8, loggedAtTs: 1_200),
                SetEntry(weightKg: 80, reps: 8, loggedAtTs: 1_400),
            ],
            sessionId: "sess-1"
        )

        // Build synthetic 1 Hz HR stream: 1000..3600 active lifting (115..158 bpm), 3601..7000 forgot-to-stop sitting (62 bpm)
        var hrSamples: [(tsSec: Int64, bpm: Int)] = []
        for t in 1_000...7_000 {
            let bpm: Int
            if t >= 1_170 && t <= 1_460 {
                bpm = 154 // During Bench Press window
            } else if t <= 3_600 {
                bpm = 124 // Zone 1-2 between exercises
            } else {
                bpm = 62  // Forgot to stop workout!
            }
            hrSamples.append((Int64(t), bpm))
        }

        // Finish late at t=7000 -> emits 0x03 realtime HR OFF
        let finishedLate = try service.finishSession(id: "sess-1", endTs: 7_000, hrSamples: hrSamples, zones: zones, rhr: 50, isFemale: false, profile: .gen5)
        let stopFrame = try XCTUnwrap(WhoopFraming.parseFrame(finishedLate.toggleHrFrame, profile: .gen5))
        XCTAssertEqual(stopFrame.opcode, WhoopCmd.toggleRealtimeHr)
        XCTAssertEqual(stopFrame.body.first, 0x00)
        XCTAssertLessThan(try XCTUnwrap(finishedLate.session.avgHr), 100) // dragged down by 3601..7000 sitting

        // Edit end_ts in place back to 3600 -> recomputes avgHr & zone seconds strictly over 1000..3600!
        let corrected = try service.updateSession(
            id: "sess-1",
            performedOn: day,
            kind: .lifting,
            sport: "Push Hypertrophy",
            startTs: 1_000,
            endTs: 3_600,
            longEnduranceExempt: false,
            notes: "Trimmed post-gym commute",
            hrSamples: hrSamples,
            zones: zones,
            rhr: 50,
            isFemale: false
        )
        XCTAssertGreaterThan(try XCTUnwrap(corrected.avgHr), 120)
        XCTAssertEqual(corrected.sport, "Push Hypertrophy")

        // Per-exercise HR correlation from set timestamps
        let loggedSets = try logger.sets(on: day)
        let exerciseSummaries = WorkoutSessionService.correlateExerciseHeartRates(sets: loggedSets, hrSamples: hrSamples, zones: zones)
        XCTAssertEqual(exerciseSummaries.count, 1)
        XCTAssertEqual(exerciseSummaries[0].exerciseName, "Barbell Bench Press")
        XCTAssertEqual(exerciseSummaries[0].peakHr, 154)
        XCTAssertGreaterThan(exerciseSummaries[0].avgHr ?? 0, 150)

        // Throttled zone notification check (LiveContainer-safe, no ActivityKit)
        var throttle = WorkoutZoneNotificationThrottle(minIntervalSec: 30)
        XCTAssertNotNil(throttle.onBpmSample(tsSec: 1_000, bpm: 135, zones: zones)) // Zone 2 initial
        XCTAssertNil(throttle.onBpmSample(tsSec: 1_010, bpm: 155, zones: zones))    // Zone 3 within 30s throttle -> suppressed
        XCTAssertNotNil(throttle.onBpmSample(tsSec: 1_035, bpm: 155, zones: zones)) // Zone 3 after 35s -> fires!
    }

    func testDualModeHiitTimeAndHrThresholdHapticsWith10sHysteresis() throws {
        // 1) HR-Threshold mode on Gen5 (`0x13` runHapticPatternMaverick)
        let hrPreset = HiitPreset(id: "hr-1", name: "VO2 Peak/Recover", mode: .hrThreshold,
                                  workSec: 60, restSec: 60, rounds: 2, highBpm: 172, lowBpm: 130)
        var engine = DualModeHiitEngine(preset: hrPreset, profile: .gen5, startSec: 1_000)
        XCTAssertEqual(engine.phase, .workOrPushUpper)

        // Reaching 173 bpm at t=1040 -> emits Gen5 0x13 buzz and switches to recovery!
        let hitHigh = engine.ingestHeartRate(tsSec: 1_040, bpm: 173)
        XCTAssertEqual(hitHigh.count, 1)
        let buzz1 = try XCTUnwrap(WhoopFraming.parseFrame(hitHigh[0], profile: .gen5))
        XCTAssertEqual(buzz1.opcode, WhoopCmd.runHapticPatternMaverick) // 0x13
        XCTAssertEqual(engine.phase, .restOrRecoverLower)

        // Rapid artifact drop to 128 bpm only 4 seconds later (t=1044 < 10s hysteresis) -> MUST NOT buzz!
        let suppressed = engine.ingestHeartRate(tsSec: 1_044, bpm: 128)
        XCTAssertTrue(suppressed.isEmpty)
        XCTAssertEqual(engine.phase, .restOrRecoverLower)

        // Sustained drop <= 130 bpm at t=1095 (>= 10s after 1040) -> emits buzz & starts Round 2!
        let recovered = engine.ingestHeartRate(tsSec: 1_095, bpm: 129)
        XCTAssertEqual(recovered.count, 1)
        XCTAssertEqual(engine.currentRound, 2)
        XCTAssertEqual(engine.phase, .workOrPushUpper)

        // 2) Time-Interval mode on Gen4 (`0x4F` runHapticsPattern)
        let timePreset = HiitPreset(id: "t-1", name: "30/30", mode: .time, workSec: 30, restSec: 30, rounds: 1)
        var timeEngine = DualModeHiitEngine(preset: timePreset, profile: .gen4, startSec: 2_000)
        let workDone = timeEngine.tick(nowSec: 2_030)
        XCTAssertEqual(workDone.count, 1)
        let gen4Buzz = try XCTUnwrap(WhoopFraming.parseFrame(workDone[0], profile: .gen4))
        XCTAssertEqual(gen4Buzz.opcode, WhoopCmd.runHapticsPattern) // 0x4F

        // 3) HR-Threshold Total-Duration mode (e.g. 20 min = 1200s regardless of rounds)
        let durPreset = HiitPreset(id: "hr-dur", name: "20m HR Threshold", mode: .hrThreshold,
                                   hrGoalMode: .totalDuration, rounds: 1, totalDurationSec: 1_200,
                                   highBpm: 170, lowBpm: 130)
        var durEngine = DualModeHiitEngine(preset: durPreset, profile: .gen5, startSec: 3_000)
        _ = durEngine.ingestHeartRate(tsSec: 3_060, bpm: 172) // push -> recover
        _ = durEngine.ingestHeartRate(tsSec: 3_120, bpm: 128) // recover -> round 2 (must NOT stop at round 1!)
        XCTAssertEqual(durEngine.currentRound, 2)
        XCTAssertEqual(durEngine.phase, .workOrPushUpper)
        let capBuzz = durEngine.checkHrDurationCap(nowSec: 4_200) // 1200s elapsed -> completes!
        XCTAssertEqual(capBuzz.count, 1)
        XCTAssertEqual(durEngine.phase, .completed)

        // 4) HR-Threshold Open (∞) mode (runs unlimited rounds until manually stopped)
        let openPreset = HiitPreset(id: "hr-open", name: "Open HR Threshold", mode: .hrThreshold,
                                    hrGoalMode: .openUnlimited, rounds: 1, highBpm: 170, lowBpm: 130)
        var openEngine = DualModeHiitEngine(preset: openPreset, profile: .gen5, startSec: 5_000)
        _ = openEngine.ingestHeartRate(tsSec: 5_030, bpm: 171)
        _ = openEngine.ingestHeartRate(tsSec: 5_060, bpm: 125)
        _ = openEngine.ingestHeartRate(tsSec: 5_090, bpm: 172)
        _ = openEngine.ingestHeartRate(tsSec: 5_120, bpm: 126)
        XCTAssertEqual(openEngine.currentRound, 3)
        XCTAssertNotEqual(openEngine.phase, .completed)
    }

    func testAutoWorkoutDetectorPhase2CardiacOnsetBypassSavedOverlapAndEditableAccept() throws {
        // Stationary-wrist bike workout:
        // t = 0..299: baseline pre-workout HR = 85 bpm, low wrist motion (0.04g)
        // t = 300..1600 (21.6 min): elevated HR = 152 bpm (>= floor), wrist motion still low (0.05g < 0.15g),
        //   BUT 3-min onset rise = 152 - 85 = +67 bpm >= +25 bpm -> MUST BE DETECTED!
        // t = 2500..3500: elevated HR = 155 bpm overlapping a SavedWorkoutSpan(2400..3600) -> MUST BE SUPPRESSED!
        var ts: [Int64] = []
        var hr: [Int] = []
        var motion: [Double?] = []
        for t in 0...3_700 {
            ts.append(Int64(10_000 + t))
            if t < 300 {
                hr.append(85)
                motion.append(0.04)
            } else if t <= 1_600 {
                hr.append(152)
                motion.append(0.05) // stationary handlebars!
            } else if t >= 2_500 && t <= 3_500 {
                hr.append(155)
                motion.append(0.25)
            } else {
                hr.append(78)
                motion.append(0.03)
            }
        }

        let detected = WhoopAutoWorkoutDetector.detect(
            dayId: "2026-11-27",
            tsSec: ts,
            hr: hr,
            motionIntensityG: motion,
            rhr: 52,
            maxHr: 190,
            savedSpans: [WhoopSavedWorkoutSpan(startSec: 12_400, endSec: 13_600)]
        )
        XCTAssertEqual(detected.count, 1)
        XCTAssertEqual(detected[0].startSec, 10_300)
        XCTAssertEqual(detected[0].endSec, 11_600)

        // Queue into WhoopAnalyticsStore and accept with edited sport & endTs into fitnessDb!
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        let fitnessDb = try Database.inMemory()
        let analyticsStore = WhoopAnalyticsStore(whoopDb)
        let sessionService = WorkoutSessionService(fitnessDb: fitnessDb)

        try WhoopAutoWorkoutDetector.queueProposals(detected, into: analyticsStore, nowSec: 20_000)
        let pending = try analyticsStore.activityProposals(status: "pending")
        XCTAssertEqual(pending.count, 1)

        let created = try sessionService.acceptWorkoutProposal(
            proposalId: pending[0].id,
            analyticsStore: analyticsStore,
            editedStartTs: 10_300,
            editedEndTs: 11_500,
            kind: .intervals,
            sport: "Indoor Cycling",
            notes: "Accepted & trimmed cooldown",
            zones: WhoopReadinessAndStrainEngine.trainingZones(ageYears: 30)
        )
        XCTAssertEqual(created.sport, "Indoor Cycling")
        XCTAssertEqual(created.endTs, 11_500)
        XCTAssertEqual(try analyticsStore.activityProposals(status: "accepted").count, 1)
    }

    func testDailyWorkoutHistoryServiceLoadsExercisesTimestampsHrCurveAndZonesForSelectedDate() throws {
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)

        let day = try XCTUnwrap(ISODate("2026-11-26"))
        let logger = LogSets(fitnessDb)
        _ = try logger.logSets(
            .named("Barbell Bench Press", muscle: "Chest"),
            on: day,
            sets: [
                SetEntry(weightKg: 80, reps: 10, loggedAtTs: 1_795_650_000),
                SetEntry(weightKg: 82.5, reps: 8, loggedAtTs: 1_795_650_180),
            ]
        )
        _ = try logger.logSets(
            .named("Seated Row", muscle: "Back"),
            on: day,
            sets: [
                SetEntry(weightKg: 70, reps: 12, loggedAtTs: 1_795_650_600),
            ]
        )

        for s in 0...900 {
            let ts = Int64(1_795_649_950 + s)
            let bpm = s < 400 ? 138 : 162
            try whoopDb.execute(
                "INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, ?)",
                [.int(ts * 1000), .int(ts), .int(Int64(s + 1)), .int(Int64(bpm))]
            )
        }

        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [105, 125, 145, 160, 178], maxHrBpm: 192)
        let historySvc = DailyWorkoutHistoryService(fitnessDb: fitnessDb)
        let dates = try historySvc.availableDates()
        XCTAssertEqual(dates, [day])

        let sessions = try historySvc.sessions(on: day, whoopDb: whoopDb, zones: zones)
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions[0].exercises.map(\.exerciseName), ["Barbell Bench Press", "Seated Row"])
        XCTAssertFalse(sessions[0].hrPoints.isEmpty)
        XCTAssertEqual(sessions[0].zoneRows.count, 6)
        XCTAssertGreaterThan(sessions[0].zoneRows.reduce(0) { $0 + $1.minutes }, 0)

        let emptyDay = try XCTUnwrap(ISODate("2026-11-25"))
        XCTAssertTrue(try historySvc.sessions(on: emptyDay, whoopDb: whoopDb, zones: zones).isEmpty)
    }

    func testHistoryNumbersEachExerciseByCompletionTimeAndPinsItOnTheHrCurve() throws {
        let fitnessDb = try Database.inMemory()
        let whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        let day = try XCTUnwrap(ISODate("2026-11-26"))
        let base: Int64 = 1_795_650_000
        let logger = LogSets(fitnessDb)
        // Bench starts first but its last set (+900) lands after Row's only set (+300), so Row is exercise 1.
        _ = try logger.logSets(.named("Bench", muscle: "Chest"), on: day, sets: [SetEntry(weightKg: 80, reps: 10, loggedAtTs: base + 10)])
        _ = try logger.logSets(.named("Row", muscle: "Back"), on: day, sets: [SetEntry(weightKg: 70, reps: 12, loggedAtTs: base + 300)])
        _ = try logger.logSets(.named("Bench", muscle: "Chest"), on: day, sets: [SetEntry(weightKg: 80, reps: 8, loggedAtTs: base + 900)])
        for s in 0...1_000 {
            let ts = base - 50 + Int64(s)
            try whoopDb.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, 140)",
                                [.int(ts * 1000), .int(ts), .int(Int64(s + 1))])
        }
        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [105, 125, 145, 160, 178], maxHrBpm: 192)

        let session = try XCTUnwrap(try DailyWorkoutHistoryService(fitnessDb: fitnessDb).sessions(on: day, whoopDb: whoopDb, zones: zones).first)

        XCTAssertEqual(session.exercises.map(\.exerciseName), ["Row", "Bench"])
        XCTAssertEqual(session.exercises.map(\.number), [1, 2])
        XCTAssertEqual(session.pins.map(\.number), [1, 2])
        XCTAssertEqual(session.pins.map(\.tsSec), [base + 300, base + 900])
        let indexes = session.pins.compactMap(\.pointIndex)
        XCTAssertEqual(indexes.count, 2)
        XCTAssertLessThan(indexes[0], indexes[1])
    }

    func testOldWorkoutsWithoutTimestampsShowNoPinsAndNoNumbers() throws {
        let fitnessDb = try Database.inMemory()
        let day = try XCTUnwrap(ISODate("2025-03-04"))
        _ = try LogSets(fitnessDb).logSets(.named("Bench", muscle: "Chest"), on: day, sets: [SetEntry(weightKg: 80, reps: 10)])

        let session = try XCTUnwrap(try DailyWorkoutHistoryService(fitnessDb: fitnessDb).sessions(on: day, whoopDb: nil, zones: WhoopTrainingZones(source: "manual", boundsBpm: [105, 125, 145, 160, 178], maxHrBpm: 192)).first)

        XCTAssertTrue(session.pins.isEmpty)
        XCTAssertEqual(session.exercises.map(\.number), [nil])
    }

    func testTimedHoldRunsPrepThenHoldForEachSetWithAStrapBuzzAtEveryTransition() throws {
        let preset = HiitPreset(id: "hold", name: "Cobra 4 × 30", mode: .hold, workSec: 30, rounds: 4, prepSec: 20)
        var engine = DualModeHiitEngine(preset: preset, profile: .gen5, startSec: 5_000)
        XCTAssertEqual(engine.phase, .prep)

        XCTAssertTrue(engine.tick(nowSec: 5_019).isEmpty)
        XCTAssertEqual(engine.tick(nowSec: 5_020).count, 1)
        XCTAssertEqual(engine.phase, .workOrPushUpper)
        XCTAssertTrue(engine.tick(nowSec: 5_049).isEmpty)
        XCTAssertEqual(engine.tick(nowSec: 5_050).count, 1)
        XCTAssertEqual(engine.phase, .prep)
        XCTAssertEqual(engine.currentRound, 2)

        var buzzes = 2
        var now: Int64 = 5_050
        while engine.phase != .completed {
            now += 1
            buzzes += engine.tick(nowSec: now).count
        }
        XCTAssertEqual(engine.currentRound, 4)
        // prep -> hold 4 times, hold -> next prep 3 times, final hold end once
        XCTAssertEqual(buzzes, 8)
        XCTAssertTrue(engine.tick(nowSec: now + 100).isEmpty)
    }

    func testHiitPresetsSavedBeforeTimedHoldStillLoadWithTheDefaultPrep() throws {
        let old = #"{"id":"x","name":"Old","mode":"time","hrGoalMode":"fixed_rounds","workSec":30,"restSec":30,"rounds":4,"totalDurationSec":1200,"highBpm":170,"lowBpm":130,"position":1}"#
        let preset = try JSONDecoder().decode(HiitPreset.self, from: Data(old.utf8))

        XCTAssertEqual(preset.prepSec, 20)
        XCTAssertEqual(preset.mode, .time)
        let hold = HiitPreset(id: "h", name: "Hold", mode: .hold, workSec: 30, rounds: 4, prepSec: 15)
        XCTAssertEqual(try JSONDecoder().decode(HiitPreset.self, from: JSONEncoder().encode(hold)), hold)
    }

    func testLastUsedHiitSettingsPersistAcrossReopenAndEditingPresetUpdatesInPlace() throws {
        let db = try Database.inMemory()
        let store = AppDefaultsStore(db)

        let lastUsed = HiitPreset(
            id: "last-used",
            name: "Last Used",
            mode: .time,
            hrGoalMode: .fixedRounds,
            workSec: 10,
            restSec: 10,
            rounds: 6,
            totalDurationSec: 600,
            highBpm: 164,
            lowBpm: 122
        )
        try store.saveLastUsedHiitSettings(lastUsed)
        let loaded = try XCTUnwrap(try store.lastUsedHiitSettings())
        XCTAssertEqual(loaded.mode, .time)
        XCTAssertEqual(loaded.workSec, 10)
        XCTAssertEqual(loaded.restSec, 10)
        XCTAssertEqual(loaded.rounds, 6)
        XCTAssertEqual(loaded.highBpm, 164)
        XCTAssertEqual(loaded.lowBpm, 122)

        let preset = HiitPreset(id: "p-1", name: "4x4", mode: .time, workSec: 240, restSec: 180, rounds: 4, highBpm: 170, lowBpm: 130, position: 1)
        try store.upsertHiitPreset(preset)
        let edited = HiitPreset(id: "p-1", name: "Edited 30/30", mode: .time, workSec: 30, restSec: 30, rounds: 8, highBpm: 166, lowBpm: 124, position: 1)
        try store.upsertHiitPreset(edited)

        let all = try store.hiitPresets()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].name, "Edited 30/30")
        XCTAssertEqual(all[0].workSec, 30)
        XCTAssertEqual(all[0].rounds, 8)
    }

    func testLiveWorkoutHeroPresentationAnd15sOrZoneShiftLockScreenNotification() throws {
        let zones = WhoopTrainingZones(source: "manual", boundsBpm: [100, 120, 140, 160, 175], maxHrBpm: 190)

        // Check dynamic color roles across all 6 zones (Z0..Z5)
        XCTAssertEqual(LiveWorkoutHeroPresentation.zoneThemeRole(forZone: 0), .neutralGrey)
        XCTAssertEqual(LiveWorkoutHeroPresentation.zoneThemeRole(forZone: 1), .blue)
        XCTAssertEqual(LiveWorkoutHeroPresentation.zoneThemeRole(forZone: 2), .emeraldGreen)
        XCTAssertEqual(LiveWorkoutHeroPresentation.zoneThemeRole(forZone: 3), .amber)
        XCTAssertEqual(LiveWorkoutHeroPresentation.zoneThemeRole(forZone: 4), .orange)
        XCTAssertEqual(LiveWorkoutHeroPresentation.zoneThemeRole(forZone: 5), .crimson)

        let heroZ2 = LiveWorkoutHeroPresentation.build(
            bpm: 128,
            zones: zones,
            elapsedSec: 1930, // 32:10
            weeklyZone2DoneMin: 12,
            weeklyZone2TargetMin: 150,
            weeklyZone45DoneMin: 8,
            weeklyZone45TargetMin: 50,
            sessionZone2Sec: 720, // +12m in this live session -> 24m total
            sessionZone45Sec: 120,
            activeMode: .generalHealth
        )
        XCTAssertEqual(heroZ2.bpmText, "128")
        XCTAssertEqual(heroZ2.zoneBannerText, "ZONE 2 · AEROBIC")
        XCTAssertEqual(heroZ2.themeRole, .emeraldGreen)
        XCTAssertEqual(heroZ2.elapsedText, "32:10")
        XCTAssertEqual(heroZ2.targetProgressText, "Zone 2: 24 min elapsed · target 150 min")
        XCTAssertEqual(heroZ2.lockScreenTitle, "🟢 128 BPM — ZONE 2 (AEROBIC)")
        XCTAssertEqual(heroZ2.lockScreenSubtitle, "Target: 24/150m · Elapsed 32:10")

        // Throttler: immediate on first sample, suppressed <15s in same zone, immediate on zone transition, refreshed at +15s
        var throttler = LiveWorkoutLockScreenThrottler(refreshIntervalSec: 15)
        let both = ZoneChangeAlerts(vibrate: true, wakeScreen: true)
        let first = throttler.evaluate(tsSec: 1_000, zoneIndex: 2, alerts: both)
        XCTAssertTrue(first.shouldPublish)
        XCTAssertFalse(first.playAlertSound)

        let sixSecSameZone = throttler.evaluate(tsSec: 1_006, zoneIndex: 2, alerts: both)
        XCTAssertFalse(sixSecSameZone.shouldPublish)

        let eightSecZoneShift = throttler.evaluate(tsSec: 1_008, zoneIndex: 4, alerts: both)
        XCTAssertTrue(eightSecZoneShift.shouldPublish)
        XCTAssertTrue(eightSecZoneShift.playAlertSound)

        let heroZ4 = LiveWorkoutHeroPresentation.build(
            bpm: 162,
            zones: zones,
            elapsedSec: 1938,
            weeklyZone2DoneMin: 24,
            weeklyZone2TargetMin: 150,
            weeklyZone45DoneMin: 10,
            weeklyZone45TargetMin: 50,
            sessionZone2Sec: 720,
            sessionZone45Sec: 128,
            activeMode: .generalHealth
        )
        XCTAssertEqual(heroZ4.lockScreenTitle, "🟠 162 BPM — ZONE 4 (THRESHOLD)")
        XCTAssertEqual(heroZ4.themeRole, .orange)

        let fourteenSecAfterShift = throttler.evaluate(tsSec: 1_022, zoneIndex: 4)
        XCTAssertFalse(fourteenSecAfterShift.shouldPublish)

        let fifteenSecAfterShift = throttler.evaluate(tsSec: 1_023, zoneIndex: 4)
        XCTAssertTrue(fifteenSecAfterShift.shouldPublish)
        XCTAssertFalse(fifteenSecAfterShift.playAlertSound)
    }
}
