import XCTest

/// Acceptance UI tests for the round-4 features (meal default times, meal rename, Previously Stopped, compressed WHOOP export).
/// They need the seeded database plus the made-up demo diet (tools/diet-import/demo_diet.py, meals Morning / Lunch / Dinner), and
/// the WHOOP export needs a WHOOP database (`UI_WHOOP_SEED_DB`):
///   scripts/run-ui-tests.sh PhaseJUITests
final class PhaseJUITests: PhaseJTestCase {
    private func launch(tab: Int) { launch(tab: tab, keepGoingAfterFailure: false) }

    private func openDietSection(_ segment: String) {
        launch(tab: 2)
        XCTAssertTrue(element("diet-total-calories").waitForExistence(timeout: 20))
        if segment != "today" { app.buttons["diet-segment-\(segment)"].tap() }
    }

    /// A time of day twelve hours from now, so it is always more than an hour away from the moment a meal is ticked.
    private func timeTwelveHoursFromNow() -> String {
        let later = Date().addingTimeInterval(12 * 3600)
        let parts = Calendar.current.dateComponents([.hour, .minute], from: later)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    private func rename(_ meal: String, to newName: String) {
        tap("plan-rename-\(meal)")
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        clearAndType(newName, into: field)
        app.alerts.buttons["Rename"].firstMatch.tap()
    }

    func testAMealDefaultTimeSetInDefaultsShowsOnTheDietPage() {
        let defaultTime = timeTwelveHoursFromNow()
        launch(tab: 4)
        openProfileAndDefaults()
        let lunchTime = element("defaults-meal-time-lunch")
        XCTAssertTrue(reveal(lunchTime), "Defaults has a row for the plan's Lunch meal")
        clearAndType(defaultTime, into: lunchTime)
        XCTAssertEqual(lunchTime.value as? String, defaultTime, "the time was typed into the Lunch row")
        app.keyboards.buttons["return"].firstMatch.tap()
        app.buttons["app-defaults-save"].tap()

        app.tabButton("Diet").tap()
        let lunch = element("diet-meal-Lunch")
        XCTAssertTrue(element("diet-total-calories").waitForExistence(timeout: 20))
        XCTAssertTrue(reveal(lunch))
        lunch.tap()

        // The prompt card carries one identifier for all its buttons, so they are found by their text.
        let useDefault = app.buttons["Use default (\(defaultTime))"]
        XCTAssertTrue(useDefault.waitForExistence(timeout: 5), "ticking a meal far from its default time offers the saved default time")
        useDefault.tap()
        XCTAssertTrue(element("diet-meal-time-Lunch").label.contains(defaultTime))
        XCTAssertFalse(useDefault.exists)
    }

    func testRenamingAMealSectionChangesItsNameInThePlan() {
        openDietSection("plan")
        XCTAssertTrue(element("plan-rename-Dinner").waitForExistence(timeout: 10))
        rename("Dinner", to: "Supper")
        XCTAssertTrue(element("plan-rename-Supper").waitForExistence(timeout: 5))
        XCTAssertFalse(element("plan-rename-Dinner").exists)
    }

    func testRenamingAMealToAnExistingNameIsRefused() {
        openDietSection("plan")
        XCTAssertTrue(element("plan-rename-Dinner").waitForExistence(timeout: 10))
        rename("Dinner", to: "Lunch")
        XCTAssertTrue(element("plan-rename-Dinner").waitForExistence(timeout: 5), "the name stays as it was")
        XCTAssertTrue(element("plan-rename-Lunch").exists)
    }

    func testThePreviouslyStoppedBadgeOpensTheStopDateAndReason() throws {
        try UITestSeed.skipUntilTestDataIsBack()
        openDietSection("foods")
        let row = element("food-row-Fish oil")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()

        let stopButton = element("food-mark-stopped-button")
        XCTAssertTrue(reveal(stopButton, swipes: 8))
        stopButton.tap()
        let reasonField = app.alerts.textFields.firstMatch
        XCTAssertTrue(reasonField.waitForExistence(timeout: 5))
        reasonField.typeText("Gave me a rash")
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Stopped on'")).firstMatch.waitForExistence(timeout: 5),
                      "the food form shows the stopped note")
        element("food-top-save-button").tap()

        // The chip in the Foods list sits inside a button row that VoiceOver and UI tests read as one element, so it is
        // checked by eye in the screenshot tour; here it is tapped where it stands alone, on the plan item sheet.
        app.buttons["diet-segment-plan"].tap()
        tap("plan-item-Lunch-Fish oil")
        let badge = element(prefix: "previously-stopped-", except: ["previously-stopped-date", "previously-stopped-reason", "previously-stopped-done"])
        XCTAssertTrue(badge.waitForExistence(timeout: 8), "the plan item sheet shows the Previously Stopped chip")
        badge.tap()
        XCTAssertTrue(element("previously-stopped-reason").waitForExistence(timeout: 5))
        XCTAssertTrue(element("previously-stopped-reason").label.contains("Gave me a rash"))
        XCTAssertTrue(element("previously-stopped-date").label.hasPrefix("Stopped on "))
        element("previously-stopped-done").tap()
        XCTAssertFalse(element("previously-stopped-reason").waitForExistence(timeout: 2))
    }

    func testTheCompressedWhoopExportRunsThroughToTheShareSheet() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: UITestSeed.sharedWhoopPath), "no WHOOP database staged (UI_WHOOP_SEED_DB)")
        launch(tab: 4)
        let export = element("more-export-whoop-slim-button")
        XCTAssertTrue(reveal(export))
        export.tap()

        let status = element("whoop-backup-status")
        let shareSheet = app.otherElements["ActivityListView"]
        let error = element("whoop-backup-error")
        let deadline = Date().addingTimeInterval(150)
        while Date() < deadline, !shareSheet.exists, !error.exists { sleep(2) }
        XCTAssertFalse(error.exists, "the export failed: \(error.label)")
        XCTAssertTrue(shareSheet.exists, "the share sheet opens once the self-check has passed")
        XCTAssertFalse(status.exists, "the progress line is gone when the export is done")
    }
}
