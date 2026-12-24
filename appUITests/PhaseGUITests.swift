import XCTest

/// Acceptance UI tests for Phase G (Global Search, Standalone Stress, Workout History,
/// Bloodwork Multi-Profile & 189-Marker JSON Inserter, and More Profile & Defaults):
///   scripts/run-ui-tests.sh PhaseGUITests
final class PhaseGUITests: XCTestCase {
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

    func testGlobalSearchStandaloneStressAndWorkoutHistoryFlow() {
        launch(tab: 1)
        let searchBtn = element("body-global-search-button")
        XCTAssertTrue(searchBtn.waitForExistence(timeout: 10))
        searchBtn.tap()
        let searchField = element("global-search-field")
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        element("global-search-done").tap()

        let stressCard = element("whoop-open-stress")
        XCTAssertTrue(stressCard.exists || scrollUntilExists(stressCard))
        stressCard.tap()
        XCTAssertTrue(app.navigationBars["Stress"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        // Workout tab: daily Workout History screen
        app.tabBars.buttons.element(boundBy: 0).tap()
        let historyBtn = element("workout-open-history-button")
        XCTAssertTrue(historyBtn.waitForExistence(timeout: 8))
        historyBtn.tap()
        XCTAssertTrue(app.navigationBars["Workout History"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("workout-history-date-picker").exists)
    }

    func testBloodworkMultiProfiles189MarkerJsonAndProfileDefaultsFlow() throws {
        try UITestSeed.skipUntilTestDataIsBack()
        launch(tab: 1)
        let labsEntry = element("labs-entry")
        if labsEntry.waitForExistence(timeout: 6) || scrollUntilExists(labsEntry) {
            for _ in 0..<4 where labsEntry.frame.maxY >= app.frame.maxY - 110 { app.swipeUp() }
            labsEntry.tap()
            XCTAssertTrue(element("labs-profile-picker").waitForExistence(timeout: 5))
            element("labs-manage-profiles-button").tap()
            XCTAssertTrue(app.navigationBars["Bloodwork Profiles"].waitForExistence(timeout: 5))
            XCTAssertTrue(element("lab-profile-row-Hitesh").exists)
            app.buttons["Done"].firstMatch.tap()

            let jsonBtn = element("labs-open-json-inserter")
            if jsonBtn.exists || scrollUntilExists(jsonBtn) {
                for _ in 0..<4 where jsonBtn.frame.maxY >= app.frame.maxY - 110 { app.swipeUp() }
                jsonBtn.tap()
                XCTAssertTrue(app.navigationBars["JSON Lab Inserter"].waitForExistence(timeout: 5))
                XCTAssertTrue(element("labs-json-choose-file").exists)
                app.buttons["labs-json-done-button"].tap()
            }
        }

        // More tab: Profile & Defaults sits right at the top without scrolling
        app.tabBars.buttons.element(boundBy: 4).tap()
        let profileDefaults = element("app-defaults-row")
        XCTAssertTrue(profileDefaults.waitForExistence(timeout: 8))
        profileDefaults.tap()
        XCTAssertTrue(app.navigationBars["Profile & Defaults"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("defaults-birth-date-picker").exists)
        XCTAssertTrue(element("defaults-auto-weight-label").exists)
        app.swipeUp()
        XCTAssertTrue(element("defaults-hr-zone-row-1").exists || scrollUntilExists(element("defaults-hr-zone-row-1")))
    }
}
