import XCTest

/// Screenshot tour for Phase I (Bloodwork five-tier status and ratios, maintenance exercises, live HR on exercise screens,
/// Workout History pins, tappable zone cards, Activity timer with Timed Hold, Body Heart Rate and Calories & Weight explorers,
/// per-plan diet export and the AI-analysis export):
///   UI_SEED_DB=output/fitness.sqlite UI_WHOOP_SEED_DB=<slim whoop copy> scripts/run-ui-tests.sh PhaseITourUITests
final class PhaseITourUITests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(tab: Int) {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = UITestSeed.launchArguments + ["-UITestInitialTab", "\(tab)"]
        app.launch()
        sleep(2)
    }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    @discardableResult
    private func reveal(_ id: String, swipes: Int = 8) -> Bool {
        let target = element(id)
        for _ in 0..<swipes where !(target.exists && target.isHittable && target.frame.maxY < app.frame.maxY - 100) { app.swipeUp() }
        return target.exists && target.isHittable
    }

    @discardableResult
    private func open(_ id: String, snap name: String, swipes: Int = 8) -> Bool {
        guard reveal(id, swipes: swipes) else { snap("\(name)-MISSING"); return false }
        element(id).tap()
        sleep(1)
        snap(name)
        return true
    }

    private func goBack() {
        if app.navigationBars.buttons.firstMatch.exists { app.navigationBars.buttons.firstMatch.tap(); sleep(1) }
    }

    func testI1a_BloodworkHomeAndDashboard() {
        launch(tab: 1)
        guard open("labs-entry", snap: "i01-bloodwork-home", swipes: 12) else { return }
        if open("labs-open-dashboard", snap: "i02-bloodwork-dashboard-five-tier-and-ratios", swipes: 4) {
            app.swipeUp()
            snap("i03-bloodwork-dashboard-lower")
        }
    }

    func testI1b_BloodworkPlanDraw() {
        launch(tab: 1)
        guard reveal("labs-entry", swipes: 12) else { snap("i04-labs-entry-MISSING"); return }
        element("labs-entry").tap()
        sleep(2)
        open("labs-plan-draw", snap: "i04-plan-a-draw-method-advice", swipes: 4)
    }

    func testI2_WorkoutExerciseHeroZoneCardsActivityAndHistory() {
        launch(tab: 0)
        snap("i05-workout-day")
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'exercise-card-'")).firstMatch
        if card.waitForExistence(timeout: 5) {
            card.tap()
            sleep(2)
            snap("i06-exercise-screen-live-hr-and-zone-pinned")
            goBack()
        } else { snap("i06-exercise-screen-MISSING") }
        if element("workout-zone2-card").exists {
            element("workout-zone2-card").tap()
            sleep(2)
            snap("i07-zone-2-weekly-breakdown")
            if app.buttons["Done"].exists { app.buttons["Done"].firstMatch.tap(); sleep(1) }
        } else { snap("i07-zone-2-card-MISSING") }
        if element("workout-open-hiit-button").exists {
            element("workout-open-hiit-button").tap()
            sleep(2)
            snap("i08-activity-timer-modes")
            if element("hiit-mode-hold").exists { element("hiit-mode-hold").tap(); sleep(1); snap("i09-activity-timed-hold") }
            if element("hiit-done-button").exists { element("hiit-done-button").tap(); sleep(1) }
        } else { snap("i08-activity-button-MISSING") }
        if open("workout-open-history-button", snap: "i10-workout-history-numbered-pins", swipes: 6) {
            app.swipeUp()
            snap("i11-workout-history-pins-lower")
        }
    }

    func testI3_BodyGridAndExplorers() {
        launch(tab: 1)
        if reveal("whoop-open-heart-rate", swipes: 8) { snap("i12-body-grid-half-width-tiles") }
        if open("whoop-open-heart-rate", snap: "i13-heart-rate-explorer-today", swipes: 8) {
            if element("hr-explorer-bin-1h").exists { element("hr-explorer-bin-1h").tap(); sleep(1) }
            let range = element("hr-explorer-range")
            if range.buttons["7D"].exists { range.buttons["7D"].tap(); sleep(3); snap("i14-heart-rate-7d-baseline-band") }
            goBack()
        }
        if open("whoop-open-calories-weight", snap: "i15-calories-weight-explorer", swipes: 8) {
            let chart = element("cw-explorer-chart")
            if chart.exists { chart.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).tap(); sleep(1); snap("i16-calories-weight-selected-day") }
            let mode = element("cw-explorer-mode")
            if mode.buttons["Extra only"].exists { mode.buttons["Extra only"].tap(); sleep(1); snap("i17-calories-weight-extra-only") }
        }
    }

    func testI4_DietExportsAndAiAnalysisExport() {
        launch(tab: 2)
        sleep(1)
        snap("i18-diet-tab")
        launch(tab: 4)
        if open("more-export-ai-analysis", snap: "i19-ai-analysis-export", swipes: 12) {
            let markers = element("ai-export-markers")
            if markers.buttons["Hand-picked"].exists { markers.buttons["Hand-picked"].tap(); sleep(1); snap("i20-ai-export-hand-picked-markers") }
        }
    }
}
