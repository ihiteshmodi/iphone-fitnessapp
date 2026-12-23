import XCTest

/// Acceptance UI tests for round 6 (activity ticks, Custom mode presets, custom trend bands, the banner on More):
///   UI_SEED_DB=<copy of fitness.sqlite> UI_WHOOP_SEED_DB=<slim copy of whoop.sqlite> scripts/run-ui-tests.sh PhaseLUITests
/// The zone and trend tests need a WHOOP database with data in the current week; without one they are skipped.
final class PhaseLUITests: PhaseJTestCase {
    override func setUp() {
        super.setUp()
        executionTimeAllowance = 180
    }

    private func launch(tab: Int) { launch(tab: tab, keepGoingAfterFailure: false) }

    private func requireWhoopData() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: UITestSeed.sharedWhoopPath), "no WHOOP database staged (UI_WHOOP_SEED_DB)")
    }

    /// The card is several text pieces under one identifier; this finds the one that matches.
    private func cardText(_ id: String, matching pattern: String) -> String? {
        let pieces = app.descendants(matching: .any).matching(identifier: id)
        _ = pieces.firstMatch.waitForExistence(timeout: 20)
        return pieces.allElementsBoundByIndex.map(\.label).first { $0.range(of: pattern, options: .regularExpression) != nil }
    }

    /// Waits until a card piece matches, since the Workout tab recounts after a change.
    private func waitForCardText(_ id: String, matching pattern: String) -> String? {
        for _ in 0..<15 {
            if let text = cardText(id, matching: pattern) { return text }
            sleep(1)
        }
        return nil
    }

    private func firstNumber(_ text: String) -> Int? {
        text.split(whereSeparator: { !$0.isNumber }).first.flatMap { Int($0) }
    }

    // MARK: Ticks

    func testUntickingATypeTakesItsMinutesOffTheWorkoutCard() throws {
        try requireWhoopData()
        launch(tab: 0)
        let before = try XCTUnwrap(waitForCardText("workout-zone2-card", matching: "^[0-9]+/[0-9]+m"))
        let minutesBefore = try XCTUnwrap(firstNumber(before))
        XCTAssertFalse(before.contains("off"), "every type is ticked to start: \(before)")

        tap("workout-zone2-card")
        XCTAssertTrue(element("zone-breakdown-total").waitForExistence(timeout: 30), "the zone sheet opens")
        let summarize = element("zone-breakdown-summarize")
        XCTAssertTrue(reveal(summarize))
        summarize.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        let summaries = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'zone-summary-'"))
        XCTAssertTrue(summaries.firstMatch.waitForExistence(timeout: 10), "this week has Zone 2 minutes of at least one type")
        let summary = summaries.firstMatch
        let type = String(summary.identifier.dropFirst("zone-summary-".count))
        let typeMinutes = try XCTUnwrap(summary.label.range(of: "[0-9]+ min", options: .regularExpression)
            .flatMap { firstNumber(String(summary.label[$0])) })

        let tick = element("zone-tick-\(type)")
        for _ in 0..<6 where !tick.isHittable { app.swipeDown() }
        tick.tap()
        app.buttons["Done"].firstMatch.tap()

        let after = try XCTUnwrap(waitForCardText("workout-zone2-card", matching: "1 type off$"), "the card says a type is off")
        XCTAssertEqual(firstNumber(after), minutesBefore - typeMinutes, "\(type) minutes leave the card: \(before) → \(after)")
    }

    // MARK: Custom mode

    func testACustomPresetSetsBothCardsTitlesAndTargets() throws {
        try requireWhoopData()
        launch(tab: 0)
        XCTAssertNotNil(waitForCardText("workout-zone2-card", matching: "^Zone 2 \\("), "a built-in mode shows Zone 2")
        XCTAssertNotNil(waitForCardText("workout-zone45-card", matching: "/50m"))

        app.tabButton("Progress").tap()
        tap("coaching-mode-custom")
        tap("coaching-activate-previewed-mode")
        tap("custom-preset-Full Optimization")

        app.tabButton("Workout").tap()
        XCTAssertNotNil(waitForCardText("workout-zone2-card", matching: "^Zone 1–3 \\("), "the first card takes the preset's zones")
        XCTAssertNotNil(waitForCardText("workout-zone2-card", matching: "/300m"))
        XCTAssertNotNil(waitForCardText("workout-zone45-card", matching: "^Zone 4–5 \\("))
        XCTAssertNotNil(waitForCardText("workout-zone45-card", matching: "/60m"), "the second card takes the preset's target")
    }

    // MARK: Trend bands

    private func openTotalSleepTrend() {
        tap("whoop-open-metrics-explorer")
        tap("whoop-explorer-metric-picker")
        let totalSleep = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Total Sleep Duration'")).firstMatch
        XCTAssertTrue(totalSleep.waitForExistence(timeout: 8))
        totalSleep.tap()
        XCTAssertTrue(reveal(element("whoop-explorer-band-mode")), "the Default | Custom switch is on the chart")
    }

    func testACustomBandSurvivesAnAppRestart() throws {
        try requireWhoopData()
        launch(tab: 1)
        openTotalSleepTrend()
        element("whoop-explorer-band-mode").buttons["Custom"].tap()
        let lower = element("whoop-explorer-band-lower")
        let upper = element("whoop-explorer-band-upper")
        XCTAssertTrue(reveal(lower))
        clearAndType("5.0", into: lower)
        clearAndType("8.0", into: upper)
        element("whoop-explorer-band-save").tap()
        // Saved limits are shown without a trailing ".0".
        let limits = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Your limits: 5 – 8 h'")).firstMatch
        XCTAssertTrue(limits.waitForExistence(timeout: 8), "the typed limits are drawn")

        // Relaunched without the import arguments, so the app reopens the database it just wrote.
        app.terminate()
        app.launchArguments = ["-UITestInitialTab", "1"]
        app.launch()
        openTotalSleepTrend()
        XCTAssertTrue(element("whoop-explorer-band-mode").buttons["Custom"].isSelected, "still on Custom")
        XCTAssertTrue(reveal(lower))
        XCTAssertEqual(lower.value as? String, "5")
        XCTAssertEqual(upper.value as? String, "8")
        XCTAssertTrue(limits.waitForExistence(timeout: 8))
    }

    // MARK: Banner on More

    func testTheMoreBannerAppearsDuringAWorkoutAndGoesWhenItEnds() {
        launch(tab: 4)
        openProfileAndDefaults()
        let toggle = element("defaults-hr-banner-more")
        XCTAssertTrue(reveal(toggle))
        XCTAssertEqual(toggle.value as? String, "0", "Show on More is off to start")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "1")
        app.buttons["app-defaults-save"].tap()
        app.goBack()
        XCTAssertFalse(element("hr-banner").exists, "no workout is running, so no banner")

        app.tabButton("Workout").tap()
        tap("workout-start-session-button")
        XCTAssertTrue(element("workout-finish-session-button").waitForExistence(timeout: 10))
        app.tabButton("More").tap()
        XCTAssertTrue(element("hr-banner").waitForExistence(timeout: 8), "the banner shows on More while a workout runs")

        app.tabButton("Workout").tap()
        tap("workout-finish-session-button")
        tap("workout-save-session-edits")
        XCTAssertTrue(element("workout-start-session-button").waitForExistence(timeout: 10), "the workout ended")
        app.tabButton("More").tap()
        sleep(1)
        XCTAssertFalse(element("hr-banner").exists, "the banner is gone once the workout ends")
    }
}
