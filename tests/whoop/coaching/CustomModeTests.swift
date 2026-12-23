import XCTest
@testable import FitnessCore

/// Scenarios from custom-mode.feature.
final class CustomModeTests: XCTestCase {
    private var fitnessDb: Database!
    private var whoopDb: Database!
    private var store: AppDefaultsStore!
    private let day = ISODate("2026-12-16")!
    private let bounds = [100, 120, 140, 160, 175]

    override func setUpWithError() throws {
        fitnessDb = try Database.inMemory()
        whoopDb = try Database(path: ":memory:")
        try WhoopSubstrateSchema.apply(to: whoopDb)
        store = AppDefaultsStore(fitnessDb)
        var defaults = AppDefaultsSnapshot()
        defaults.manualHrZoneBounds = bounds
        try store.save(defaults)
    }

    private func slots(_ from1: Int, _ to1: Int, _ target1: Int, _ from2: Int, _ to2: Int, _ target2: Int) -> ZoneSlots {
        ZoneSlots(first: ZoneSlot(position: .first, zoneRange: from1...to1, weeklyTargetMinutes: target1),
                  second: ZoneSlot(position: .second, zoneRange: from2...to2, weeklyTargetMinutes: target2))
    }

    private func setMode(_ mode: WhoopCoachingMode) throws {
        var defaults = try store.load()
        defaults.whoopCoachingMode = mode
        try store.save(defaults)
    }

    private func dashboard() throws -> WhoopDashboardSnapshot {
        try WhoopDashboardPresenter.build(whoopDb: whoopDb, fitnessDb: fitnessDb, on: day)
    }

    /// One strap sample a second at a steady heart rate, starting `minute` minutes after 12:00 on the day.
    @discardableResult
    private func strap(fromMinute: Int, minutes: Int, bpm: Int) throws -> Int64 {
        let start = try XCTUnwrap(WhoopSubstrateGates.calendarDayBounds(for: day)).dayStartSec + 43_200 + Int64(fromMinute * 60)
        for ts in start..<(start + Int64(minutes * 60)) {
            try whoopDb.execute("INSERT INTO decoded_onehz (device_id, ts_ms, rec_ts, counter, hr) VALUES ('', ?, ?, ?, ?)",
                                [.int(ts * 1000), .int(ts), .int(ts), .int(Int64(bpm))])
        }
        return start
    }

    func testCustomStartsAtZones2And3For180AndZones4And5For30() throws {
        XCTAssertEqual(try store.customMode().slots, slots(2, 3, 180, 4, 5, 30))
    }

    func testPresets() {
        XCTAssertEqual(CustomModeSettings.Preset.allCases.map(\.title), ["Max Cardiovascular Health", "Full Optimization"])
        XCTAssertEqual(CustomModeSettings.Preset.maxCardiovascularHealth.slots, slots(2, 2, 150, 4, 5, 30))
        XCTAssertEqual(CustomModeSettings.Preset.fullOptimization.slots, slots(1, 3, 300, 4, 5, 60))
    }

    func testABadSetupIsRefusedAndTheSavedOneKept() throws {
        let saved = CustomModeSettings(slots: slots(1, 3, 300, 4, 5, 60))
        try store.saveCustomMode(saved)
        let rows: [(ZoneSlots, String)] = [
            (slots(2, 3, 0, 4, 5, 30), "Target must be 1 to 2000 minutes"),
            (slots(2, 3, 180, 4, 5, 2001), "Target must be 1 to 2000 minutes"),
            (slots(1, 3, 180, 3, 5, 30), "The two slots cannot share a zone"),
        ]
        for (bad, message) in rows {
            XCTAssertThrowsError(try store.saveCustomMode(CustomModeSettings(slots: bad))) {
                XCTAssertEqual(($0 as? ValidationError)?.message, message)
            }
        }
        XCTAssertEqual(try store.customMode(), saved)
    }

    func testTheFormRefusesAReversedRangeOrAMissingTarget() {
        let rows: [(Int, Int, String, String)] = [
            (3, 2, "150", "From-zone cannot be above to-zone"),
            (2, 3, "", "Target must be 1 to 2000 minutes"),
            (2, 3, "1.5", "Target must be 1 to 2000 minutes"),
        ]
        for (from, to, target, message) in rows {
            XCTAssertThrowsError(try CustomModeSettings.slot(.first, from: from, to: to, targetText: target)) {
                XCTAssertEqual(($0 as? ValidationError)?.message, message)
            }
        }
        XCTAssertEqual(try CustomModeSettings.slot(.second, from: 4, to: 5, targetText: " 2000 "),
                       ZoneSlot(position: .second, zoneRange: 4...5, weeklyTargetMinutes: 2000))
    }

    func testTheSetupIsRememberedWhenSwitchingModesAndBuiltInModesStay150And50() throws {
        let custom = slots(1, 3, 300, 4, 5, 60)
        try store.saveCustomMode(CustomModeSettings(slots: custom))
        try setMode(.custom)
        XCTAssertEqual(try dashboard().coaching.evaluation.slots, custom)

        try setMode(.generalHealth)

        let health = try dashboard()
        XCTAssertEqual(health.coaching.evaluation.slots, .builtIn)
        XCTAssertEqual(health.coaching.evaluationsByMode[.custom]?.slots, custom)
        for mode in WhoopCoachingMode.allCases where mode != .custom {
            XCTAssertEqual(health.coaching.evaluationsByMode[mode]?.slots, .builtIn, "\(mode)")
        }
    }

    func testCardsAndProgressUseTheSlotTitleRangeAndTarget() throws {
        try store.saveCustomMode(CustomModeSettings(slots: slots(1, 3, 300, 4, 5, 60)))
        try setMode(.custom)
        let start = try strap(fromMinute: 0, minutes: 10, bpm: 110)
        try strap(fromMinute: 10, minutes: 32, bpm: 150)
        let service = WorkoutSessionService(fitnessDb: fitnessDb)
        try service.startSession(id: "ride", performedOn: day, kind: .easyCardio, sport: "Cycling", startTs: start)
        try service.finishSession(id: "ride", endTs: start + 599)

        let evaluation = try dashboard().coaching.evaluation

        XCTAssertEqual(evaluation.slots.first.title, "Zone 1–3")
        XCTAssertEqual(evaluation.firstSlotMinutes, 42)
        XCTAssertEqual(evaluation.slots.first.cardProgress(done: evaluation.firstSlotMinutes, typesOff: 0), "42/300m · 258m left")
        XCTAssertEqual(evaluation.firstSlotLabel, "Zone 1–3 (100–159 bpm)")
        XCTAssertEqual(evaluation.secondSlotLabel, "Zone 4–5 (≥160 bpm)")
        XCTAssertFalse(evaluation.firstSlotMet)
    }

    func testZone1CountsOnlyInsideSessions() throws {
        try store.saveCustomMode(CustomModeSettings(slots: slots(1, 3, 300, 4, 5, 60)))
        try setMode(.custom)
        let start = try strap(fromMinute: 0, minutes: 20, bpm: 110)
        try strap(fromMinute: 60, minutes: 30, bpm: 110)
        let service = WorkoutSessionService(fitnessDb: fitnessDb)
        try service.startSession(id: "walk", performedOn: day, kind: .easyCardio, sport: "Post-Meal Walk", startTs: start)
        try service.finishSession(id: "walk", endTs: start + 1199)

        XCTAssertEqual(try dashboard().coaching.evaluation.firstSlotMinutes, 20)
    }

    func testATenDayRangeScalesTheTarget() {
        let range = ZoneDateRange(start: ISODate("2026-12-07")!, end: ISODate("2026-12-16")!)
        let model = ZoneDetailModel.build(focus: CustomModeSettings.Preset.fullOptimization.slots.first, range: range, rows: [])
        XCTAssertEqual(model.targetMinutes, 429)
    }
}
