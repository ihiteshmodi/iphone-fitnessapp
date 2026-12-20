import XCTest

/// Screenshot tour for the round-5 UI gate: Zone 2 and Zone 4–5 detail sheets (this week, previous week, empty week,
/// Custom range), Diet Daily targets (four rows collapsed, one open) and the live heart-rate banner on Body, Diet and
/// Progress while a workout runs.
/// Run it on a copy of the owner's real data (nothing here asserts; a missing screen is saved as a "-MISSING" shot):
///   UI_SEED_DB=<copy of fitness.sqlite> UI_WHOOP_SEED_DB=<slim copy of whoop.sqlite> scripts/run-ui-tests.sh PhaseKTourUITests
final class PhaseKTourUITests: PhaseJTestCase {
    private func launch(tab: Int) { launch(tab: tab, keepGoingAfterFailure: true); sleep(2) }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openZoneSheet(_ cardId: String, shot name: String) -> Bool {
        guard reveal(element(cardId)) else { snap("\(name)-MISSING"); return false }
        element(cardId).tap()
        guard element("zone-breakdown-total").waitForExistence(timeout: 20) else { snap("\(name)-MISSING"); return false }
        sleep(1)
        snap(name)
        return true
    }

    private func stepBack(times: Int) {
        for _ in 0..<times where element("zone-breakdown-prev").exists { element("zone-breakdown-prev").tap(); sleep(1) }
    }

    // MARK: Zone sheets

    func testK1a_Zone2ThisWeekAndPreviousWeek() {
        launch(tab: 0)
        guard openZoneSheet("workout-zone2-card", shot: "k01-zone2-this-week") else { return }
        app.swipeUp()
        snap("k02-zone2-this-week-session-cards")
        app.swipeDown()
        stepBack(times: 1)
        snap("k03-zone2-previous-week")
    }

    func testK1b_Zone45ThisWeekAndPreviousWeek() {
        launch(tab: 0)
        guard openZoneSheet("workout-zone45-card", shot: "k04-zone45-this-week") else { return }
        app.swipeUp()
        snap("k05-zone45-this-week-session-cards")
        app.swipeDown()
        stepBack(times: 1)
        snap("k06-zone45-previous-week")
    }

    func testK1c_Zone45EmptyWeek() {
        launch(tab: 0)
        guard openZoneSheet("workout-zone45-card", shot: "k07-zone45-before-stepping-back") else { return }
        // Steps back until a week with no minutes turns up (the copy of the owner's data starts a few weeks ago).
        for _ in 0..<10 where !element("zone-breakdown-empty").exists { stepBack(times: 1) }
        snap(element("zone-breakdown-empty").exists ? "k08-zone45-empty-week" : "k08-zone45-empty-week-MISSING")
    }

    func testK1d_Zone2CustomRange() {
        launch(tab: 0)
        guard openZoneSheet("workout-zone2-card", shot: "k09-zone2-before-custom") else { return }
        element("zone-breakdown-custom").tap()
        guard element("zone-custom-apply").waitForExistence(timeout: 8) else { snap("k10-zone2-custom-picker-MISSING"); return }
        sleep(1)
        snap("k10-zone2-custom-picker")
        element("zone-custom-apply").tap()
        sleep(2)
        snap("k11-zone2-custom-range-applied")
    }

    // MARK: Diet

    func testK2_DailyTargetsFourRowsAndOneOpen() {
        launch(tab: 2)
        guard reveal(element("daily-targets-link")) else { snap("k12-daily-targets-link-MISSING"); return }
        element("daily-targets-link").tap()
        guard reveal(element("target-protein"), swipes: 4) else { snap("k12-daily-targets-MISSING"); return }
        snap("k12-daily-targets-four-rows-collapsed")
        element("target-protein").tap()
        sleep(1)
        snap("k13-daily-targets-protein-open")
        element("target-fat").tap()
        sleep(1)
        snap("k14-daily-targets-fat-open-with-bracket")
    }

    // MARK: Heart-rate banner

    func testK3_HeartRateBannerOnBodyDietAndProgress() {
        launch(tab: 4)
        guard open(element("app-defaults-row")) else { snap("k15-defaults-MISSING"); return }
        for section in ["body", "diet", "progress"] {
            guard reveal(element("defaults-hr-banner-\(section)")) else { snap("k15-defaults-switch-\(section)-MISSING"); return }
            if element("defaults-hr-banner-\(section)").value as? String != "1" {
                element("defaults-hr-banner-\(section)").coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            }
        }
        snap("k15-defaults-banner-switches-on")
        if element("app-defaults-save").exists { element("app-defaults-save").tap(); sleep(1) }

        app.tabButton("Workout").tap()
        guard element("workout-start-session-button").waitForExistence(timeout: 10) else { snap("k16-workout-start-MISSING"); return }
        element("workout-start-session-button").tap()
        sleep(2)
        for (name, shot) in [("Body", "k16-body-banner"), ("Diet", "k17-diet-banner"), ("Progress", "k18-progress-banner")] {
            app.tabButton(name).tap()
            sleep(2)
            snap(shot)
        }
        app.tabButton("Workout").tap()
        if element("workout-finish-session-button").waitForExistence(timeout: 8) { element("workout-finish-session-button").tap(); sleep(2) }
        if element("workout-save-session-edits").waitForExistence(timeout: 8) { element("workout-save-session-edits").tap() }
    }

    @discardableResult
    private func open(_ target: XCUIElement) -> Bool {
        guard reveal(target) else { return false }
        target.tap()
        sleep(1)
        return true
    }
}
