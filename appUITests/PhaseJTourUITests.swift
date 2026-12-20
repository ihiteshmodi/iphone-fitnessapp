import XCTest

/// Screenshot tour for the round-4 UI gate (meal default times and live heart-rate banner switches in Profile & Defaults,
/// Daily Targets macro rows, meal rename, Previously Stopped chip and sheet, "Use default" prompt, food template button,
/// Zone 4–5 weekly detail, pushed Calisthenics screen with heart-rate widget, global live heart-rate banner, Bloodwork Changes
/// and Markers search, AI export checklist, WHOOP compressed export, Progress rules and deload banner).
/// Run it on a copy of the owner's real data (nothing here asserts; a missing screen is saved as a "-MISSING" shot):
///   UI_SEED_DB=<copy of fitness.sqlite> UI_WHOOP_SEED_DB=<slim copy of whoop.sqlite> scripts/run-ui-tests.sh PhaseJTourUITests
final class PhaseJTourUITests: PhaseJTestCase {
    private func launch(tab: Int) { launch(tab: tab, keepGoingAfterFailure: true); sleep(2) }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @discardableResult
    private func open(_ target: XCUIElement, snap name: String) -> Bool {
        guard reveal(target) else { snap("\(name)-MISSING"); return false }
        target.tap()
        sleep(1)
        snap(name)
        return true
    }

    private func goBack() {
        if app.navigationBars.buttons.firstMatch.exists { app.navigationBars.buttons.firstMatch.tap(); sleep(1) }
    }

    // MARK: Profile & Defaults

    func testJ1a_DefaultsMealTimeRows() {
        launch(tab: 4)
        guard open(element("app-defaults-row"), snap: "j01-profile-and-defaults") else { return }
        if reveal(element(prefix: "defaults-meal-time-", except: ["defaults-meal-time-remove-"])) { snap("j02-defaults-meal-rows-one-per-plan-meal") }
        else { snap("j02-defaults-meal-rows-MISSING") }
        app.swipeUp()
        snap("j03-defaults-meal-rows-saved-times-and-remove")
    }

    func testJ1b_DefaultsHeartRateBannerSwitches() {
        launch(tab: 4)
        guard open(element("app-defaults-row"), snap: "j04-profile-and-defaults-top") else { return }
        if reveal(element("defaults-hr-banner-workout")) { snap("j05-defaults-live-hr-banner-switches") }
        else { snap("j05-defaults-live-hr-banner-switches-MISSING") }
    }

    // MARK: Diet

    func testJ2a_DailyTargetsMacroRows() {
        launch(tab: 2)
        guard open(element("daily-targets-link"), snap: "j06-daily-targets") else { return }
        if reveal(element("target-protein")) {
            snap("j07-daily-targets-protein-carbs-fat-rows")
            element("target-protein").tap()
            sleep(1)
            snap("j08-daily-targets-protein-by-food")
        } else { snap("j07-daily-targets-macro-rows-MISSING") }
    }

    func testJ2b_PlanRenameMeal() {
        launch(tab: 2)
        guard element("diet-segment-plan").waitForExistence(timeout: 15) else { snap("j09-diet-MISSING"); return }
        element("diet-segment-plan").tap()
        sleep(1)
        let rename = element(prefix: "plan-rename-")
        guard open(rename, snap: "j09-plan-rename-meal-alert") else { return }
        if app.alerts.buttons["Cancel"].exists { app.alerts.buttons["Cancel"].tap() }
    }

    func testJ2c_PreviouslyStoppedChipAndSheet() {
        launch(tab: 2)
        guard element("diet-segment-foods").waitForExistence(timeout: 15) else { snap("j10-foods-MISSING"); return }
        element("diet-segment-foods").tap()
        sleep(1)
        let search = app.textFields["foods-search-field"]
        if search.waitForExistence(timeout: 5) { search.tap(); search.typeText("Gokhru"); sleep(2) }
        let row = element("food-row-Gokhru")
        guard open(row, snap: "j10-previously-stopped-chip-in-foods-row") else { return }
        snap("j11-food-form-with-stopped-note")
    }

    func testJ2d_FoodTemplateButton() {
        launch(tab: 2)
        guard element("diet-segment-foods").waitForExistence(timeout: 15) else { snap("j12-foods-MISSING"); return }
        element("diet-segment-foods").tap()
        sleep(1)
        if reveal(element("foods-export-template-button"), swipes: 4) { snap("j12-foods-export-blank-template-button") }
        else { snap("j12-foods-export-blank-template-button-MISSING") }
    }

    func testJ2e_UseDefaultMealTimePrompt() {
        launch(tab: 2)
        guard element("diet-total-calories").waitForExistence(timeout: 15) else { snap("j13-diet-MISSING"); return }
        let header = element(prefix: "diet-meal-", except: ["diet-meal-time-", "diet-meal-profile-"])
        if reveal(header) {
            header.tap()
            sleep(1)
            snap("j13-diet-meal-ticked-use-default-prompt")
        } else { snap("j13-diet-meal-header-MISSING") }
    }

    // MARK: Workout

    func testJ3a_ZoneFourAndFiveWeeklyDetail() {
        launch(tab: 0)
        guard open(element("workout-zone45-card"), snap: "j14-zone-4-5-weekly-detail") else { return }
        if app.buttons["Done"].exists { app.buttons["Done"].firstMatch.tap() }
    }

    func testJ3b_CalisthenicsStepScreen() {
        launch(tab: 0)
        guard open(element(prefix: "calisthenics-slot-card-"), snap: "j15-calisthenics-step-pushed-with-live-hr-widget") else { return }
        app.swipeUp()
        snap("j16-calisthenics-step-lower")
    }

    func testJ3c_GlobalLiveHeartRateBanner() {
        launch(tab: 4)
        if open(element("app-defaults-row"), snap: "j17-defaults-before-turning-body-banner-on"), reveal(element("defaults-hr-banner-body")) {
            element("defaults-hr-banner-body").coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            sleep(1)
            snap("j18-defaults-body-banner-switched-on")
            if app.buttons["app-defaults-save"].exists { app.buttons["app-defaults-save"].tap(); sleep(1) }
        }
        app.tabButton("Workout").tap()
        sleep(1)
        if element("workout-start-session-button").waitForExistence(timeout: 8) {
            element("workout-start-session-button").tap()
            sleep(2)
            snap("j19-workout-tab-banner-while-workout-active")
            app.tabButton("Body").tap()
            sleep(2)
            snap("j20-body-tab-banner-switched-on")
            app.tabButton("Diet").tap()
            sleep(2)
            snap("j21-diet-tab-banner-off")
        } else { snap("j19-workout-start-MISSING") }
    }

    // MARK: Bloodwork

    func testJ4a_BloodworkChangesView() {
        launch(tab: 1)
        guard element("labs-entry").waitForExistence(timeout: 8) || reveal(element("labs-entry"), swipes: 12) else {
            snap("j22-bloodwork-hidden-catalogue-not-bundled-MISSING"); return
        }
        element("labs-entry").tap()
        sleep(2)
        if element("labs-confirm-male").exists { element("labs-confirm-male").tap(); sleep(1) }
        guard open(element("labs-open-dashboard"), snap: "j22-bloodwork-dashboard-with-changes-row") else { return }
        if open(element("labs-dashboard-open-changes"), snap: "j23-bloodwork-changes-overall") {
            let range = element("labs-changes-range")
            if range.exists { range.tap(); sleep(1); snap("j24-bloodwork-changes-range-choices") }
        }
    }

    func testJ4b_BloodworkMarkersSearch() {
        launch(tab: 1)
        guard element("labs-entry").waitForExistence(timeout: 8) || reveal(element("labs-entry"), swipes: 12) else {
            snap("j25-markers-hidden-catalogue-not-bundled-MISSING"); return
        }
        element("labs-entry").tap()
        sleep(2)
        if element("labs-confirm-male").exists { element("labs-confirm-male").tap(); sleep(1) }
        guard open(element("labs-marker-library"), snap: "j25-markers-list") else { return }
        // The search box of a pushed screen stays folded away until the list is pulled down.
        let search = app.searchFields.firstMatch
        if !search.waitForExistence(timeout: 3) { app.swipeDown(); sleep(1) }
        if search.waitForExistence(timeout: 5) {
            search.tap()
            search.typeText("vitamin d")
            sleep(2)
            snap("j26-markers-search-vitamin-d")
        } else { snap("j26-markers-search-MISSING") }
    }

    // MARK: More

    func testJ5_AiExportChecklist() {
        launch(tab: 4)
        guard open(element("more-export-ai-analysis"), snap: "j27-ai-export-checklist") else { return }
        let workouts = element("ai-export-section-workouts")
        if workouts.exists { workouts.tap(); sleep(1); snap("j28-ai-export-workouts-switched") }
    }

    func testJ6_WhoopCompressedExportAndImportRow() {
        launch(tab: 4)
        guard reveal(element("more-export-whoop-slim-button")) else { snap("j29-whoop-export-MISSING"); return }
        snap("j29-whoop-export-and-import-buttons")
        element("more-export-whoop-slim-button").tap()
        if element("whoop-backup-status").waitForExistence(timeout: 20) { snap("j30-whoop-export-progress") }
        else if element("whoop-backup-error").exists { snap("j30-whoop-export-error") }
        let finished = NSPredicate(format: "exists == false")
        wait(for: [XCTNSPredicateExpectation(predicate: finished, object: element("whoop-backup-status"))], timeout: 120)
        sleep(2)
        snap("j31-whoop-export-share-sheet")
    }

    // MARK: Progress

    func testJ7_ProgressRulesAndDeloadBanner() {
        launch(tab: 3)
        snap("j32-progress-top")
        if element("coaching-deload-cycle-banner").exists || reveal(element("coaching-deload-cycle-banner"), swipes: 6) { snap("j33-progress-deload-recommended-banner") }
        if reveal(element("coaching-rules-checklist-card"), swipes: 10) {
            snap("j34-progress-rules-checklist")
            app.swipeUp()
            snap("j35-progress-rules-checklist-lower")
        } else { snap("j34-progress-rules-checklist-MISSING") }
    }
}
