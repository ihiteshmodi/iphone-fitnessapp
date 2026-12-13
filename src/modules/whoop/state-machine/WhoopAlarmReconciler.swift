import Foundation

public enum WhoopAlarmReconcileDecision: Equatable {
    /// The strap has not been asked yet (or has not answered): send `0x43` first.
    case needsRead
    /// The strap holds the right alarm in its own clock: send nothing.
    case alreadyCorrect
    /// Send `0x42` for this wall-clock moment (the caller converts it into the strap's clock).
    case rearm(wallEpochSec: Int64, schedule: WhoopAlarmDaySchedule)
    /// Every alarm is off but the strap still holds one: send `0x45`.
    case disarm
    /// Every alarm is off and the strap holds none: nothing to do.
    case nothingScheduled
}

/// `0x42` SET_ALARM_TIME stores one absolute time in the strap's own clock, not a recurring schedule. This works out what the strap
/// should hold (the next occurrence of the owner's weekly schedule) and whether what it reports matches.
public enum WhoopAlarmReconciler {
    /// A strap alarm within this many seconds of the expected time (in the strap's clock) counts as correct.
    public static let toleranceSec: Int64 = 60

    public static func nextOccurrence(schedules: [WhoopAlarmDaySchedule], afterWallSec: Int64, calendar: Calendar)
        -> (schedule: WhoopAlarmDaySchedule, wallEpochSec: Int64)? {
        let enabled = schedules.filter(\.enabled)
        guard !enabled.isEmpty else { return nil }
        let nowDate = Date(timeIntervalSince1970: TimeInterval(afterWallSec))
        let startOfToday = calendar.startOfDay(for: nowDate)
        var best: (WhoopAlarmDaySchedule, Int64)?
        for dayOffset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else { continue }
            let isoWeekday = (calendar.component(.weekday, from: day) + 5) % 7 + 1 // 1 = Monday ... 7 = Sunday
            for schedule in enabled where schedule.weekday == isoWeekday {
                guard let fire = calendar.date(bySettingHour: schedule.hour, minute: schedule.minute, second: 0, of: day) else { continue }
                let epoch = Int64(fire.timeIntervalSince1970)
                guard epoch > afterWallSec else { continue }
                if best == nil || epoch < best!.1 { best = (schedule, epoch) }
            }
            if best != nil { break }
        }
        return best.map { (schedule: $0.0, wallEpochSec: $0.1) }
    }

    public static func decide(schedules: [WhoopAlarmDaySchedule], nowWallSec: Int64, calendar: Calendar, strapClockDriftSec: Double,
                              strapArmedEpochSec: Int64?, strapAlarmActive: Bool?) -> WhoopAlarmReconcileDecision {
        guard let active = strapAlarmActive else { return .needsRead }
        guard let next = nextOccurrence(schedules: schedules, afterWallSec: nowWallSec, calendar: calendar) else {
            return active ? .disarm : .nothingScheduled
        }
        let drift = strapClockDriftSec.isFinite ? Int64(strapClockDriftSec.rounded()) : 0
        let expectedStrapSec = next.wallEpochSec - drift
        if active, let armed = strapArmedEpochSec, abs(armed - expectedStrapSec) <= toleranceSec {
            return .alreadyCorrect
        }
        return .rearm(wallEpochSec: next.wallEpochSec, schedule: next.schedule)
    }
}
