import XCTest
@testable import FitnessCore

final class HrBannerTests: XCTestCase {
    func testStartingChoiceIsWorkoutOnAndTheOthersOff() {
        XCTAssertEqual(HrBannerSettings().enabledSections, [.workout])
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

    func testUnknownTabsNeverShowTheBanner() {
        let all = HrBannerSettings(enabledSections: Set(HrBannerSection.allCases))

        XCTAssertFalse(all.shouldShow(workoutActive: true, tabIndex: 99))
        XCTAssertFalse(all.shouldShow(workoutActive: true, tabIndex: -1))
    }

    func testTheMoreTabShowsTheBannerOnlyWhileItsSwitchIsOn() throws {
        let defaults = AppDefaultsStore(try Database.inMemory())
        let moreTab = 4
        var snap = try defaults.load()
        XCTAssertFalse(snap.hrBanner.shouldShow(workoutActive: true, tabIndex: moreTab))

        snap.hrBanner.enabledSections.insert(.more)
        try defaults.save(snap)
        XCTAssertTrue(try defaults.load().hrBanner.shouldShow(workoutActive: true, tabIndex: moreTab))
        XCTAssertFalse(try defaults.load().hrBanner.shouldShow(workoutActive: false, tabIndex: moreTab))

        snap.hrBanner.enabledSections.remove(.more)
        try defaults.save(snap)
        XCTAssertFalse(try defaults.load().hrBanner.shouldShow(workoutActive: true, tabIndex: moreTab))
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

    func testTheStoredKeysKeepTheirOriginalNames() {
        XCTAssertEqual(HrBannerSection.allCases.map(HrBannerSettings.key), [
            "app_default.hr_banner.workout", "app_default.hr_banner.body",
            "app_default.hr_banner.diet", "app_default.hr_banner.progress",
            "app_default.hr_banner.more",
        ])
    }

    func testSavingASwitchWritesTheSharedKeyAndAChangedKeyIsReadBack() throws {
        let db = try Database.inMemory()
        let defaults = AppDefaultsStore(db)
        func stored(_ section: HrBannerSection) throws -> String? {
            try db.query("SELECT value FROM settings WHERE key = ?", [.text(HrBannerSettings.key(section))]).first?.text("value")
        }

        var snap = try defaults.load()
        snap.hrBanner.enabledSections = [.diet]
        try defaults.save(snap)

        XCTAssertEqual(try stored(.diet), "1")
        XCTAssertEqual(try stored(.workout), "0")

        try db.execute("UPDATE settings SET value = '0' WHERE key = ?", [.text(HrBannerSettings.key(.diet))])
        try db.execute("UPDATE settings SET value = '1' WHERE key = ?", [.text(HrBannerSettings.key(.body))])
        XCTAssertEqual(try defaults.load().hrBanner.enabledSections, [.body])
    }

    func testASwitchChangedInSettingsShowsOnTheNextTabChangeWithoutARestart() throws {
        let defaults = AppDefaultsStore(try Database.inMemory())
        var snap = try defaults.load()
        snap.hrBanner.enabledSections = [.diet, .body]
        try defaults.save(snap)
        let dietTab = 2, bodyTab = 1

        XCTAssertTrue(try defaults.load().hrBanner.shouldShow(workoutActive: true, tabIndex: dietTab))

        snap.hrBanner.enabledSections.remove(.diet)
        try defaults.save(snap)

        let reloaded = try defaults.load().hrBanner
        XCTAssertFalse(reloaded.shouldShow(workoutActive: true, tabIndex: dietTab))
        XCTAssertTrue(reloaded.shouldShow(workoutActive: true, tabIndex: bodyTab))
    }
}
