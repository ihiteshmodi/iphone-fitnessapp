import XCTest

/// Helpers shared by the Phase J (round 4) tour and acceptance tests, so both classes drive the screens the same way.
class PhaseJTestCase: XCTestCase {
    var app: XCUIApplication!

    func launch(tab: Int, keepGoingAfterFailure: Bool) {
        continueAfterFailure = keepGoingAfterFailure
        app = XCUIApplication()
        app.launchArguments = UITestSeed.launchArguments + ["-UITestInitialTab", "\(tab)"]
        app.launch()
    }

    func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// The first element whose identifier starts with `prefix` and does not start with any of `except`.
    func element(prefix: String, except: [String] = []) -> XCUIElement {
        var format = "identifier BEGINSWITH %@"
        var args: [Any] = [prefix]
        for skip in except {
            format += " AND NOT (identifier BEGINSWITH %@)"
            args.append(skip)
        }
        return app.descendants(matching: .any).matching(NSPredicate(format: format, argumentArray: args)).firstMatch
    }

    /// Scrolls until the element can be tapped above the floating tab bar.
    @discardableResult
    func reveal(_ target: XCUIElement, swipes: Int = 10) -> Bool {
        _ = target.waitForExistence(timeout: 8)
        for _ in 0..<swipes where !(target.exists && target.isHittable && target.frame.maxY < app.frame.maxY - 110) { app.swipeUp() }
        return target.exists && target.isHittable
    }

    func tap(_ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(reveal(target), "cannot reach \(target)", file: file, line: line)
        target.tap()
    }

    func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        tap(element(id), file: file, line: line)
    }

    /// Replaces the text of a field. Selecting everything by triple tap sometimes misses, so it checks the result and falls
    /// back to the long-press "Select All" menu.
    func clearAndType(_ text: String, into field: XCUIElement) {
        for attempt in 0..<3 {
            field.tap()
            if attempt == 0 {
                field.tap(withNumberOfTaps: 3, numberOfTouches: 1)
            } else {
                field.press(forDuration: 1.0)
                if app.menuItems["Select All"].waitForExistence(timeout: 2) { app.menuItems["Select All"].tap() }
            }
            field.typeText(text)
            if (field.value as? String) == text { return }
        }
    }

    func openProfileAndDefaults() {
        tap("app-defaults-row")
        XCTAssertTrue(app.navigationBars["Profile & Defaults"].waitForExistence(timeout: 8))
    }
}
