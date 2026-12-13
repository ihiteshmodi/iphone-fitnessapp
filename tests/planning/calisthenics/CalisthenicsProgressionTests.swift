import XCTest
@testable import FitnessCore

final class CalisthenicsProgressionTests: XCTestCase {
    private func loadSeedJSON() throws -> Data {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("output/calisthenics_pipelines.json")
        return try Data(contentsOf: url)
    }

    func testSeedLoadsFivePipelinesTwelveNodesAndMapsSlotsToMonWedFriDays() throws {
        let db = try Database.inMemory()
        let svc = CalisthenicsProgressionService(db)
        let summary = try svc.importJSON(try loadSeedJSON(), preserveProgress: true)

        XCTAssertEqual(summary.pipelinesUpserted, 5)
        XCTAssertEqual(summary.nodesUpserted, 12)

        let pipelines = try svc.pipelines()
        XCTAssertEqual(pipelines.map(\.id), ["pull_bar", "compression_lever", "inversion_press", "planche", "human_flag"])

        // Plan days: Day 1 (Mon = 1), Day 2 (Wed = 3), Day 3 (Fri = 5)
        try db.execute("INSERT INTO plan_days (id, position, weekday, title) VALUES (1, 1, 1, 'Mon'), (2, 2, 3, 'Wed'), (3, 3, 5, 'Fri')")
        let days = try WorkoutService(db, clock: FixedClock(ISODate("2026-11-30")!)).days()
        let today = ISODate("2026-11-30")!

        let monCards = try svc.activeSlotCards(for: days[0], allDays: days, on: today)
        XCTAssertEqual(
            Set(monCards.map(\.nodeId)),
            ["pb_01_submax_pullups", "ip_02_overhead_hspu", "ip_01_handstand", "pl_01_full_planche"]
        )
        let plancheCard = try XCTUnwrap(monCards.first { $0.nodeId == "pl_01_full_planche" })
        XCTAssertTrue(plancheCard.tendonSafetyLock)

        let wedCards = try svc.activeSlotCards(for: days[1], allDays: days, on: today)
        XCTAssertEqual(wedCards.map(\.nodeId), ["pb_01_submax_pullups"])

        let friCards = try svc.activeSlotCards(for: days[2], allDays: days, on: today)
        XCTAssertEqual(Set(friCards.map(\.nodeId)), ["cl_01_lsit", "hf_01_human_flag"])
    }

    func testGateGraduationRequiresCleanFormAdvancesSubStepsAndUnlocksMultiPrerequisiteDagChildren() throws {
        let db = try Database.inMemory()
        let svc = CalisthenicsProgressionService(db)
        _ = try svc.importJSON(try loadSeedJSON(), preserveProgress: true)

        // Step 1 of pb_01 requires 3x4 reps. Unclean form MUST NOT graduate.
        let unclean = try svc.logStepSession(
            nodeId: "pb_01_submax_pullups",
            performedOn: ISODate("2026-11-24")!,
            setValues: [4, 4, 4],
            cleanForm: false,
            tendonPainFree: true
        )
        XCTAssertFalse(unclean.graduatedStep)
        XCTAssertEqual(try svc.node(id: "pb_01_submax_pullups")?.activeStep, 1)

        // Pass Steps 1..4 cleanly -> masters pb_01 and unlocks pb_02 & pb_03 (while pb_04 stays locked!)
        for (idx, target) in [4, 5, 6, 7].enumerated() {
            let day = ISODate(String(format: "2026-11-%02d", 25 + idx))!
            let out = try svc.logStepSession(
                nodeId: "pb_01_submax_pullups",
                performedOn: day,
                setValues: [target, target, target],
                cleanForm: true,
                tendonPainFree: true
            )
            XCTAssertTrue(out.graduatedStep)
            if idx == 3 {
                XCTAssertTrue(out.masteredNode)
                XCTAssertEqual(Set(out.newlyUnlockedNodeIds), ["pb_02_explosive_pullups", "pb_03_pullover"])
            }
        }

        XCTAssertEqual(try svc.node(id: "pb_01_submax_pullups")?.status, .mastered)
        XCTAssertEqual(try svc.node(id: "pb_02_explosive_pullups")?.status, .unlocked)
        XCTAssertEqual(try svc.node(id: "pb_03_pullover")?.status, .unlocked)
        XCTAssertEqual(try svc.node(id: "pb_04_muscle_up")?.status, .locked)

        // Master pb_02 alone -> pb_04 still locked because pb_03 is not yet mastered!
        _ = try svc.logStepSession(nodeId: "pb_02_explosive_pullups", performedOn: ISODate("2026-11-29")!, setValues: [4, 4, 4], cleanForm: true, tendonPainFree: true)
        let pb02Done = try svc.logStepSession(nodeId: "pb_02_explosive_pullups", performedOn: ISODate("2026-11-30")!, setValues: [6, 6, 6], cleanForm: true, tendonPainFree: true)
        XCTAssertTrue(pb02Done.masteredNode)
        XCTAssertEqual(try svc.node(id: "pb_04_muscle_up")?.status, .locked)

        // Override/master pb_03 -> now BOTH prerequisites of pb_04 are mastered, so pb_04 unlocks!
        try svc.overrideNodeProgress(nodeId: "pb_03_pullover", activeStep: 5, mastered: true)
        XCTAssertEqual(try svc.node(id: "pb_04_muscle_up")?.status, .unlocked)
    }

    func testTendonSafetyLockAndProgressionHistoryAndInAppCrudJsonRoundTrip() throws {
        let db = try Database.inMemory()
        let svc = CalisthenicsProgressionService(db)
        _ = try svc.importJSON(try loadSeedJSON(), preserveProgress: true)

        // pl_01_full_planche has tendon_safety_lock == true; Step 1 gate is "3x15s"
        let blocked = try svc.logStepSession(
            nodeId: "pl_01_full_planche",
            performedOn: ISODate("2026-11-28")!,
            setValues: [15, 15, 15],
            cleanForm: true,
            tendonPainFree: false
        )
        XCTAssertFalse(blocked.graduatedStep)
        XCTAssertEqual(try svc.node(id: "pl_01_full_planche")?.activeStep, 1)

        let safe = try svc.logStepSession(
            nodeId: "pl_01_full_planche",
            performedOn: ISODate("2026-11-30")!,
            setValues: [15, 16, 15],
            cleanForm: true,
            tendonPainFree: true
        )
        XCTAssertTrue(safe.graduatedStep)
        XCTAssertEqual(try svc.node(id: "pl_01_full_planche")?.activeStep, 2)

        let history = try svc.progressionHistory(nodeId: "pl_01_full_planche")
        XCTAssertEqual(history.count, 2)
        XCTAssertEqual(history.last?.step, 1)
        XCTAssertEqual(history.last?.bestValue, 16)

        // Add custom node in-app, assign to explicit workout day ID 2, and round-trip JSON!
        try db.execute("INSERT INTO plan_days (id, position, weekday, title) VALUES (1, 1, 1, 'Mon'), (2, 2, 3, 'Wed')")
        try svc.upsertNode(
            nodeId: "custom_ring_dips",
            pipelineId: "planche",
            name: "Ring Support & Turnout Dips",
            slot: "custom_slot",
            unlockedBy: [],
            nextNodes: [],
            tendonSafetyLock: true,
            assignedDayIds: [2],
            subSteps: [
                .init(step: 1, name: "RTO Support Hold", prescription: "3x20s", gate: "3x20s")
            ]
        )
        let days = try WorkoutService(db, clock: FixedClock(ISODate("2026-11-30")!)).days()
        let wedCards = try svc.activeSlotCards(for: days[1], allDays: days, on: ISODate("2026-11-30")!)
        XCTAssertTrue(wedCards.contains { $0.nodeId == "custom_ring_dips" })

        let exported = try svc.exportJSON()
        let reimported = try svc.importJSON(exported, preserveProgress: true)
        XCTAssertEqual(reimported.nodesUpserted, 13)
        XCTAssertEqual(try svc.node(id: "pl_01_full_planche")?.activeStep, 2)
    }

    func testUnifiedDayItemsInterleavesBridgeSkillsAfterLegsBeforeUpperBodyAndSupportsArbitraryReordering() throws {
        let db = try Database.inMemory()
        let svc = CalisthenicsProgressionService(db)
        _ = try svc.importJSON(try loadSeedJSON(), preserveProgress: true)

        let exRepo = ExerciseRepository(db)
        let squat = try exRepo.add(name: "Belt Squats", muscle: "Quads", instructions: nil)
        let legExt = try exRepo.add(name: "Leg Extension (Machine)", muscle: "Quads", instructions: nil)
        let incline = try exRepo.add(name: "Dumbbell Incline Press", muscle: "Chest", instructions: nil)
        let pulldown = try exRepo.add(name: "Close Grip Lat Pulldown", muscle: "Back", instructions: nil)

        try db.execute("INSERT INTO plan_days (id, position, weekday, title) VALUES (1, 1, 1, 'Mon')")
        let editor = PlanEditor(db)
        _ = try editor.addExercise(dayId: 1, exerciseId: squat.id, sets: 3, minReps: 8, maxReps: 10)
        _ = try editor.addExercise(dayId: 1, exerciseId: legExt.id, sets: 3, minReps: 10, maxReps: 12)
        _ = try editor.addExercise(dayId: 1, exerciseId: incline.id, sets: 3, minReps: 8, maxReps: 10)
        _ = try editor.addExercise(dayId: 1, exerciseId: pulldown.id, sets: 3, minReps: 8, maxReps: 10)

        let today = ISODate("2026-11-30")!
        let workoutSvc = WorkoutService(db, clock: FixedClock(today))
        let days = try workoutSvc.days()
        let workout = try workoutSvc.workout(dayId: 1)

        // Default interleaved order: Legs (Belt Squats, Leg Extension) -> Bridge Calisthenics (pb_01, ip_02) -> Upper Body (Incline, Pulldown) -> Post Calisthenics (ip_01, pl_01)
        let initialItems = try svc.unifiedDayItems(day: days[0], allDays: days, exercises: workout.exercises, on: today)
        let initialKeys = initialItems.map(\.itemKey)
        let legExtIdx = try XCTUnwrap(initialKeys.firstIndex { $0.hasPrefix("lift:") && initialItems[initialKeys.firstIndex(of: $0)!].displayTitle == "Leg Extension (Machine)" })
        let bridgePullIdx = try XCTUnwrap(initialKeys.firstIndex(of: "cali:pb_01_submax_pullups"))
        let bridgePikeIdx = try XCTUnwrap(initialKeys.firstIndex(of: "cali:ip_02_overhead_hspu"))
        let inclineIdx = try XCTUnwrap(initialKeys.firstIndex { $0.hasPrefix("lift:") && initialItems[initialKeys.firstIndex(of: $0)!].displayTitle == "Dumbbell Incline Press" })
        let postPlancheIdx = try XCTUnwrap(initialKeys.firstIndex(of: "cali:pl_01_full_planche"))

        XCTAssertLessThan(legExtIdx, bridgePullIdx)
        XCTAssertLessThan(bridgePullIdx, inclineIdx)
        XCTAssertLessThan(bridgePikeIdx, inclineIdx)
        XCTAssertGreaterThan(postPlancheIdx, inclineIdx)

        // Now reorder Full Planche right to position 0 (very top of the workout) and verify custom mixed order persists!
        var reordered = initialKeys
        reordered.removeAll { $0 == "cali:pl_01_full_planche" }
        reordered.insert("cali:pl_01_full_planche", at: 0)
        try svc.saveUnifiedDayOrder(dayId: 1, orderedItemKeys: reordered)

        let afterMove = try svc.unifiedDayItems(day: days[0], allDays: days, exercises: workout.exercises, on: today)
        XCTAssertEqual(afterMove.first?.itemKey, "cali:pl_01_full_planche")
        XCTAssertEqual(afterMove.map(\.itemKey), reordered)
    }

    func testAFreshlyUnlockedStepStartsAtZeroSetsEvenAfterTheStepBeforeItWasFinishedToday() throws {
        let db = try Database.inMemory()
        let svc = CalisthenicsProgressionService(db)
        _ = try svc.importJSON(try loadSeedJSON(), preserveProgress: true)
        try db.execute("INSERT INTO plan_days (id, position, weekday, title) VALUES (1, 1, 1, 'Mon')")
        let days = try WorkoutService(db, clock: FixedClock(ISODate("2026-11-30")!)).days()
        let today = ISODate("2026-11-30")!

        let outcome = try svc.logStepSession(nodeId: "pb_01_submax_pullups", performedOn: today, setValues: [4, 4, 4], cleanForm: true)
        XCTAssertTrue(outcome.graduatedStep)

        let card = try XCTUnwrap(try svc.activeSlotCards(for: days[0], allDays: days, on: today).first { $0.nodeId == "pb_01_submax_pullups" })
        XCTAssertEqual(card.activeSubStep.step, 2)
        XCTAssertEqual(card.setsLoggedToday, 0, "the 3 sets belong to step 1")
        XCTAssertNil(card.bestValueToday)
        XCTAssertFalse(card.isDoneToday)
    }
}
