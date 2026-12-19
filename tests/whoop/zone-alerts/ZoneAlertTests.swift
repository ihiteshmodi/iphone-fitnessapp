import XCTest
@testable import FitnessCore

final class ZoneAlertTests: XCTestCase {
    private func zoneChange(_ alerts: ZoneChangeAlerts) -> LiveWorkoutLockScreenDecision {
        var throttler = LiveWorkoutLockScreenThrottler(refreshIntervalSec: 15)
        _ = throttler.evaluate(tsSec: 1_000, zoneIndex: 1, alerts: alerts)
        return throttler.evaluate(tsSec: 1_004, zoneIndex: 2, alerts: alerts)
    }

    func testBothSwitchesOffMeansAZoneChangeIsSilent() {
        let decision = zoneChange(.silent)

        XCTAssertFalse(decision.shouldPublish)
        XCTAssertFalse(decision.playAlertSound)
    }

    func testVibrateOnlyVibratesThePhoneButPostsNoNotificationAndNoSound() {
        let decision = zoneChange(ZoneChangeAlerts(vibrate: true, wakeScreen: false))

        XCTAssertFalse(decision.shouldPublish)
        XCTAssertFalse(decision.playAlertSound)
        XCTAssertTrue(decision.vibratePhone)
    }

    func testWakeScreenOnlyPostsATimeSensitiveBannerWithoutASound() {
        let decision = zoneChange(ZoneChangeAlerts(vibrate: false, wakeScreen: true))

        XCTAssertTrue(decision.shouldPublish)
        XCTAssertTrue(decision.isZoneAlert)
        XCTAssertFalse(decision.playAlertSound)
        XCTAssertFalse(decision.vibratePhone)
    }

    func testBothOnPostsOneBannerWithTheSoundAndDoesNotVibrateASecondTime() {
        let decision = zoneChange(ZoneChangeAlerts(vibrate: true, wakeScreen: true))

        XCTAssertTrue(decision.shouldPublish)
        XCTAssertTrue(decision.isZoneAlert)
        XCTAssertTrue(decision.playAlertSound)
        XCTAssertFalse(decision.vibratePhone)
    }

    func testFirstSampleAndPeriodicRefreshAreSilentCardsNotZoneAlerts() {
        var throttler = LiveWorkoutLockScreenThrottler(refreshIntervalSec: 15)
        let first = throttler.evaluate(tsSec: 1_000, zoneIndex: 2, alerts: .silent)
        let refresh = throttler.evaluate(tsSec: 1_016, zoneIndex: 2, alerts: .silent)

        for decision in [first, refresh] {
            XCTAssertTrue(decision.shouldPublish)
            XCTAssertFalse(decision.isZoneAlert)
            XCTAssertFalse(decision.playAlertSound)
            XCTAssertFalse(decision.vibratePhone)
        }
    }

    func testASilentZoneChangeIsRememberedSoItIsNotAnnouncedLater() {
        var throttler = LiveWorkoutLockScreenThrottler(refreshIntervalSec: 15)
        _ = throttler.evaluate(tsSec: 1_000, zoneIndex: 1, alerts: .silent)
        _ = throttler.evaluate(tsSec: 1_004, zoneIndex: 2, alerts: .silent)

        let sameZoneAgain = throttler.evaluate(tsSec: 1_008, zoneIndex: 2, alerts: ZoneChangeAlerts(vibrate: true, wakeScreen: true))

        XCTAssertFalse(sameZoneAgain.shouldPublish)
    }

    func testThePeriodicRefreshStillRunsWhenBothAreOff() {
        var throttler = LiveWorkoutLockScreenThrottler(refreshIntervalSec: 15)
        _ = throttler.evaluate(tsSec: 1_000, zoneIndex: 2, alerts: .silent)

        let refresh = throttler.evaluate(tsSec: 1_016, zoneIndex: 2, alerts: .silent)

        XCTAssertTrue(refresh.shouldPublish)
        XCTAssertFalse(refresh.playAlertSound)
    }

    func testTheSwitchesAreRememberedAndStartOff() throws {
        let defaults = AppDefaultsStore(try Database.inMemory())
        XCTAssertEqual(try defaults.load().zoneChangeAlerts, .silent)

        try defaults.setZoneChangeAlerts(ZoneChangeAlerts(vibrate: true, wakeScreen: false))

        XCTAssertEqual(try defaults.load().zoneChangeAlerts, ZoneChangeAlerts(vibrate: true, wakeScreen: false))
    }
}
