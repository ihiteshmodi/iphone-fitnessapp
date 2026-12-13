import XCTest

/// Acceptance UI tests for Phase I (Body explorers, Activity Timed Hold, AI-analysis export screen):
///   scripts/run-ui-tests.sh PhaseIUITests
final class PhaseIUITests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(tab: Int) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = UITestSeed.launchArguments + ["-UITestInitialTab", "\(tab)"]
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func scrollTo(_ id: String, swipes: Int = 12) -> XCUIElement {
        let target = element(id)
        for _ in 0..<swipes where !(target.exists && target.isHittable) { app.swipeUp() }
        return target
    }

    func testBodyHeartRateExplorerSwitchesRangeAndBin() {
        launch(tab: 1)
        let tile = scrollTo("whoop-open-heart-rate")
        XCTAssertTrue(tile.exists)
        tile.tap()
        XCTAssertTrue(element("heart-rate-explorer").waitForExistence(timeout: 8))
        let range = element("hr-explorer-range")
        XCTAssertTrue(range.buttons["7D"].waitForExistence(timeout: 5))
        range.buttons["7D"].tap()
        XCTAssertFalse(element("hr-explorer-bin-1m").exists, "1m bins are only for a single day")
        XCTAssertTrue(element("hr-explorer-bin-1h").exists)
    }

    func testCaloriesWeightExplorerToggles() {
        launch(tab: 1)
        let tile = scrollTo("whoop-open-calories-weight")
        XCTAssertTrue(tile.exists)
        tile.tap()
        XCTAssertTrue(element("calories-weight-explorer").waitForExistence(timeout: 8))
        let alignment = element("cw-explorer-alignment")
        XCTAssertTrue(alignment.buttons["Same-Day (D)"].exists)
        alignment.buttons["Same-Day (D)"].tap()
        let extra = element("cw-line-extra")
        XCTAssertTrue(extra.exists)
        extra.tap()
        XCTAssertTrue(element("cw-line-planned").exists)
    }

    func testActivityTimerOffersTimedHold() {
        launch(tab: 0)
        let button = element("workout-open-hiit-button")
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(app.navigationBars["Activity Timer"].waitForExistence(timeout: 5))
        let hold = element("hiit-mode-hold")
        XCTAssertTrue(hold.exists)
        hold.tap()
        let setPill = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Set '")).firstMatch
        XCTAssertTrue(setPill.waitForExistence(timeout: 3), "Timed Hold counts sets, not rounds")
    }

    func testAiAnalysisExportScreenOffersRangeAndMarkerPickers() {
        launch(tab: 4)
        let row = scrollTo("more-export-ai-analysis")
        XCTAssertTrue(row.exists)
        row.tap()
        XCTAssertTrue(element("ai-export-range").waitForExistence(timeout: 5))
        XCTAssertTrue(element("ai-export-button").exists)
        let markers = element("ai-export-markers")
        if markers.exists { XCTAssertTrue(markers.buttons["Only out-of-optimal"].exists) }
    }
}
