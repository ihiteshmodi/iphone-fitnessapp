import XCTest

/// Screenshot tour for Phase G (Global Search, Body Date Bar & Unified Sleep Canvas, 5-Factor Vitality & Standalone Stress,
/// Workout History & HIIT Numeric Entry, Diet Calorie Sorting & Proportional Fiber & Editable Saved Diets & Planned Stack Baseline,
/// Bloodwork Multi-Profiles & 189-Marker JSON Inserter, and More Profile & Defaults + All-7-Days WHOOP Alarms):
///   UI_SEED_DB=output/fitness.sqlite UI_WHOOP_SEED_DB=/tmp/whoop-slim.sqlite scripts/run-ui-tests.sh PhaseGTourUITests
final class PhaseGTourUITests: XCTestCase {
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
        for _ in 0..<swipes where !(target.exists && target.isHittable && target.frame.maxY < app.frame.maxY - 100) {
            app.swipeUp()
        }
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
        if app.navigationBars.buttons.firstMatch.exists {
            app.navigationBars.buttons.firstMatch.tap()
            sleep(1)
        }
    }

    func testG1_BodySearchDateBarSleepUnifiedSignalsAndRecoveryDrilldown() {
        launch(tab: 1)
        snap("g01-body-top-header-search-and-date-bound-triad")

        if element("body-global-search-button").exists {
            element("body-global-search-button").tap()
            sleep(1)
            snap("g02-global-search-sheet")
            if app.buttons["Done"].exists { app.buttons["Done"].firstMatch.tap(); sleep(1) }
        }

        if open("whoop-triad-recovery", snap: "g03-recovery-tappable-contributors", swipes: 3) {
            goBack()
        }

        if open("whoop-triad-sleep", snap: "g04-sleep-hypnogram-and-edit-span", swipes: 3) {
            app.swipeUp()
            snap("g05-sleep-unified-4-signals-with-28d-baselines")
            goBack()
        }
    }

    func testG2_BodyVitality5FactorsStandaloneStressStepsLineChartAnd24Metrics() {
        launch(tab: 1)
        if open("whoop-open-longevity", snap: "g06-longevity-fitness-age-and-5-factor-vitality", swipes: 4) {
            app.swipeUp()
            snap("g07-longevity-tappable-gompertz-factors")
            goBack()
        }

        if open("whoop-open-stress", snap: "g08-standalone-stress-screen-with-date-selector", swipes: 4) {
            goBack()
        }

        if open("whoop-open-steps-detail", snap: "g09-steps-hourly-line-chart-with-scrubbing", swipes: 5) {
            goBack()
        }

        if open("whoop-open-metrics-explorer", snap: "g10-24-metric-trends-hours-and-units", swipes: 5) {
            goBack()
        }
    }

    func testG3_WorkoutHistoryHiitNumericEntryAndMergedBackGroup() {
        launch(tab: 0)
        snap("g11-workout-tab-with-history-button")

        if open("workout-open-history-button", snap: "g12-workout-daily-history-exercises-hr-and-zones", swipes: 2) {
            goBack()
        }

        if element("workout-open-hiit-button").exists {
            element("workout-open-hiit-button").tap()
            sleep(1)
            snap("g13-hiit-direct-numeric-entry-and-presets")
            if element("hiit-done-button").exists {
                element("hiit-done-button").tap()
                sleep(1)
            } else if app.buttons["Done"].exists {
                app.buttons["Done"].firstMatch.tap()
                sleep(1)
            }
        }
    }

    func testG4_DietCalorieSortProportionalFiberSavedDietEditorAndStackBuilder() {
        launch(tab: 2)
        snap("g14-diet-today-calorie-sorted-meals")

        if open("daily-targets-link", snap: "g15-daily-targets-proportional-fiber", swipes: 3) {
            goBack()
        }

        if app.buttons["Plan"].exists {
            app.buttons["Plan"].firstMatch.tap()
            sleep(1)
            snap("g16-diet-plan-calorie-sorted-items")
            if open("plan-saved-diets", snap: "g17-saved-diets-preview-and-edit", swipes: 2) {
                goBack()
            }
        }
    }

    func testG5_BloodworkProfiles189MarkerJsonAndMoreProfileDefaultsAlarms() {
        launch(tab: 1)
        if open("labs-entry", snap: "g18-bloodwork-profile-switcher-bar", swipes: 7) {
            if element("labs-manage-profiles-button").exists {
                element("labs-manage-profiles-button").tap()
                sleep(1)
                snap("g19-bloodwork-manage-profiles-sheet")
                if app.buttons["Done"].exists { app.buttons["Done"].firstMatch.tap(); sleep(1) }
            }
            if open("labs-open-json-inserter", snap: "g20-bloodwork-189-marker-json-inserter", swipes: 4) {
                if element("labs-json-done-button").exists {
                    element("labs-json-done-button").tap()
                    sleep(1)
                }
            }
            goBack()
        }

        // Switch to More tab (tab 4)
        let moreTab = app.tabBars.buttons.element(boundBy: 4)
        if moreTab.exists {
            moreTab.tap()
            sleep(1)
            snap("g21-more-top-profile-and-defaults-card")

            if open("app-defaults-row", snap: "g22-profile-and-defaults-dob-and-live-weight", swipes: 2) {
                app.swipeUp()
                snap("g23-profile-and-defaults-5-row-hr-zones")
                app.swipeUp()
                app.swipeUp()
                snap("g24-profile-and-defaults-70-90-warmups")
                goBack()
            }

            if open("supplements-row", snap: "g25-supplements-overview", swipes: 5) {
                if open("open-multivitamin-stack", snap: "g26-stack-builder-planned-diet-baseline", swipes: 2) {
                    if element("whatif-mode-picker").exists {
                        element("whatif-mode-picker").buttons.element(boundBy: 1).tap()
                        sleep(1)
                        snap("g27-stack-builder-with-planned-food-picker")
                    }
                    goBack()
                }
                goBack()
            }

            if open("whoop-band-row", snap: "g28-whoop-band-sync-and-restart-controls", swipes: 5) {
                app.swipeUp()
                snap("g29-whoop-band-apply-all-7-days-alarms")
                goBack()
            }
        }
    }
}
