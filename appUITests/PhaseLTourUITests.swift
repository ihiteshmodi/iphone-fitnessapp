import XCTest

/// Screenshot tour for the round-6 UI gate: a joined night, the More banner and its switch, Metric Explorer Default and
/// Custom, both zone sheets with ticks and Summarize, Workout cards with "types off", Progress Custom mode with presets and
/// switches, and the AI export screen.
/// Run it on a copy of the owner's real data (nothing here asserts; a missing screen is saved as a "-MISSING" shot):
///   TEST_RUNNER_UIGATE_NIGHT=<wake day, yyyy-MM-dd, of a night joined across wake-ups> \
///   UI_SEED_DB=<copy of fitness.sqlite> UI_WHOOP_SEED_DB=<slim copy of whoop.sqlite> scripts/run-ui-tests.sh PhaseLTourUITests
final class PhaseLTourUITests: PhaseJTestCase {
    override func setUp() {
        super.setUp()
        executionTimeAllowance = 180
    }

    private func launch(tab: Int) { launch(tab: tab, keepGoingAfterFailure: true); sleep(2) }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @discardableResult
    private func open(_ target: XCUIElement, else missing: String) -> Bool {
        guard reveal(target) else { snap("\(missing)-MISSING"); return false }
        target.tap()
        sleep(1)
        return true
    }

    private func switchOn(_ toggle: XCUIElement) {
        if toggle.value as? String != "1" { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap() }
    }

    // MARK: Sleep

    func testL1_SleepScreenOfAJoinedNight() {
        launch(tab: 1)
        guard open(element("whoop-triad-sleep"), else: "l01-sleep"),
              element("whoop-detail-prev-day").waitForExistence(timeout: 20) else { return }
        if let night = ProcessInfo.processInfo.environment["UIGATE_NIGHT"] {
            let header = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "ASLEEP · \(night)")).firstMatch
            for _ in 0..<20 where !header.waitForExistence(timeout: 3) { element("whoop-detail-prev-day").tap() }
            if !header.exists { snap("l01-sleep-night-MISSING") }
        }
        sleep(1)
        snap("l01-sleep-joined-night")
        app.swipeUp()
        snap("l02-sleep-stages-with-awake")
    }

    // MARK: More banner

    func testL2_MoreBannerAndItsSwitch() {
        launch(tab: 4)
        guard open(element("app-defaults-row"), else: "l03-defaults"),
              reveal(element("defaults-hr-banner-more")) else { snap("l03-defaults-more-switch-MISSING"); return }
        switchOn(element("defaults-hr-banner-more"))
        snap("l03-defaults-show-on-more-switch")
        element("app-defaults-save").tap()
        sleep(1)
        app.goBack()

        app.tabButton("Workout").tap()
        guard open(element("workout-start-session-button"), else: "l04-start-workout") else { return }
        app.tabButton("More").tap()
        sleep(2)
        snap("l04-more-banner-during-workout")

        app.tabButton("Workout").tap()
        if element("workout-finish-session-button").waitForExistence(timeout: 8) { element("workout-finish-session-button").tap(); sleep(2) }
        if element("workout-save-session-edits").waitForExistence(timeout: 8) { element("workout-save-session-edits").tap() }
    }

    // MARK: Metric Explorer

    func testL3_ExplorerDefaultAndCustomBand() {
        launch(tab: 1)
        guard open(element("whoop-open-metrics-explorer"), else: "l05-explorer"),
              open(element("whoop-explorer-metric-picker"), else: "l05-explorer-picker") else { return }
        let totalSleep = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Total Sleep Duration'")).firstMatch
        guard open(totalSleep, else: "l05-explorer-total-sleep") else { return }
        let mode = element("whoop-explorer-band-mode")
        guard reveal(mode) else { snap("l05-explorer-band-switch-MISSING"); return }
        if mode.buttons["Default"].exists { mode.buttons["Default"].tap(); sleep(1) }
        snap("l05-explorer-default-band")

        mode.buttons["Custom"].tap()
        sleep(1)
        let lower = element("whoop-explorer-band-lower")
        guard reveal(lower) else { snap("l06-explorer-custom-fields-MISSING"); return }
        clearAndType("5.0", into: lower)
        clearAndType("8.0", into: element("whoop-explorer-band-upper"))
        element("whoop-explorer-band-save").tap()
        sleep(2)
        snap("l06-explorer-custom-band-5-to-8")
    }

    // MARK: Zone sheets

    private func zoneSheetTour(card: String, prefix: (ticks: String, unticked: String, summary: String)) {
        launch(tab: 0)
        guard open(element(card), else: prefix.ticks), element("zone-breakdown-total").waitForExistence(timeout: 30) else {
            snap("\(prefix.ticks)-sheet-MISSING"); return
        }
        sleep(1)
        snap(prefix.ticks)
        guard open(element("zone-tick-Post-Meal Walk"), else: prefix.unticked) else { return }
        snap(prefix.unticked)
        let summarize = element("zone-breakdown-summarize")
        guard reveal(summarize) else { snap("\(prefix.summary)-MISSING"); return }
        switchOn(summarize)
        sleep(1)
        app.swipeUp()
        snap(prefix.summary)
    }

    func testL4a_Zone2SheetTicksAndSummarize() {
        zoneSheetTour(card: "workout-zone2-card",
                      prefix: ("l07-zone2-sheet-all-ticked", "l08-zone2-sheet-walk-unticked", "l09-zone2-summarize"))
    }

    func testL4b_Zone45SheetTicksAndSummarize() {
        zoneSheetTour(card: "workout-zone45-card",
                      prefix: ("l10-zone45-sheet-all-ticked", "l11-zone45-sheet-walk-unticked", "l12-zone45-summarize"))
    }

    // MARK: Workout cards

    private func untick(_ types: [String], inSheetOf card: String) -> Bool {
        guard open(element(card), else: "l13-\(card)"), element("zone-breakdown-total").waitForExistence(timeout: 30) else { return false }
        for type in types {
            guard open(element("zone-tick-\(type)"), else: "l13-tick-\(type)") else { return false }
        }
        app.buttons["Done"].firstMatch.tap()
        sleep(2)
        return true
    }

    func testL5_WorkoutCardsWithTypesOff() {
        launch(tab: 0)
        guard untick(["Post-Meal Walk", "Outside workouts"], inSheetOf: "workout-zone2-card"),
              untick(["Strength"], inSheetOf: "workout-zone45-card") else { return }
        reveal(element("workout-zone2-card"))
        snap("l13-workout-cards-types-off")
    }

    // MARK: Progress Custom mode

    private func activateCustomMode(shot: String) -> Bool {
        launch(tab: 3)
        guard open(element("coaching-mode-custom"), else: shot) else { return false }
        let activate = element("coaching-activate-previewed-mode")
        if activate.waitForExistence(timeout: 5) && reveal(activate) { activate.tap(); sleep(3) }
        return true
    }

    func testL6a_ProgressCustomModeAndPresets() {
        launch(tab: 3)
        guard open(element("coaching-mode-custom"), else: "l14-custom") else { return }
        snap("l14-progress-custom-preview")
        let activate = element("coaching-activate-previewed-mode")
        if reveal(activate) { activate.tap(); sleep(3) }
        let preset = element("custom-preset-Max Cardiovascular Health")
        guard reveal(element("custom-setup-save")) else { snap("l15-custom-setup-MISSING"); return }
        snap("l15-custom-setup-starting-slots")
        for (name, shot) in [("Max Cardiovascular Health", "l16-custom-preset-cardio"), ("Full Optimization", "l17-custom-preset-full")] {
            for _ in 0..<6 where !(preset.isHittable) { app.swipeDown() }
            guard open(element("custom-preset-\(name)"), else: shot) else { return }
            sleep(2)
            snap(shot)
        }
        app.tabButton("Workout").tap()
        sleep(3)
        reveal(element("workout-zone2-card"))
        snap("l18-workout-cards-custom-full-optimization")
    }

    func testL6b_ProgressCustomSafetySwitches() {
        guard activateCustomMode(shot: "l19-custom") else { return }
        for name in ["grayZone", "splitAndCap", "highIntensity", "aerobicCeiling"] {
            let toggle = element("custom-switch-\(name)")
            guard reveal(toggle) else { snap("l19-switch-\(name)-MISSING"); return }
            switchOn(toggle)
            sleep(2)
        }
        for _ in 0..<6 where !(element("custom-switch-grayZone").isHittable) { app.swipeDown() }
        snap("l19-custom-switches-general-and-vo2")
        reveal(element("custom-switch-threeWeekCycle"))
        snap("l20-custom-switches-hrv-and-rhr")
        app.swipeUp()
        app.swipeUp()
        snap("l21-custom-check-lines")
    }

    // MARK: Export

    func testL7_ExportScreen() {
        launch(tab: 4)
        guard open(element("more-export-ai-analysis"), else: "l22-export") else { return }
        snap("l22-export-screen")
        reveal(element("ai-export-button"))
        snap("l23-export-screen-range-and-markers")
    }
}
