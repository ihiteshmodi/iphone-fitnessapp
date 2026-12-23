import XCTest

/// Acceptance UI tests for round 5 (zone detail sheets, live heart-rate banner, zones that follow the profile):
///   UI_SEED_DB=<copy of fitness.sqlite> UI_WHOOP_SEED_DB=<slim copy of whoop.sqlite> scripts/run-ui-tests.sh PhaseKUITests
/// They need a WHOOP database with heart-rate minutes in the last weeks; without one they are skipped.
final class PhaseKUITests: PhaseJTestCase {
    private func launch(tab: Int) { launch(tab: tab, keepGoingAfterFailure: false) }

    private func requireWhoopData() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: UITestSeed.sharedWhoopPath), "no WHOOP database staged (UI_WHOOP_SEED_DB)")
    }

    private func openZoneSheet(_ cardId: String) {
        tap(cardId)
        XCTAssertTrue(element("zone-breakdown-total").waitForExistence(timeout: 20), "the zone sheet opens")
    }

    private func closeZoneSheet() {
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(element("workout-zone2-card").waitForExistence(timeout: 8))
    }

    private func switchBannerOn(_ section: String) {
        openProfileAndDefaults()
        let toggle = element("defaults-hr-banner-\(section)")
        XCTAssertTrue(reveal(toggle))
        if toggle.value as? String != "1" { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap() }
        XCTAssertEqual(toggle.value as? String, "1")
        app.buttons["app-defaults-save"].tap()
    }

    // MARK: Prev Week

    func testPrevWeekMovesTheDatesBackSevenDaysAndChangesTheHeader() throws {
        try requireWhoopData()
        launch(tab: 0)
        openZoneSheet("workout-zone2-card")
        let range = element("zone-breakdown-range")
        let thisWeek = range.label
        let thisHeader = element("zone-breakdown-total").label
        XCTAssertTrue(element("zone-breakdown-next").exists && !element("zone-breakdown-next").isEnabled, "today's window cannot step forward")

        element("zone-breakdown-prev").tap()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone.current
        let thisDays = dates(in: thisWeek, formatter: formatter)
        XCTAssertEqual(thisDays.count, 2, "range label reads 'start → end': \(thisWeek)")
        let expected = thisDays.map { formatter.string(from: Calendar.current.date(byAdding: .day, value: -7, to: $0)!) }
        let moved = NSPredicate(format: "label == %@", "\(expected[0]) → \(expected[1])")
        wait(for: [XCTNSPredicateExpectation(predicate: moved, object: range)], timeout: 8)
        XCTAssertNotEqual(element("zone-breakdown-total").label, thisHeader, "the header carries the new dates and totals")
        XCTAssertTrue(element("zone-breakdown-next").isEnabled, "after stepping back, Next Week is offered")

        element("zone-breakdown-next").tap()
        let back = NSPredicate(format: "label == %@", thisWeek)
        wait(for: [XCTNSPredicateExpectation(predicate: back, object: range)], timeout: 8)
        XCTAssertEqual(element("zone-breakdown-total").label, thisHeader)
    }

    func testZoneFourAndFiveSheetStepsBackToAnEmptyWeekWithItsMessage() throws {
        try requireWhoopData()
        launch(tab: 0)
        openZoneSheet("workout-zone45-card")
        for _ in 0..<10 where !element("zone-breakdown-empty").exists {
            element("zone-breakdown-prev").tap()
            _ = element("zone-breakdown-empty").waitForExistence(timeout: 2)
        }
        XCTAssertTrue(element("zone-breakdown-empty").exists, "stepping back far enough reaches a week with no Zone 4–5 minutes")
        XCTAssertEqual(element("zone-breakdown-empty").label, "No Zone 4–5 minutes logged in this range")
        XCTAssertFalse(element("zone-breakdown-target-met").exists, "an empty range shows no badge")
        XCTAssertTrue(element("zone-breakdown-prev").exists && element("zone-breakdown-custom").exists, "the switcher stays")
    }

    // MARK: Live heart-rate banner

    func testBannerShowsOnDietWhileAWorkoutRunsAndIsGoneWhenItEnds() {
        launch(tab: 4)
        switchBannerOn("diet")

        app.tabButton("Diet").tap()
        XCTAssertTrue(element("diet-total-calories").waitForExistence(timeout: 20))
        XCTAssertFalse(element("hr-banner").exists, "no workout is running, so no banner")

        app.tabButton("Workout").tap()
        tap("workout-start-session-button")
        XCTAssertTrue(element("workout-finish-session-button").waitForExistence(timeout: 10))
        app.tabButton("Diet").tap()
        XCTAssertTrue(element("hr-banner").waitForExistence(timeout: 8), "the banner shows on Diet while a workout runs")

        app.tabButton("More").tap()
        sleep(1)
        XCTAssertFalse(element("hr-banner").exists, "the More switch is off to start")

        app.tabButton("Workout").tap()
        tap("workout-finish-session-button")
        // Finishing opens "Review Session"; saving it closes the workout.
        tap("workout-save-session-edits")
        XCTAssertTrue(element("workout-start-session-button").waitForExistence(timeout: 10), "the workout ended")
        app.tabButton("Diet").tap()
        XCTAssertTrue(element("diet-total-calories").waitForExistence(timeout: 10))
        XCTAssertFalse(element("hr-banner").waitForExistence(timeout: 3), "the banner is gone once the workout ends")
    }

    // MARK: Zones follow the profile

    /// The Zone 2 card is several text pieces under one identifier; this finds the one whose label starts with `prefix`.
    private func zone2CardText(startingWith prefix: String) -> String? {
        let pieces = app.buttons.matching(identifier: "workout-zone2-card")
        _ = pieces.firstMatch.waitForExistence(timeout: 10)
        for index in 0..<pieces.count where pieces.element(boundBy: index).label.hasPrefix(prefix) { return pieces.element(boundBy: index).label }
        return nil
    }

    /// The Zone 2 card on the Workout tab reads "Zone 2 (126–146)"; the sheet draws that range on every card's heart-rate track.
    private func zone2RangeOnTheCard() -> String? {
        guard let label = zone2CardText(startingWith: "Zone 2 (") else { return nil }
        return String(label.dropFirst("Zone 2 (".count).dropLast())
    }

    /// Every session card that shows heart rates carries `range` on its track.
    private func assertSheetUses(range: String, requireCards: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'zone-breakdown-row-'"))
        _ = rows.firstMatch.waitForExistence(timeout: 10)
        var withTrack = 0
        for index in 0..<rows.count {
            let label = rows.element(boundBy: index).label
            guard label.contains("Avg ") else { continue }
            withTrack += 1
            XCTAssertTrue(label.contains("\(range) bpm"), "card \(index) shows the track \(range) bpm: \(label)", file: file, line: line)
        }
        if requireCards { XCTAssertGreaterThan(withTrack, 0, "at least one Zone 2 card with heart rates is on show", file: file, line: line) }
    }

    private func sheetMinutes() -> Int? {
        Int(element("zone-breakdown-total").label.split(separator: " ").first ?? "")
    }

    /// The card reads "366/150m · 0m left".
    private func cardMinutes() -> Int? {
        let pieces = app.buttons.matching(identifier: "workout-zone2-card")
        for index in 0..<pieces.count where pieces.element(boundBy: index).label.contains("/150m") {
            return Int(pieces.element(boundBy: index).label.components(separatedBy: "/").first ?? "")
        }
        return nil
    }

    func testZonesFollowANewTestedMaxHeartRate() throws {
        try requireWhoopData()
        launch(tab: 0)
        let before = try XCTUnwrap(zone2RangeOnTheCard(), "the Zone 2 card shows its bpm range")
        openZoneSheet("workout-zone2-card")
        assertSheetUses(range: before)
        closeZoneSheet()

        // 195 is above the age-based estimate for the owner's age, so it becomes the ceiling and Zone 2 moves up. The exact
        // bpm depend on the resting heart rate the app has on file, so the screens are compared with each other, not with a fixed range.
        app.tabButton("More").tap()
        openProfileAndDefaults()
        let maxHr = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Optional BPM'")).firstMatch
        XCTAssertTrue(reveal(maxHr))
        clearAndType("195", into: maxHr)
        // The five zone rows read "lo–hi bpm"; Zone 2 is the second.
        let zoneRanges = app.staticTexts.matching(NSPredicate(format: "label MATCHES '^[0-9]+–[0-9]+ bpm$'"))
        XCTAssertTrue(zoneRanges.element(boundBy: 1).waitForExistence(timeout: 5), "Defaults lists the zone ranges")
        let preview = zoneRanges.element(boundBy: 1).label
        app.buttons["app-defaults-save"].tap()
        app.goBack() // the number pad has no return key; leaving the screen closes it and uncovers the tab bar

        app.tabButton("Workout").tap()
        let after = try XCTUnwrap(zone2RangeOnTheCard())
        XCTAssertNotEqual(after, before, "the Workout card follows the tested max heart rate")
        XCTAssertTrue(preview.contains("\(after) bpm"), "Profile & Defaults previewed the range the card now shows: \(preview) vs \(after)")
        let cardTotal = cardMinutes()
        openZoneSheet("workout-zone2-card")
        assertSheetUses(range: after, requireCards: false)
        XCTAssertEqual(sheetMinutes(), cardTotal, "the sheet counts minutes with the same bounds as the card")
    }

    func testZonesFollowHandSetBounds() throws {
        try requireWhoopData()
        launch(tab: 0)
        let before = try XCTUnwrap(zone2RangeOnTheCard())

        app.tabButton("More").tap()
        openProfileAndDefaults()
        let mode = element("defaults-hr-zone-mode-picker")
        XCTAssertTrue(reveal(mode))
        mode.buttons["Manual 5-Zone"].tap()
        let zone2Floor = app.steppers.matching(NSPredicate(format: "label BEGINSWITH 'Zone 2 floor'")).firstMatch
        XCTAssertTrue(reveal(zone2Floor), "the manual mode offers a floor stepper per zone")
        for _ in 0..<5 { zone2Floor.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap() }
        let newFloor = zone2Floor.label.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }.compactMap(Int.init).last
        app.buttons["app-defaults-save"].tap()

        app.tabButton("Workout").tap()
        let after = try XCTUnwrap(zone2RangeOnTheCard())
        XCTAssertNotEqual(after, before, "the card moved with the hand-set bounds")
        XCTAssertTrue(after.hasPrefix("\(newFloor ?? -1)–"), "Zone 2 now starts at the floor that was set: \(after)")
        let cardTotal = cardMinutes()
        openZoneSheet("workout-zone2-card")
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'zone-breakdown-row-'"))
        _ = rows.firstMatch.waitForExistence(timeout: 10)
        for index in 0..<rows.count where rows.element(boundBy: index).label.contains("Avg ") {
            XCTAssertTrue(rows.element(boundBy: index).label.contains("\(after) bpm"))
        }
        XCTAssertEqual(sheetMinutes(), cardTotal, "the sheet counts minutes with the same bounds as the card")
    }

    func testZonesFollowANewAge() throws {
        try requireWhoopData()
        launch(tab: 0)
        let before = try XCTUnwrap(zone2RangeOnTheCard(), "the Zone 2 card shows its bpm range")

        // The zones use the highest heart rate seen in the data when it is above the age-based estimate, so only a younger
        // age (a higher estimate) can move them; 2005 makes the estimate higher than anything in the data.
        app.tabButton("More").tap()
        openProfileAndDefaults()
        let picker = element("defaults-birth-date-picker")
        XCTAssertTrue(reveal(picker))
        let ageLine = app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' yrs · '")).firstMatch
        let ageBefore = ageLine.label
        picker.buttons.firstMatch.tap()
        // The same button switches between the calendar and the year wheels, and its name changes with it.
        let monthYear = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'DatePicker.Show' OR identifier BEGINSWITH 'DatePicker.Hide'")).firstMatch
        XCTAssertTrue(monthYear.waitForExistence(timeout: 5), "the date picker opens its calendar")
        monthYear.tap()
        let yearWheel = app.pickerWheels.element(boundBy: 1)
        XCTAssertTrue(yearWheel.waitForExistence(timeout: 5))
        yearWheel.adjust(toPickerWheelValue: "2005")
        monthYear.tap() // back to the calendar, then pick a day: choosing the year alone does not change the date
        let day = app.buttons.matching(NSPredicate(format: "label CONTAINS '2005'")).element(boundBy: 14)
        if day.waitForExistence(timeout: 5) { day.tap() }
        let dismiss = app.otherElements["PopoverDismissRegion"].firstMatch
        if dismiss.waitForExistence(timeout: 3) { dismiss.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap() }
        sleep(1)
        XCTAssertNotEqual(ageLine.label, ageBefore, "the profile shows the new age")
        let ageAfter = ageLine.label
        app.buttons["app-defaults-save"].tap()
        sleep(1)
        let saveAlert = app.alerts.allElementsBoundByIndex.map { $0.staticTexts.allElementsBoundByIndex.map(\.label) }
        XCTAssertTrue(saveAlert.isEmpty, "saving the profile failed: \(saveAlert)")

        app.tabButton("Workout").tap()
        // The zones are worked out in the background after a save, so give the card a moment to pick them up.
        for _ in 0..<10 where zone2RangeOnTheCard() == before { sleep(1) }
        let after = try XCTUnwrap(zone2RangeOnTheCard())
        XCTAssertNotEqual(after, before, "the Workout card follows the new age; profile \(ageBefore) -> \(ageAfter) alerts=\(app.alerts.allElementsBoundByIndex.map(\.label)) \(app.alerts.staticTexts.allElementsBoundByIndex.map(\.label))")
        let cardTotal = cardMinutes()
        openZoneSheet("workout-zone2-card")
        assertSheetUses(range: after, requireCards: false)
        XCTAssertEqual(sheetMinutes(), cardTotal, "the sheet counts minutes with the same bounds as the card")
    }

    // MARK: Helpers

    private func dates(in label: String, formatter: DateFormatter) -> [Date] {
        label.components(separatedBy: " → ").compactMap { formatter.date(from: $0) }
    }
}
