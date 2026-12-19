import XCTest
@testable import FitnessCore

final class HrBannerTests: XCTestCase {
    func testStartingChoiceIsWorkoutOnAndTheOtherThreeOff() {
        let settings = HrBannerSettings()

        XCTAssertEqual(settings.enabledSections, [.workout])
        XCTAssertTrue(settings.isEnabled(.workout))
        XCTAssertFalse(settings.isEnabled(.body))
        XCTAssertFalse(settings.isEnabled(.diet))
        XCTAssertFalse(settings.isEnabled(.progress))
    }

    func testBannerShowsOnlyOnChosenTabsWhileAWorkoutIsActive() {
        var settings = HrBannerSettings()

        XCTAssertTrue(settings.shouldShow(workoutActive: true, tabIndex: 0))
        XCTAssertFalse(settings.shouldShow(workoutActive: true, tabIndex: 1))
        XCTAssertFalse(settings.shouldShow(workoutActive: true, tabIndex: 2))
        XCTAssertFalse(settings.shouldShow(workoutActive: true, tabIndex: 3))

        settings.enabledSections.insert(.body)
        XCTAssertTrue(settings.shouldShow(workoutActive: true, tabIndex: 1))
    }

    func testNoActiveWorkoutMeansNoBannerEvenWithAllSwitchesOn() {
        let all = HrBannerSettings(enabledSections: Set(HrBannerSection.allCases))

        for tab in 0...4 {
            XCTAssertFalse(all.shouldShow(workoutActive: false, tabIndex: tab), "tab \(tab)")
        }
    }

    func testTheMoreTabAndUnknownTabsNeverShowTheBanner() {
        let all = HrBannerSettings(enabledSections: Set(HrBannerSection.allCases))

        XCTAssertFalse(all.shouldShow(workoutActive: true, tabIndex: 4))
        XCTAssertFalse(all.shouldShow(workoutActive: true, tabIndex: 99))
        XCTAssertFalse(all.shouldShow(workoutActive: true, tabIndex: -1))
    }

    func testChoicesAreRememberedAndAFreshAppUsesTheStartingChoice() throws {
        let defaults = AppDefaultsStore(try Database.inMemory())
        XCTAssertEqual(try defaults.load().hrBanner, HrBannerSettings())

        var snap = try defaults.load()
        snap.hrBanner.enabledSections.insert(.body)
        try defaults.save(snap)

        XCTAssertEqual(try defaults.load().hrBanner.enabledSections, [.workout, .body])
    }

    func testSwitchingEverySectionOffIsSavedAndNotMistakenForAMissingChoice() throws {
        let defaults = AppDefaultsStore(try Database.inMemory())
        var snap = try defaults.load()
        snap.hrBanner.enabledSections = []
        try defaults.save(snap)

        XCTAssertEqual(try defaults.load().hrBanner.enabledSections, [])
    }

    func testAMissingChoiceFallsBackToItsOwnStartingValueWhileOthersKeepTheirs() throws {
        let db = try Database.inMemory()
        let defaults = AppDefaultsStore(db)
        try db.execute("INSERT INTO settings (key, value) VALUES ('app_default.hr_banner.body', '1')")

        XCTAssertEqual(try defaults.load().hrBanner.enabledSections, [.workout, .body])
    }
}
