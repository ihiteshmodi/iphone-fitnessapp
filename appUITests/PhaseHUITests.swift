import XCTest

/// Acceptance UI tests for Phase H (Calisthenics Skill-Tree & Slot Logging, Active Workout Zone Hero Card,
/// Weekly Window in Profile & Defaults, Foods/Workouts JSON buttons, and Bloodwork JSON Picker separation):
///   scripts/run-ui-tests.sh PhaseHUITests
final class PhaseHUITests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(tab: Int) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = UITestSeed.launchArguments + ["-UITestInitialTab", "\(tab)"]
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func scrollUntilExists(_ target: XCUIElement, swipes: Int = 8) -> Bool {
        for _ in 0..<swipes where !target.exists { app.swipeUp() }
        return target.exists
    }

    func testActiveWorkoutHeroCardAndCalisthenicsSkillTreeFlow() {
        launch(tab: 0)
        let startBtn = element("workout-start-session-button")
        XCTAssertTrue(startBtn.waitForExistence(timeout: 10))
        startBtn.tap()

        // Verify Zone-tinted Hero Card appears and stays active until Finish is tapped
        XCTAssertTrue(element("workout-hero-zone-banner").waitForExistence(timeout: 5))
        XCTAssertTrue(element("workout-hero-bpm").exists)
        XCTAssertTrue(element("workout-hero-target-progress").exists)

        let finishBtn = element("workout-finish-session-button")
        XCTAssertTrue(finishBtn.exists)
        finishBtn.tap()
        if app.buttons["Cancel"].waitForExistence(timeout: 3) {
            app.buttons["Cancel"].firstMatch.tap()
        }

        // Open Calisthenics Skill Tree from Workout header
        let skillsBtn = element("workout-open-calisthenics-tree")
        XCTAssertTrue(skillsBtn.waitForExistence(timeout: 6))
        skillsBtn.tap()
        XCTAssertTrue(app.navigationBars["Calisthenics Skill Tree"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("calisthenics-export-json-button").exists)
        XCTAssertTrue(element("calisthenics-tree-node-pb_01_submax_pullups").exists)
    }

    func testWeeklyWindowDefaultsAndJsonRoundTripButtonsPresent() {
        // More -> Profile & Defaults -> Weekly Window
        launch(tab: 4)
        let defaultsRow = element("app-defaults-row")
        XCTAssertTrue(defaultsRow.waitForExistence(timeout: 10))
        defaultsRow.tap()
        XCTAssertTrue(app.navigationBars["Profile & Defaults"].waitForExistence(timeout: 5))
        let modePicker = element("defaults-weekly-window-mode-picker")
        XCTAssertTrue(modePicker.exists || scrollUntilExists(modePicker, swipes: 4))
        app.navigationBars.buttons.firstMatch.tap()

        let exportFoods = element("more-export-foods-json")
        XCTAssertTrue(exportFoods.exists || scrollUntilExists(exportFoods, swipes: 6))
        XCTAssertTrue(element("more-export-workouts-json").exists)
    }

    func testCalisthenicsStepIsPushedAndShowsTheLiveHeartRateWidget() {
        launch(tab: 0)
        let card = element("calisthenics-slot-card-pl_01_full_planche")
        XCTAssertTrue(card.waitForExistence(timeout: 10) || scrollUntilExists(card, swipes: 6))
        card.tap()

        XCTAssertTrue(app.navigationBars["Log Skill Step"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Log Skill Step"].buttons.firstMatch.exists, "pushed screens have a back button; sheets have Done")
        XCTAssertFalse(element("calisthenics-log-done").exists)
        XCTAssertTrue(element("calisthenics-live-hero").exists)
        XCTAssertTrue(element("calisthenics-save-sets-button").exists || scrollUntilExists(element("calisthenics-save-sets-button"), swipes: 4))

        app.navigationBars["Log Skill Step"].buttons.firstMatch.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 5))
    }
}
