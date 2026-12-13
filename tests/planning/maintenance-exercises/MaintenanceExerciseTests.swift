import XCTest
@testable import FitnessCore

/// Scenarios from maintenance-exercises.feature. Today is 2026-10-20.
final class MaintenanceExerciseTests: XCTestCase {
    private var db: Database!

    override func setUpWithError() throws {
        db = try Database.inMemory()
    }

    @discardableResult
    private func planMaintenance(_ name: String, unit: MeasureUnit, sets: Int, amount: Int) throws -> PlannedExercise {
        let day = try db.addDay(position: 1)
        let exercise = try ExerciseRepository(db).add(name: name, muscle: nil, instructions: nil, exerciseType: .maintenance, measureUnit: unit)
        let entry = try db.addEntry(day: day, exercise: exercise.id, sets: sets, minReps: amount, maxReps: amount)
        return PlannedExercise(db: db, dayId: day, exerciseId: exercise.id, entryId: entry)
    }

    func testAMaintenanceExerciseIsSavedWithItsUnit() throws {
        let saved = try ExerciseRepository(db).add(name: "StairMaster", muscle: nil, instructions: nil, exerciseType: .maintenance, measureUnit: .minutes)

        let read = try XCTUnwrap(try ExerciseRepository(db).exercise(id: saved.id))
        XCTAssertEqual(read.exerciseType, .maintenance)
        XCTAssertEqual(read.measureUnit, .minutes)
    }

    func testAimIsToMaintainThePlannedAmountWithNoTrendPrBannerOrFormQuestion() throws {
        let planned = try planMaintenance("StairMaster", unit: .minutes, sets: 1, amount: 15)

        let detail = try ExerciseDetailService(db, clock: planningClock()).detail(exerciseId: planned.exerciseId, dayId: planned.dayId)

        XCTAssertEqual(detail.aim, "Maintain: 15 min")
        XCTAssertEqual(detail.trend.status, .notTracked)
        XCTAssertEqual(detail.progression, .none)
        XCTAssertFalse(detail.needsFormAnswer)
    }

    func testADecliningLogNeverBecomesADecliningTrend() throws {
        let planned = try planMaintenance("Cobra Stretches", unit: .seconds, sets: 3, amount: 30)
        try db.addSet(exercise: planned.exerciseId, on: "2026-10-10", weight: 0, reps: 30)
        try db.addSet(exercise: planned.exerciseId, on: "2026-10-12", weight: 0, reps: 20)
        try db.addSet(exercise: planned.exerciseId, on: "2026-10-14", weight: 0, reps: 10)

        let detail = try ExerciseDetailService(db, clock: planningClock()).detail(exerciseId: planned.exerciseId, dayId: planned.dayId)

        XCTAssertEqual(detail.trend.status, .notTracked)
        XCTAssertEqual(detail.aim, "Maintain: 3 × 30 s")
    }

    func testMaintenanceIsNeverAKeyLiftForStalledOrDroppingInsights() throws {
        let planned = try planMaintenance("Cobra Stretches", unit: .seconds, sets: 3, amount: 30)
        for (day, reps) in [("2026-09-01", 30), ("2026-09-08", 30), ("2026-09-15", 20), ("2026-09-22", 10), ("2026-09-29", 5)] {
            try db.addSet(exercise: planned.exerciseId, on: day, weight: 0, reps: reps)
        }

        let insights = try DeloadRule().evaluate(on: planningToday, db: db)

        XCTAssertFalse(insights.contains { $0.title == "Key lift stalled" || $0.title == "Deload suggested" })
    }

    func testCheckingOffASetRecordsThePlannedAmountWithTheTimeOfDay() throws {
        let planned = try planMaintenance("Cobra Stretches", unit: .seconds, sets: 3, amount: 30)
        let nineForty: Int64 = 1_789_000_000

        let ids = try LogSets(db).checkOffMaintenance(exerciseId: planned.exerciseId, amount: 30, on: planningToday, at: nineForty)

        let logged = try LogSets(db).sets(on: planningToday)
        XCTAssertEqual(logged.map(\.id), ids)
        XCTAssertEqual(logged.first?.weightKg, 0)
        XCTAssertEqual(logged.first?.reps, 30)
        XCTAssertEqual(logged.first?.loggedAtTs, nineForty)
    }
}
