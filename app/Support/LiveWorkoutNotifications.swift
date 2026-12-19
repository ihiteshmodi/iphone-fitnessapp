import FitnessCore
import Foundation
import AudioToolbox
import UserNotifications

/// LiveContainer-safe local notification adapter for 1-second Lock Screen workout HR updates (zero ActivityKit / Live Activities).
final class LiveWorkoutNotificationDispatcher: NSObject, UNUserNotificationCenterDelegate {
    static let shared = LiveWorkoutNotificationDispatcher()
    static let liveCardIdentifier = "com.hitesh.fitnessapp.live-workout-hr"

    private override init() {
        super.init()
    }

    func installDelegate() {
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorizationIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Applies one throttler decision: a direct phone vibration, and/or a notification update (passive unless it is a zone alert).
    func apply(_ decision: LiveWorkoutLockScreenDecision, hero: LiveWorkoutHeroPresentation) {
        if decision.vibratePhone {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
        if decision.shouldPublish {
            updateLiveWorkoutCard(hero: hero, playAlertSound: decision.playAlertSound, isZoneAlert: decision.isZoneAlert)
        }
    }

    func updateLiveWorkoutCard(hero: LiveWorkoutHeroPresentation, playAlertSound: Bool = false, isZoneAlert: Bool = false) {
        let content = UNMutableNotificationContent()
        content.title = hero.lockScreenTitle
        content.body = hero.lockScreenSubtitle
        if playAlertSound {
            content.sound = .default
        }
        if #available(iOS 15.0, *) {
            // Only a zone alert the owner switched on may wake the screen; the live card refresh stays passive.
            content.interruptionLevel = isZoneAlert ? .timeSensitive : .passive
            content.relevanceScore = 1.0
        }
        let request = UNNotificationRequest(
            identifier: Self.liveCardIdentifier,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    func updateLiveWorkoutCard(bpm: Int?, zoneIndex: Int, elapsedSec: Int, sport: String, playAlertSound: Bool = false, isZoneAlert: Bool = false) {
        let content = UNMutableNotificationContent()
        let elapsedText = String(format: "%02d:%02d", max(0, elapsedSec) / 60, max(0, elapsedSec) % 60)
        if let bpm, bpm > 0 {
            let badge = Self.zoneBadge(for: zoneIndex)
            content.title = "\(badge.emoji) \(bpm) BPM · Zone \(zoneIndex) (\(badge.name))"
            content.body = "\(sport) · Elapsed \(elapsedText)"
        } else {
            content.title = "⏱️ Live Workout · \(elapsedText)"
            content.body = "\(sport) · Waiting for WHOOP live HR…"
        }
        if playAlertSound {
            content.sound = .default
        }
        if #available(iOS 15.0, *) {
            // Only a zone alert the owner switched on may wake the screen; the live card refresh stays passive.
            content.interruptionLevel = isZoneAlert ? .timeSensitive : .passive
            content.relevanceScore = 1.0
        }
        let request = UNNotificationRequest(
            identifier: Self.liveCardIdentifier,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    func clearLiveWorkoutCard() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.liveCardIdentifier, "whoop-live-zone-banner"])
        center.removeDeliveredNotifications(withIdentifiers: [Self.liveCardIdentifier, "whoop-live-zone-banner"])
    }

    func postZoneEvent(_ event: WorkoutZoneNotificationEvent) {
        let content = UNMutableNotificationContent()
        content.title = event.title
        content.body = event.body
        content.sound = .default
        if #available(iOS 15.0, *) {
            content.interruptionLevel = .timeSensitive
        }
        let request = UNNotificationRequest(
            identifier: Self.liveCardIdentifier,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if notification.request.identifier == Self.liveCardIdentifier {
            completionHandler([.list])
        } else {
            completionHandler([.banner, .list, .sound])
        }
    }

    private static func zoneBadge(for zone: Int) -> (emoji: String, name: String) {
        switch zone {
        case 1: return ("🔵", "Warm-Up")
        case 2: return ("🟢", "Aerobic")
        case 3: return ("🟡", "Tempo")
        case 4: return ("🟠", "Threshold")
        case 5...: return ("🔴", "VO2 Max")
        default: return ("⚪️", "Easy")
        }
    }
}
