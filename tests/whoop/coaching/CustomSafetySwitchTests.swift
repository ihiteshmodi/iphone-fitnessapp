import XCTest
@testable import FitnessCore

/// Custom mode safety switches from custom-mode.feature.
final class CustomSafetySwitchTests: XCTestCase {
    /// A week where every check has something to say.
    private func badWeek(_ switches: Set<CustomSafetySwitch>, mode: WhoopCoachingMode = .custom, ceiling: Int = 140) -> WhoopCoachingEvaluation {
        WhoopCoachingEngine.evaluate(WhoopCoachingInput(
            mode: mode,
            vo2Limiter: .anaerobicBattery,
            readinessScore: 20,
            consecutiveRedDays: 3,
            caffeineCompliant: false,
            zoneSlots: CustomModeSettings.starting.slots,
            weeklyFirstSlotMin: 30,
            weeklySecondSlotMin: 45,
            weeklyTotalCardioMin: 500,
            priorWeekCardioMin: 100,
            sameDayCardioLiftingGapHours: 1,
            backToBackHardDays: true,
            recentCardioSessions: [
                WhoopLoggedCardioSummary(kind: .easyCardio, durationMin: 30, avgHr: 146),
                WhoopLoggedCardioSummary(kind: .longEndurance, durationMin: 120, avgHr: 152, longEnduranceExempt: true),
            ],
            daysSinceLongEndurance: 1,
            hrvDropPctVsBaseline: 40,
            consecutiveCardioRestDays: 3,
            todaySteps: 3_000,
            trainingBlockWeek: 6,
            hasEnoughTrainingData: true,
            intervalNearHeavyLegDay: true,
            customSwitches: switches,
            customGrayCeilingBpm: ceiling
        ))
    }

    func testAllOffShowsNoWarningsNoNotesAndNoDeload() {
        let off = badWeek([])

        XCTAssertEqual(off.coachingNotes, [])
        XCTAssertEqual(off.grayZoneSessionCount, 0)
        XCTAssertFalse(off.deloadRecommended)
        XCTAssertFalse(off.keepNormalStrainOverride)
        XCTAssertFalse(off.weeklyProgressionExceeded)
        XCTAssertFalse(off.spacingViolation)
        XCTAssertFalse(off.sameDayInterferenceWarning)
        XCTAssertNotEqual(off.loadSpacingStatus, .warning)
        XCTAssertNotEqual(off.intervalLegStatus, .warning)
        XCTAssertFalse(off.vo2WeeklyHighIntensityMet)
        XCTAssertFalse(off.weeklyCardioCeilingExceeded)
        XCTAssertFalse(off.plasmaVolumeDropWarning)
        XCTAssertFalse(off.strictCaffeineViolation)
        XCTAssertEqual(off.reboundStage, .inactive)
        XCTAssertNil(off.stepAdjustedEasyCardioMin)
        XCTAssertEqual(off.microcycleVolumeMultiplier, 1.0)
        XCTAssertEqual(off.customChecks, [])
    }

    func testTheGrayZoneSwitchCountsAboveItsOwnCeiling() {
        let on = badWeek([.grayZone])
        XCTAssertEqual(on.grayZoneCeilingBpm, 140)
        XCTAssertEqual(on.grayZoneSessionCount, 2)
        XCTAssertEqual(on.coachingNotes.count, 1)
        XCTAssertEqual(badWeek([.grayZone, .longRunExempt]).grayZoneSessionCount, 1)
        XCTAssertEqual(badWeek([.grayZone], ceiling: 150).grayZoneSessionCount, 1)
        XCTAssertEqual(badWeek([.longRunExempt]).grayZoneSessionCount, 0)
    }

    func testEachSwitchTurnsOnItsOwnCheck() {
        XCTAssertTrue(badWeek([.splitAndCap]).weeklyProgressionExceeded)
        let spacing = badWeek([.loadSpacing])
        XCTAssertTrue(spacing.spacingViolation)
        XCTAssertEqual(spacing.loadSpacingStatus, .warning)
        XCTAssertEqual(badWeek([.intervalLegs]).intervalLegStatus, .warning)
        XCTAssertTrue(badWeek([.redRecovery]).deloadRecommended)
        XCTAssertTrue(badWeek([.highIntensity]).vo2WeeklyHighIntensityMet, "45 of Slot 2's 30 min")
        XCTAssertTrue(badWeek([.aerobicCeiling]).weeklyCardioCeilingExceeded)
        XCTAssertEqual(badWeek([.limiterSplit]).intensitySplitTarget,
                       WhoopIntensitySplit(easyPct: 60, moderateOrAnaerobicPct: 30, hardOrSprintPct: 10))
        XCTAssertEqual(badWeek([.hrvRebound]).reboundStage, .day1StimulusConfirmed)
        XCTAssertTrue(badWeek([.restFlush]).plasmaVolumeDropWarning)
        XCTAssertEqual(badWeek([.stepScaled]).stepAdjustedEasyCardioMin, 40)
        XCTAssertTrue(badWeek([.caffeine]).strictCaffeineViolation)
    }

    func testTheThreeWeekCycleOnlySuggestsHalfVolume() {
        let weekThree = badWeek([.threeWeekCycle])

        XCTAssertEqual(weekThree.microcycleVolumeMultiplier, 0.5)
        XCTAssertTrue(weekThree.deloadRecommended)
        XCTAssertEqual(weekThree.slots, CustomModeSettings.starting.slots)
        XCTAssertFalse(weekThree.keepNormalStrainOverride)
    }

    func testBuiltInModesIgnoreTheCustomSwitches() {
        for mode in WhoopCoachingMode.allCases where mode != .custom {
            XCTAssertEqual(badWeek(Set(CustomSafetySwitch.allCases), mode: mode, ceiling: 100), badWeek([], mode: mode), "\(mode)")
        }
    }

    func testEverySwitchBelongsToOneBuiltInModesGroup() {
        XCTAssertEqual(CustomSafetySwitch.Group.allCases.flatMap(\.switches), CustomSafetySwitch.allCases)
    }

    func testSwitchesStartOffAndSurviveSavingProfileAndDefaults() throws {
        let db = try Database.inMemory()
        let store = AppDefaultsStore(db)
        XCTAssertEqual(try store.customMode().switches, [])
        XCTAssertEqual(try store.customMode().grayZoneCeilingBpm, 140)

        var custom = try store.customMode()
        custom.switches = [.grayZone, .caffeine]
        custom.grayZoneCeilingBpm = 135
        try store.saveCustomMode(custom)
        try store.save(AppDefaultsSnapshot())

        XCTAssertEqual(try store.customMode(), custom)
    }

    func testACeilingOutsideTheRangeIsRefused() throws {
        let store = AppDefaultsStore(try Database.inMemory())
        var custom = CustomModeSettings.starting
        custom.grayZoneCeilingBpm = 60

        XCTAssertThrowsError(try store.saveCustomMode(custom)) {
            XCTAssertEqual(($0 as? ValidationError)?.message, "Gray-zone ceiling must be 80 to 220 bpm")
        }
    }

    func testTheDashboardUsesTheSavedSwitchesAndKeepsTargets() throws {
        let fitnessDb = try Database.inMemory()
        let store = AppDefaultsStore(fitnessDb)
        var custom = try store.customMode()
        custom.switches = Set(CustomSafetySwitch.allCases)
        try store.saveCustomMode(custom)
        var defaults = try store.load()
        defaults.whoopCoachingMode = .custom
        try store.save(defaults)

        let evaluation = try WhoopDashboardPresenter.build(whoopDb: nil, fitnessDb: fitnessDb, on: ISODate("2026-12-16")!).coaching.evaluation

        XCTAssertEqual(evaluation.customChecks, Set(CustomSafetySwitch.allCases))
        XCTAssertEqual(evaluation.slots, CustomModeSettings.starting.slots)
    }
}
