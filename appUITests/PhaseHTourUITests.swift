import XCTest

/// Screenshot tour for Phase H (Calisthenics Skill-Tree & DAG Progression + Tendon Lock,
/// Zone-Tinted Active Workout Hero Card, Configurable Weekly Window, Dual-Mode Minute-Wise Steps & Zones Timeline,
/// 24h Waking & Post-Meal HR / Skin Temp Scrubber with +25m Jump Pills, Stress Curve Workout & Meal Annotations,
/// Body Weight 14d X/Y Axes, Foods/Workouts JSON Export/Import, and Fixed Bloodwork JSON Picker):
///   UI_SEED_DB=output/fitness.sqlite UI_WHOOP_SEED_DB=/tmp/whoop-tour-slim.sqlite scripts/run-ui-tests.sh PhaseHTourUITests
final class PhaseHTourUITests: XCTestCase {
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

    func testH1_WorkoutActiveHeroCardWeeklyWindowAndCalisthenicsSlots() {
        launch(tab: 0)
        snap("h01-workout-day1-weekly-window-and-header-skills")

        if element("workout-start-session-button").exists {
            element("workout-start-session-button").tap()
            sleep(1)
            snap("h02-workout-active-zone-tinted-hero-card")
            if element("workout-finish-session-button").exists {
                element("workout-finish-session-button").tap()
                sleep(1)
                if app.buttons["Cancel"].exists {
                    app.buttons["Cancel"].firstMatch.tap()
                    sleep(1)
                }
            }
        }

        if reveal("calisthenics-slot-card-pl_01_full_planche", swipes: 6) {
            snap("h03-workout-calisthenics-slot-cards-and-tendon-lock")
            element("calisthenics-slot-card-pl_01_full_planche").tap()
            sleep(1)
            snap("h04-calisthenics-step-log-and-tendon-safety-sheet")
            if app.navigationBars.buttons.firstMatch.exists {
                app.navigationBars.buttons.firstMatch.tap()
                sleep(1)
            }
        }
    }

    func testH2_CalisthenicsSkillTreeAndInAppEditor() {
        launch(tab: 0)
        if open("workout-open-calisthenics-tree", snap: "h05-calisthenics-skill-tree-5-pipelines-top", swipes: 2) {
            app.swipeUp()
            app.swipeUp()
            snap("h06-calisthenics-skill-tree-planche-and-human-flag")
            if reveal("calisthenics-edit-btn-pl_01_full_planche", swipes: 4) {
                element("calisthenics-edit-btn-pl_01_full_planche").tap()
                sleep(1)
                snap("h07-calisthenics-in-app-node-slot-and-gate-editor")
                if app.buttons["Cancel"].exists {
                    app.buttons["Cancel"].firstMatch.tap()
                    sleep(1)
                }
            }
            goBack()
        }
    }

    func testH3_StepsAndZonesMultiResolutionFocusAndBreakdownModes() {
        launch(tab: 1)
        if open("whoop-open-steps-detail", snap: "h08-steps-1h-selected-vs-all", swipes: 5) {
            if element("whoop-steps-res-5m").exists {
                element("whoop-steps-res-5m").tap()
                sleep(1)
                snap("h09-steps-5m-one-hour-window-focus-picker")
            }
            if element("whoop-steps-mode-selected_breakdown").exists {
                element("whoop-steps-mode-selected_breakdown").tap()
                sleep(1)
                snap("h10-steps-5m-selected-zones-breakdown-mode")
            }
            goBack()
        }
    }

    func testH4_WakingPostMealScrubberStressAnnotationsExplorerAndWeightAxes() {
        launch(tab: 1)
        if open("whoop-open-waking-postmeal", snap: "h11-waking-postmeal-24h-dual-line-and-event-pills", swipes: 6) {
            let wakePill = element("waking-postmeal-pill-wake-2026-11-30")
            let mealPill = element("waking-postmeal-pill-meal-0-450")
            if mealPill.exists {
                mealPill.tap()
                sleep(1)
                snap("h12-waking-postmeal-meal-zoom-plus-25m-scrubber")
            } else if wakePill.exists {
                wakePill.tap()
                sleep(1)
                snap("h12-waking-postmeal-wake-zoom-plus-25m-scrubber")
            }
            goBack()
        }

        if open("whoop-open-stress", snap: "h13-stress-curve-with-meal-and-workout-annotations", swipes: 5) {
            goBack()
        }

        if open("whoop-open-metrics-explorer", snap: "h14-24-metric-trends-with-intraday-hr-binning", swipes: 5) {
            goBack()
        }

        if reveal("body-weight-14d-chart", swipes: 8) {
            snap("h15-body-weight-14d-restored-x-dates-and-kg-y-axis")
        }
    }

    func testH5_FoodsWorkoutsJsonBloodworkPickerAndWeeklyWindowDefaults() {
        // Diet -> Foods JSON export/import buttons
        launch(tab: 2)
        if app.buttons["Foods"].exists {
            app.buttons["Foods"].firstMatch.tap()
            sleep(1)
            snap("h16-diet-foods-export-and-import-json-buttons")
        }

        // Body -> Bloodwork -> JSON Lab Inserter fixed separate Choose File row
        app.tabBars.buttons.element(boundBy: 1).tap()
        sleep(1)
        if open("labs-entry", snap: "h17a-bloodwork-hub", swipes: 7) {
            if open("labs-open-json-inserter", snap: "h17-bloodwork-json-inserter-fixed-choose-file-row", swipes: 4) {
                if element("labs-json-done-button").exists {
                    element("labs-json-done-button").tap()
                    sleep(1)
                }
            }
            goBack()
        }

        // More -> Profile & Defaults (Weekly Window) + Tools (Foods & Workouts JSON) + Plan (Calisthenics)
        app.tabBars.buttons.element(boundBy: 4).tap()
        sleep(1)
        if open("app-defaults-row", snap: "h18a-profile-defaults-top", swipes: 2) {
            app.swipeUp()
            snap("h18-defaults-weekly-window-calendar-vs-rolling")
            goBack()
        }

        if reveal("more-export-foods-json", swipes: 6) {
            snap("h19-more-tools-foods-and-workouts-json-buttons")
        }
        if reveal("more-calisthenics-tree-row", swipes: 6) {
            snap("h20-more-plan-calisthenics-skill-tree-row")
        }
    }
}
