import Foundation

public enum WhoopCoachingMode: String, CaseIterable, Codable, Equatable, Sendable {
    case generalHealth = "general_health"
    case maximizingVo2Max = "maximizing_vo2_max"
    case maximizingHrv = "maximizing_hrv"
    case reducingRhr = "reducing_rhr"
    case custom = "custom"

    public var title: String {
        switch self {
        case .generalHealth: return "General Health"
        case .maximizingVo2Max: return "Maximizing VO2 Max"
        case .maximizingHrv: return "Maximizing HRV"
        case .reducingRhr: return "Reducing RHR"
        case .custom: return "Custom"
        }
    }
}

public enum Vo2LimiterMode: String, CaseIterable, Codable, Equatable, Sendable {
    case aerobicPower = "aerobic_power"
    case anaerobicBattery = "anaerobic_battery"
    case processingPower = "processing_power"

    public var title: String {
        switch self {
        case .aerobicPower: return "Aerobic Power (80/0/20)"
        case .anaerobicBattery: return "Anaerobic Battery (60/30/10)"
        case .processingPower: return "Processing Power (75/15/10)"
        }
    }
}

public enum HiitTriggerMode: String, CaseIterable, Codable, Equatable, Sendable {
    case time = "time"
    case hrThreshold = "hr_threshold"
    /// Stretch or isometric hold: a get-ready countdown, a hold, repeated for each side or set.
    case hold = "hold"
}

public enum HiitHrGoalMode: String, CaseIterable, Codable, Equatable, Sendable {
    case fixedRounds = "fixed_rounds"
    case totalDuration = "total_duration"
    case openUnlimited = "open_unlimited"

    public var shortTitle: String {
        switch self {
        case .fixedRounds: return "Rounds"
        case .totalDuration: return "Duration"
        case .openUnlimited: return "Open (∞)"
        }
    }
}

public struct HiitPreset: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var mode: HiitTriggerMode
    public var hrGoalMode: HiitHrGoalMode
    public var workSec: Int
    public var restSec: Int
    public var rounds: Int
    public var totalDurationSec: Int
    public var highBpm: Int
    public var lowBpm: Int
    public var position: Int
    /// Timed Hold only: the get-ready countdown before each hold. The hold itself is `workSec` and the sides/sets are `rounds`.
    public var prepSec: Int

    private enum CodingKeys: String, CodingKey {
        case id, name, mode, hrGoalMode, workSec, restSec, rounds, totalDurationSec, highBpm, lowBpm, position, prepSec
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        mode = try c.decode(HiitTriggerMode.self, forKey: .mode)
        hrGoalMode = try c.decode(HiitHrGoalMode.self, forKey: .hrGoalMode)
        workSec = try c.decode(Int.self, forKey: .workSec)
        restSec = try c.decode(Int.self, forKey: .restSec)
        rounds = try c.decode(Int.self, forKey: .rounds)
        totalDurationSec = try c.decode(Int.self, forKey: .totalDurationSec)
        highBpm = try c.decode(Int.self, forKey: .highBpm)
        lowBpm = try c.decode(Int.self, forKey: .lowBpm)
        position = try c.decode(Int.self, forKey: .position)
        // Presets saved before Timed Hold existed have no prep time.
        prepSec = try c.decodeIfPresent(Int.self, forKey: .prepSec) ?? 20
    }

    public init(
        id: String,
        name: String,
        mode: HiitTriggerMode,
        hrGoalMode: HiitHrGoalMode = .fixedRounds,
        workSec: Int = 30,
        restSec: Int = 90,
        rounds: Int = 8,
        totalDurationSec: Int = 1200,
        highBpm: Int = 170,
        lowBpm: Int = 130,
        position: Int = 1,
        prepSec: Int = 20
    ) {
        self.id = id
        self.name = name
        self.mode = mode
        self.hrGoalMode = hrGoalMode
        self.workSec = max(5, workSec)
        self.restSec = max(5, restSec)
        self.rounds = max(1, rounds)
        self.totalDurationSec = max(60, totalDurationSec)
        self.highBpm = max(60, highBpm)
        self.lowBpm = max(40, lowBpm)
        self.position = position
        self.prepSec = max(5, prepSec)
    }
}

public enum WhoopAlarmMode: String, CaseIterable, Codable, Equatable, Sendable {
    case exact = "exact"
    case smart = "smart"

    public var title: String {
        switch self {
        case .exact: return "Normal (Exact)"
        case .smart: return "Smart Wake"
        }
    }
}

public struct WhoopAlarmDaySchedule: Identifiable, Codable, Equatable, Sendable {
    public var id: Int { weekday }
    /// ISO weekday: 1 = Monday ... 7 = Sunday.
    public var weekday: Int
    public var hour: Int
    public var minute: Int
    public var enabled: Bool
    public var smartWindowMinutes: Int

    public var mode: WhoopAlarmMode {
        get { smartWindowMinutes > 0 ? .smart : .exact }
        set {
            switch newValue {
            case .exact:
                smartWindowMinutes = 0
            case .smart:
                if smartWindowMinutes <= 0 { smartWindowMinutes = 15 }
            }
        }
    }

    public init(weekday: Int, hour: Int, minute: Int, enabled: Bool, mode: WhoopAlarmMode? = nil, smartWindowMinutes: Int = 0) {
        self.weekday = min(7, max(1, weekday))
        self.hour = min(23, max(0, hour))
        self.minute = min(59, max(0, minute))
        self.enabled = enabled
        let clampedWindow = min(60, max(0, smartWindowMinutes))
        if let mode {
            switch mode {
            case .exact: self.smartWindowMinutes = 0
            case .smart: self.smartWindowMinutes = clampedWindow > 0 ? clampedWindow : 15
            }
        } else {
            self.smartWindowMinutes = clampedWindow
        }
    }

    public var formattedHm: String { String(format: "%02d:%02d", hour, minute) }
}

/// Converts phone wall-clock alarm targets into the WHOOP strap's own RTC frame (`strapEpoch = wallEpoch - driftSec`)
/// and builds canonical `0x42` (`SET_ALARM_TIME`), `0x43` (`GET_ALARM_TIME`), `0x45` (`DISABLE_ALARM`), and Smart-Wake `0x60` packets.
public enum WhoopSilentAlarmCommands {
    public static func strapAlarmEpochMs(wallAlarmEpochSec: Int64, strapClockDriftSec: Double) -> Int64 {
        let driftRoundedSec = strapClockDriftSec.isFinite ? Int64(strapClockDriftSec.rounded()) : 0
        return max(0, (wallAlarmEpochSec - driftRoundedSec) * 1_000)
    }

    public static func buildSetAlarmFrame(
        seq: UInt8 = 1,
        wallAlarmEpochSec: Int64,
        strapClockDriftSec: Double = 0,
        slot: UInt8 = 1,
        profile: WhoopBandProfile = .gen5
    ) throws -> [UInt8] {
        let strapMs = strapAlarmEpochMs(wallAlarmEpochSec: wallAlarmEpochSec, strapClockDriftSec: strapClockDriftSec)
        if profile.isGen5 {
            return try WhoopCommands.cmdSetAlarmGen5(seq: seq, epochMs: strapMs, slot: slot)
        }
        return WhoopCommands.cmdSetAlarmGen4Rev1(seq: seq, epochMs: strapMs)
    }

    /// Spec §2.4: Gen5 `getAlarmTime` (`0x43`) uses `[0x04, id=1]`, Gen4 uses `[0x01]`.
    public static func buildGetAlarmFrame(seq: UInt8 = 1, slot: UInt8 = 1, profile: WhoopBandProfile = .gen5) -> [UInt8] {
        let payload: [UInt8] = profile.isGen5 ? [0x04, slot] : [0x01]
        return WhoopCommands.buildCommand(seq: seq, opcode: WhoopCmd.getAlarmTime, payload: payload, profile: profile)
    }

    public static func buildDisableAlarmFrame(seq: UInt8 = 1, slot: UInt8? = nil, profile: WhoopBandProfile = .gen5) -> [UInt8] {
        WhoopCommands.cmdDisableAlarm(seq: seq, slot: slot, profile: profile)
    }

    /// Spec §2.3.5: Smart-wake window arms `ENTER_HIGH_FREQ_SYNC (0x60)` at `intervalSeconds = 61 s` (Gen5 rejects `<= 60 s`)
    /// so the phone monitors light sleep staging inside `[wake - smartWindow, wake]` and triggers wrist haptics at light sleep!
    public static func buildSmartWakePollFrame(seq: UInt8 = 2, smartWindowMinutes: Int, profile: WhoopBandProfile = .gen5) throws -> [UInt8]? {
        guard smartWindowMinutes > 0 else { return nil }
        let durSec = min(7200, max(300, smartWindowMinutes * 60 + 600))
        return try WhoopCommands.enterHighFreqSync(seq: seq, intervalSeconds: 61, durationSeconds: durSec, profile: profile)
    }
}

public enum TemperatureUnitPreference: String, CaseIterable, Codable, Equatable, Sendable {
    case celsius = "C"
    case fahrenheit = "F"

    public var label: String {
        switch self {
        case .celsius: return "°C"
        case .fahrenheit: return "°F"
        }
    }

    public func convert(celsius: Double) -> Double {
        switch self {
        case .celsius: return celsius
        case .fahrenheit: return celsius * 9.0 / 5.0 + 32.0
        }
    }

    public func celsius(from shown: Double) -> Double {
        switch self {
        case .celsius: return shown
        case .fahrenheit: return (shown - 32.0) * 5.0 / 9.0
        }
    }

    public func format(celsius: Double) -> String {
        String(format: "%.1f %@", convert(celsius: celsius), label)
    }

    public func formatDelta(deltaCelsius: Double) -> String {
        let scaled = self == .fahrenheit ? (deltaCelsius * 9.0 / 5.0) : deltaCelsius
        return String(format: "%+.2f %@", scaled, label)
    }
}

/// The tabs that can show the live heart-rate banner.
public enum HrBannerSection: String, CaseIterable, Sendable {
    case workout, body, diet, progress, more

    public var title: String {
        switch self {
        case .workout: return "Workout"
        case .body: return "Body"
        case .diet: return "Diet"
        case .progress: return "Progress"
        case .more: return "Show on More"
        }
    }

    /// The position of the tab in the tab bar.
    public init?(tabIndex: Int) {
        switch tabIndex {
        case 0: self = .workout
        case 1: self = .body
        case 2: self = .diet
        case 3: self = .progress
        case 4: self = .more
        default: return nil
        }
    }
}

/// Which tabs show the live heart-rate banner while a workout is active. Only Workout is on to start with.
public struct HrBannerSettings: Equatable, Sendable {
    public var enabledSections: Set<HrBannerSection>

    public init(enabledSections: Set<HrBannerSection> = [.workout]) {
        self.enabledSections = enabledSections
    }

    public func isEnabled(_ section: HrBannerSection) -> Bool { enabledSections.contains(section) }

    public func shouldShow(workoutActive: Bool, tabIndex: Int) -> Bool {
        guard workoutActive, let section = HrBannerSection(tabIndex: tabIndex) else { return false }
        return isEnabled(section)
    }

    /// The one place the stored key of a switch is built: Profiles & Defaults saves it and the banner reads it.
    public static func key(_ section: HrBannerSection) -> String { "app_default.hr_banner.\(section.rawValue)" }
}

public struct AppDefaultsSnapshot: Equatable, Sendable {
    public var userName: String
    public var heightCm: Double
    public var temperatureUnit: TemperatureUnitPreference
    public var coachingModeActivatedOn: String?
    public var stepFilterGaitOnly: Bool
    /// The HR zones (0...5) whose steps count everywhere: Strain screen totals, the dashboard, coaching targets and stored daily totals.
    public var stepZones: Set<Int> = Set(0...5)
    /// Whether crossing from one HR zone to another vibrates the phone and/or wakes the lock screen (both off by default).
    public var zoneChangeAlerts: ZoneChangeAlerts = .silent
    public var hrBanner = HrBannerSettings()
    public var defaultMealTimes: [String: String]
    public var fallbackMealTimeHm: String
    public var mealToSleepWarnHours: Double
    public var mealToSleepOptimalMinHours: Double
    public var mealToSleepOptimalMaxHours: Double
    public var caffeineMaxMg: Double
    public var caffeineCutoffHm: String
    public var alcoholCutoffHours: Double
    public var hardTrainingCutoffHours: Double
    public var oneMileTrialMaxHr: Int?
    public var manualHrZoneBounds: [Int]?
    public var zone2FloorBpm: Int
    public var zone2CeilingBpm: Int
    public var whoopCoachingMode: WhoopCoachingMode
    public var vo2LimiterMode: Vo2LimiterMode
    public var stepTicksPerStep: Double
    public var sleepRestHours: Double
    public var sleepLiftingHours: Double
    public var sleepEnduranceHours: Double
    public var targetWakeHm: String
    public var warmupPercents: [Double]
    public var requireCleanFormForPR: Bool
    public var deloadScheduleWeeks: Int
    public var weeklyWindow: WeeklyWindowConfig

    public init(
        userName: String = "Hitesh",
        heightCm: Double = 175.0,
        temperatureUnit: TemperatureUnitPreference = .celsius,
        coachingModeActivatedOn: String? = nil,
        stepFilterGaitOnly: Bool = true,
        defaultMealTimes: [String: String] = [
            "Breakfast": "09:00",
            "Brunch": "12:30",
            "Lunch": "13:30",
            "Snack": "17:00",
            "Pre-Workout": "17:30",
            "Post-Workout": "19:30",
            "Dinner": "20:00",
        ],
        fallbackMealTimeHm: String = "19:30",
        mealToSleepWarnHours: Double = 3.0,
        mealToSleepOptimalMinHours: Double = 4.0,
        mealToSleepOptimalMaxHours: Double = 6.0,
        caffeineMaxMg: Double = 100.0,
        caffeineCutoffHm: String = "12:00",
        alcoholCutoffHours: Double = 3.0,
        hardTrainingCutoffHours: Double = 2.5,
        oneMileTrialMaxHr: Int? = nil,
        manualHrZoneBounds: [Int]? = nil,
        zone2FloorBpm: Int = 110,
        zone2CeilingBpm: Int = 140,
        whoopCoachingMode: WhoopCoachingMode = .generalHealth,
        vo2LimiterMode: Vo2LimiterMode = .aerobicPower,
        stepTicksPerStep: Double = 1.0,
        sleepRestHours: Double = 7.0,
        sleepLiftingHours: Double = 7.5,
        sleepEnduranceHours: Double = 8.0,
        targetWakeHm: String = "07:00",
        warmupPercents: [Double] = [0.70, 0.90],
        requireCleanFormForPR: Bool = true,
        deloadScheduleWeeks: Int = 5,
        weeklyWindow: WeeklyWindowConfig = WeeklyWindowConfig()
    ) {
        self.userName = userName
        self.heightCm = max(100.0, min(250.0, heightCm))
        self.temperatureUnit = temperatureUnit
        self.coachingModeActivatedOn = coachingModeActivatedOn
        self.stepFilterGaitOnly = stepFilterGaitOnly
        self.defaultMealTimes = defaultMealTimes
        self.fallbackMealTimeHm = fallbackMealTimeHm
        self.mealToSleepWarnHours = mealToSleepWarnHours
        self.mealToSleepOptimalMinHours = mealToSleepOptimalMinHours
        self.mealToSleepOptimalMaxHours = mealToSleepOptimalMaxHours
        self.caffeineMaxMg = caffeineMaxMg
        self.caffeineCutoffHm = caffeineCutoffHm
        self.alcoholCutoffHours = alcoholCutoffHours
        self.hardTrainingCutoffHours = hardTrainingCutoffHours
        self.oneMileTrialMaxHr = oneMileTrialMaxHr
        self.manualHrZoneBounds = manualHrZoneBounds
        self.zone2FloorBpm = zone2FloorBpm
        self.zone2CeilingBpm = zone2CeilingBpm
        self.whoopCoachingMode = whoopCoachingMode
        self.vo2LimiterMode = vo2LimiterMode
        self.stepTicksPerStep = min(30.0, max(0.5, stepTicksPerStep))
        self.sleepRestHours = sleepRestHours
        self.sleepLiftingHours = sleepLiftingHours
        self.sleepEnduranceHours = sleepEnduranceHours
        self.targetWakeHm = targetWakeHm
        self.warmupPercents = warmupPercents
        self.requireCleanFormForPR = requireCleanFormForPR
        self.deloadScheduleWeeks = ScheduledDeload.clamped(deloadScheduleWeeks)
        self.weeklyWindow = weeklyWindow
    }
}

extension AppDefaultsSnapshot {
    /// Meal names match ignoring capitals, spaces and hyphens, so "Pre-Workout" and "Pre Workout" share one default.
    public static func mealKey(_ name: String) -> String {
        name.lowercased().filter { !$0.isWhitespace && $0 != "-" }
    }

    public func mealTime(forMeal meal: String) -> String? {
        if let exact = defaultMealTimes[meal] { return exact }
        let key = Self.mealKey(meal)
        return defaultMealTimes.sorted { $0.key < $1.key }.first { Self.mealKey($0.key) == key }?.value
    }

    /// Replaces every spelling of the meal's name with the one given, so only one default is kept.
    public mutating func setMealTime(_ hm: String, forMeal meal: String) {
        let key = Self.mealKey(meal)
        for existing in defaultMealTimes.keys where Self.mealKey(existing) == key { defaultMealTimes[existing] = nil }
        defaultMealTimes[meal] = hm
    }
}

public struct MealDefaultRow: Equatable, Sendable {
    public let name: String
    public let hm: String
    /// A time was saved for this name (as opposed to the built-in or guessed one), so it can be removed.
    public let hasSavedTime: Bool
}

/// Single editable persistence store for all training, diet cutoff, WHOOP coaching, HIIT preset, and silent alarm defaults.
public final class AppDefaultsStore {
    private let db: Database
    private static let mealPrefix = "app_default.meal_time."

    public init(_ db: Database) {
        self.db = db
    }

    public static func validHm(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ":")
        guard parts.count == 2,
              let h = Int(parts[0]), (0...23).contains(h),
              let m = Int(parts[1]), (0...59).contains(m) else {
            throw ValidationError("Time must be HH:MM (00:00–23:59)")
        }
        return String(format: "%02d:%02d", h, m)
    }

    static func validMealHm(_ raw: String, meal: String) throws -> String {
        do { return try validHm(raw) } catch {
            throw ValidationError("Time for \(meal) must be HH:MM (00:00–23:59)")
        }
    }

    public func load() throws -> AppDefaultsSnapshot {
        let rows = Dictionary(uniqueKeysWithValues: try db.query("SELECT key, value FROM settings WHERE key LIKE 'app_default.%'")
            .map { ($0.text("key"), $0.text("value")) })

        var snap = AppDefaultsSnapshot()
        if let v = rows["app_default.user_name"], !v.isEmpty { snap.userName = v }
        if let v = rows["app_default.height_cm"].flatMap(Double.init), v >= 100 && v <= 250 { snap.heightCm = v }
        if let v = rows["app_default.temp_unit"].flatMap(TemperatureUnitPreference.init(rawValue:)) { snap.temperatureUnit = v }
        if let v = rows["app_default.coaching_mode_activated_on"], !v.isEmpty { snap.coachingModeActivatedOn = v }
        if let v = rows["app_default.step_filter_gait_only"] { snap.stepFilterGaitOnly = (v == "1") }
        if let v = rows["app_default.zone_change_vibrate"] { snap.zoneChangeAlerts.vibrate = (v == "1") }
        if let v = rows["app_default.zone_change_wake"] { snap.zoneChangeAlerts.wakeScreen = (v == "1") }
        for section in HrBannerSection.allCases {
            guard let v = rows[HrBannerSettings.key(section)] else { continue }
            if v == "1" { snap.hrBanner.enabledSections.insert(section) } else { snap.hrBanner.enabledSections.remove(section) }
        }
        if let v = rows["app_default.step_zones"] {
            let parsed = Set(v.split(separator: ",").compactMap { Int($0) }.filter { (0...5).contains($0) })
            if !parsed.isEmpty { snap.stepZones = parsed }
        }
        for (k, v) in rows.sorted(by: { $0.key < $1.key }) where k.hasPrefix(Self.mealPrefix) {
            let meal = String(k.dropFirst(Self.mealPrefix.count))
            if !meal.isEmpty { snap.setMealTime(v, forMeal: meal) }
        }
        if let v = rows["app_default.fallback_meal_hm"] { snap.fallbackMealTimeHm = v }
        if let v = rows["app_default.meal_sleep_warn_h"].flatMap(Double.init) { snap.mealToSleepWarnHours = v }
        if let v = rows["app_default.meal_sleep_opt_min_h"].flatMap(Double.init) { snap.mealToSleepOptimalMinHours = v }
        if let v = rows["app_default.meal_sleep_opt_max_h"].flatMap(Double.init) { snap.mealToSleepOptimalMaxHours = v }
        if let v = rows["app_default.caffeine_max_mg"].flatMap(Double.init) { snap.caffeineMaxMg = v }
        if let v = rows["app_default.caffeine_cutoff_hm"] { snap.caffeineCutoffHm = v }
        if let v = rows["app_default.alcohol_cutoff_h"].flatMap(Double.init) { snap.alcoholCutoffHours = v }
        if let v = rows["app_default.hard_training_cutoff_h"].flatMap(Double.init) { snap.hardTrainingCutoffHours = v }
        if let v = rows["app_default.one_mile_max_hr"].flatMap(Int.init), v > 0 { snap.oneMileTrialMaxHr = v }
        if let v = rows["app_default.manual_hr_zones"] {
            let parsed = v.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            if parsed.count == 5 { snap.manualHrZoneBounds = parsed }
        }
        if let v = rows["app_default.zone2_floor_bpm"].flatMap(Int.init) { snap.zone2FloorBpm = v }
        if let v = rows["app_default.zone2_ceiling_bpm"].flatMap(Int.init) { snap.zone2CeilingBpm = v }
        if let v = rows["app_default.whoop_coaching_mode"].flatMap(WhoopCoachingMode.init(rawValue:)) { snap.whoopCoachingMode = v }
        if let v = rows["app_default.vo2_limiter_mode"].flatMap(Vo2LimiterMode.init(rawValue:)) { snap.vo2LimiterMode = v }
        if let v = rows["app_default.step_ticks_per_step"].flatMap(Double.init), v.isFinite {
            snap.stepTicksPerStep = min(30.0, max(0.5, v))
        }
        if let v = rows["app_default.sleep_rest_h"].flatMap(Double.init) { snap.sleepRestHours = v }
        if let v = rows["app_default.sleep_lifting_h"].flatMap(Double.init) { snap.sleepLiftingHours = v }
        if let v = rows["app_default.sleep_endurance_h"].flatMap(Double.init) { snap.sleepEnduranceHours = v }
        if let v = rows["app_default.target_wake_hm"] { snap.targetWakeHm = v }
        if let v = rows["app_default.warmup_percents"] {
            let parsed = v.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            if parsed == [0.5, 0.7, 0.85] {
                snap.warmupPercents = [0.70, 0.90]
            } else if !parsed.isEmpty {
                snap.warmupPercents = parsed
            }
        }
        if let v = rows["app_default.require_clean_form_pr"] { snap.requireCleanFormForPR = (v == "1") }
        if let v = rows["app_default.deload_schedule_weeks"].flatMap(Int.init) { snap.deloadScheduleWeeks = ScheduledDeload.clamped(v) }
        if let v = rows["app_default.weekly_window_mode"].flatMap(WeeklyWindowMode.init(rawValue:)) {
            snap.weeklyWindow.mode = v
        }
        if let v = rows["app_default.weekly_window_start_weekday"].flatMap(Int.init) {
            snap.weeklyWindow.startWeekday = min(7, max(1, v))
        }
        if let v = rows["app_default.weekly_window_rolling_days"].flatMap(Int.init) {
            snap.weeklyWindow.rollingDays = min(28, max(3, v))
        }
        return snap
    }

    public func save(_ snap: AppDefaultsSnapshot) throws {
        let fallbackHm = try Self.validHm(snap.fallbackMealTimeHm)
        let cafHm = try Self.validHm(snap.caffeineCutoffHm)
        let wakeHm = try Self.validHm(snap.targetWakeHm)
        if let bounds = snap.manualHrZoneBounds {
            guard bounds.count == 5 else { throw ValidationError("Manual HR zones require 5 BPM bounds") }
            for i in 0..<bounds.count {
                guard bounds[i] >= 30 && bounds[i] <= 240 else { throw ValidationError("HR zone bound out of range") }
                if i > 0, bounds[i] <= bounds[i - 1] {
                    throw ValidationError("Manual HR zone bounds must be strictly ascending")
                }
            }
        }
        let clampedTicks = min(30.0, max(0.5, snap.stepTicksPerStep))

        try db.transaction {
            // Metric Explorer bands and the Custom mode setup are chosen elsewhere, not in this snapshot.
            try db.execute("DELETE FROM settings WHERE key LIKE 'app_default.%' AND key NOT LIKE ? AND key NOT LIKE ?",
                           [.text(MetricTrendBandStore.keyPrefix + "%"), .text(Self.customPrefix + "%")])
            try put("app_default.user_name", snap.userName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Hitesh" : snap.userName)
            try put("app_default.height_cm", String(max(100.0, min(250.0, snap.heightCm))))
            try put("app_default.temp_unit", snap.temperatureUnit.rawValue)
            if let act = snap.coachingModeActivatedOn, !act.isEmpty {
                try put("app_default.coaching_mode_activated_on", act)
            }
            try put("app_default.step_filter_gait_only", snap.stepFilterGaitOnly ? "1" : "0")
            try put("app_default.zone_change_vibrate", snap.zoneChangeAlerts.vibrate ? "1" : "0")
            try put("app_default.zone_change_wake", snap.zoneChangeAlerts.wakeScreen ? "1" : "0")
            for section in HrBannerSection.allCases {
                try put(HrBannerSettings.key(section), snap.hrBanner.isEnabled(section) ? "1" : "0")
            }
            try put("app_default.step_zones", snap.stepZones.filter { (0...5).contains($0) }.sorted().map(String.init).joined(separator: ","))
            var writtenMealKeys = Set<String>()
            for (meal, hm) in snap.defaultMealTimes.sorted(by: { $0.key < $1.key }) {
                guard writtenMealKeys.insert(AppDefaultsSnapshot.mealKey(meal)).inserted else { continue }
                try put("\(Self.mealPrefix)\(meal)", try Self.validMealHm(hm, meal: meal))
            }
            try put("app_default.fallback_meal_hm", fallbackHm)
            try put("app_default.meal_sleep_warn_h", String(snap.mealToSleepWarnHours))
            try put("app_default.meal_sleep_opt_min_h", String(snap.mealToSleepOptimalMinHours))
            try put("app_default.meal_sleep_opt_max_h", String(snap.mealToSleepOptimalMaxHours))
            try put("app_default.caffeine_max_mg", String(snap.caffeineMaxMg))
            try put("app_default.caffeine_cutoff_hm", cafHm)
            try put("app_default.alcohol_cutoff_h", String(snap.alcoholCutoffHours))
            try put("app_default.hard_training_cutoff_h", String(snap.hardTrainingCutoffHours))
            if let maxHr = snap.oneMileTrialMaxHr, maxHr > 0 {
                try put("app_default.one_mile_max_hr", String(maxHr))
            }
            if let bounds = snap.manualHrZoneBounds {
                try put("app_default.manual_hr_zones", bounds.map(String.init).joined(separator: ","))
            }
            try put("app_default.zone2_floor_bpm", String(snap.zone2FloorBpm))
            try put("app_default.zone2_ceiling_bpm", String(snap.zone2CeilingBpm))
            try put("app_default.whoop_coaching_mode", snap.whoopCoachingMode.rawValue)
            try put("app_default.vo2_limiter_mode", snap.vo2LimiterMode.rawValue)
            try put("app_default.step_ticks_per_step", String(clampedTicks))
            try put("app_default.sleep_rest_h", String(snap.sleepRestHours))
            try put("app_default.sleep_lifting_h", String(snap.sleepLiftingHours))
            try put("app_default.sleep_endurance_h", String(snap.sleepEnduranceHours))
            try put("app_default.target_wake_hm", wakeHm)
            try put("app_default.warmup_percents", snap.warmupPercents.map { String($0) }.joined(separator: ","))
            try put("app_default.require_clean_form_pr", snap.requireCleanFormForPR ? "1" : "0")
            try put("app_default.deload_schedule_weeks", String(ScheduledDeload.clamped(snap.deloadScheduleWeeks)))
            try put("app_default.weekly_window_mode", snap.weeklyWindow.mode.rawValue)
            try put("app_default.weekly_window_start_weekday", String(min(7, max(1, snap.weeklyWindow.startWeekday))))
            try put("app_default.weekly_window_rolling_days", String(min(28, max(3, snap.weeklyWindow.rollingDays))))
        }
    }

    public func setZoneChangeAlerts(_ alerts: ZoneChangeAlerts) throws {
        try put("app_default.zone_change_vibrate", alerts.vibrate ? "1" : "0")
        try put("app_default.zone_change_wake", alerts.wakeScreen ? "1" : "0")
    }

    private static let customPrefix = "app_default.custom."

    /// The Custom mode setup, kept when other modes are used and when Profile & Defaults is saved.
    public func customMode() throws -> CustomModeSettings {
        let rows = Dictionary(uniqueKeysWithValues: try db.query("SELECT key, value FROM settings WHERE key LIKE ?", [.text(Self.customPrefix + "%")])
            .map { ($0.text("key"), $0.text("value")) })
        var custom = CustomModeSettings.starting
        func slot(_ position: ZoneSlot.Position, key: String) -> ZoneSlot {
            let parts = (rows[Self.customPrefix + key] ?? "").split(separator: ";").compactMap { Int($0) }
            guard parts.count == 3, (1...5).contains(parts[0]), (parts[0]...5).contains(parts[1]),
                  CustomModeSettings.targetRange.contains(parts[2]) else { return custom.slots[position] }
            return ZoneSlot(position: position, zoneRange: parts[0]...parts[1], weeklyTargetMinutes: parts[2])
        }
        custom.slots = ZoneSlots(first: slot(.first, key: "slot1"), second: slot(.second, key: "slot2"))
        custom.switches = Set((rows[Self.customPrefix + "switches"] ?? "").split(separator: ",")
            .compactMap { CustomSafetySwitch(rawValue: String($0)) })
        if let ceiling = rows[Self.customPrefix + "gray_ceiling"].flatMap(Int.init) { custom.grayZoneCeilingBpm = ceiling }
        return custom
    }

    /// Refuses a bad setup and leaves the saved one as it was.
    public func saveCustomMode(_ custom: CustomModeSettings) throws {
        try custom.validate()
        try db.transaction {
            for (key, slot) in [("slot1", custom.slots.first), ("slot2", custom.slots.second)] {
                try put(Self.customPrefix + key, "\(slot.zoneRange.lowerBound);\(slot.zoneRange.upperBound);\(slot.weeklyTargetMinutes)")
            }
            try put(Self.customPrefix + "switches", CustomSafetySwitch.allCases.filter(custom.switches.contains).map(\.rawValue).joined(separator: ","))
            try put(Self.customPrefix + "gray_ceiling", String(custom.grayZoneCeilingBpm))
        }
    }

    public func setStepZones(_ zones: Set<Int>) throws {
        guard !zones.isEmpty else { throw ValidationError("Keep at least one zone ticked") }
        guard zones.allSatisfy({ (0...5).contains($0) }) else { throw ValidationError("Zones are 0 to 5") }
        try put("app_default.step_zones", zones.sorted().map(String.init).joined(separator: ","))
    }

    public func defaultMealTime(forMeal meal: String) throws -> String {
        let snap = try load()
        if let stored = snap.mealTime(forMeal: meal) { return stored }
        let lower = meal.lowercased()
        if lower.contains("breakfast") || lower.contains("morning") { return "09:00" }
        if lower.contains("brunch") { return "12:30" }
        if lower.contains("lunch") || lower.contains("meal 1") { return "13:30" }
        if lower.contains("snack") || lower.contains("pre") { return "17:00" }
        if lower.contains("dinner") || lower.contains("supper") || lower.contains("night") { return "20:00" }
        return snap.fallbackMealTimeHm
    }

    public func setDefaultMealTime(_ hm: String, forMeal meal: String) throws {
        let trimmedMeal = meal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMeal.isEmpty else { throw ValidationError("Meal name cannot be empty") }
        let valid = try Self.validMealHm(hm, meal: trimmedMeal)
        let key = AppDefaultsSnapshot.mealKey(trimmedMeal)
        try db.transaction {
            for row in try db.query("SELECT key FROM settings WHERE key LIKE ?", [.text(Self.mealPrefix + "%")]) {
                let stored = row.text("key")
                if AppDefaultsSnapshot.mealKey(String(stored.dropFirst(Self.mealPrefix.count))) == key {
                    try db.execute("DELETE FROM settings WHERE key = ?", [.text(stored)])
                }
            }
            try put("\(Self.mealPrefix)\(trimmedMeal)", valid)
        }
    }

    /// After a meal is renamed: the new name takes over the old name's default time unless the owner already set one for it.
    /// The old name keeps its default while any plan or saved diet still uses it. Runs inside the caller's transaction.
    func carryMealDefault(from old: String, to new: String) throws {
        let oldKey = AppDefaultsSnapshot.mealKey(old), newKey = AppDefaultsSnapshot.mealKey(new)
        guard oldKey != newKey else { return }
        let stored = try db.query("SELECT key FROM settings WHERE key LIKE ?", [.text(Self.mealPrefix + "%")]).map { $0.text("key") }
        func storedKeys(for key: String) -> [String] {
            stored.filter { AppDefaultsSnapshot.mealKey(String($0.dropFirst(Self.mealPrefix.count))) == key }
        }
        guard storedKeys(for: newKey).isEmpty, let hm = try load().mealTime(forMeal: old) else { return }
        try put("\(Self.mealPrefix)\(new)", hm)
        let stillUsed = try db.query("SELECT meal FROM diet_plan_items UNION SELECT meal FROM saved_diet_items")
            .contains { AppDefaultsSnapshot.mealKey($0.text("meal")) == oldKey }
        if !stillUsed {
            for key in storedKeys(for: oldKey) { try db.execute("DELETE FROM settings WHERE key = ?", [.text(key)]) }
        }
    }

    /// One row per meal name in the Active Diet and the Saved Plans (names that match ignoring capitals, spaces and hyphens show once),
    /// each with the default time that Today and the meal-time prompt will use.
    public func mealDefaultRows(on day: ISODate) throws -> [MealDefaultRow] {
        let saved = Set(try savedMealTimeNames().map { AppDefaultsSnapshot.mealKey($0.name) })
        return try currentMealNames(on: day)
            .map { MealDefaultRow(name: $0, hm: try defaultMealTime(forMeal: $0), hasSavedTime: saved.contains(AppDefaultsSnapshot.mealKey($0))) }
    }

    /// Saved times for meal names that are in neither the Active Diet nor a Saved Plan (for instance a meal that only an earlier plan had).
    /// A meal added later under the same name would pick the time up again, so they are listed to be removed. Built-in names are left out.
    public func otherSavedMealTimes(on day: ISODate) throws -> [MealDefaultRow] {
        let current = Set(try currentMealNames(on: day).map(AppDefaultsSnapshot.mealKey))
        let builtIn = Set(AppDefaultsSnapshot().defaultMealTimes.keys.map(AppDefaultsSnapshot.mealKey))
        return try savedMealTimeNames()
            .filter { !current.contains(AppDefaultsSnapshot.mealKey($0.name)) && !builtIn.contains(AppDefaultsSnapshot.mealKey($0.name)) }
            .map { MealDefaultRow(name: $0.name, hm: $0.hm, hasSavedTime: true) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Forgets the time saved for a meal name; it goes back to the built-in time for that name, or the usual fallback.
    public func removeDefaultMealTime(forMeal meal: String) throws {
        let key = AppDefaultsSnapshot.mealKey(meal)
        try db.transaction {
            for row in try db.query("SELECT key FROM settings WHERE key LIKE ?", [.text(Self.mealPrefix + "%")])
            where AppDefaultsSnapshot.mealKey(String(row.text("key").dropFirst(Self.mealPrefix.count))) == key {
                try db.execute("DELETE FROM settings WHERE key = ?", [.text(row.text("key"))])
            }
        }
    }

    private func currentMealNames(on day: ISODate) throws -> [String] {
        var names = try DietPlanService(db).plan(inForceOn: day)?.meals.map(\.name) ?? []
        names += try db.query("SELECT meal FROM saved_diet_items ORDER BY diet_id, position").map { $0.text("meal") }
        var seen = Set<String>()
        return names.filter { seen.insert(AppDefaultsSnapshot.mealKey($0)).inserted }
    }

    private func savedMealTimeNames() throws -> [(name: String, hm: String)] {
        try db.query("SELECT key, value FROM settings WHERE key LIKE ?", [.text(Self.mealPrefix + "%")])
            .map { (String($0.text("key").dropFirst(Self.mealPrefix.count)), $0.text("value")) }
            .filter { !$0.0.isEmpty }
    }

    // MARK: HIIT Presets CRUD

    public func hiitPresets() throws -> [HiitPreset] {
        try db.query("SELECT * FROM hiit_presets ORDER BY position ASC, name ASC").map { row in
            let rawMode = row.text("mode")
            let mode: HiitTriggerMode
            let goalMode: HiitHrGoalMode
            switch rawMode {
            case "hr_threshold_duration":
                mode = .hrThreshold
                goalMode = .totalDuration
            case "hr_threshold_open":
                mode = .hrThreshold
                goalMode = .openUnlimited
            case "hr_threshold":
                mode = .hrThreshold
                goalMode = .fixedRounds
            default:
                mode = .time
                goalMode = .fixedRounds
            }
            let rawWork = row.int("work_sec")
            return HiitPreset(
                id: row.text("id"),
                name: row.text("name"),
                mode: mode,
                hrGoalMode: goalMode,
                workSec: mode == .time ? rawWork : 60,
                restSec: row.int("rest_sec"),
                rounds: row.int("rounds"),
                totalDurationSec: goalMode == .totalDuration ? max(60, rawWork) : 1200,
                highBpm: row.int("high_bpm"),
                lowBpm: row.int("low_bpm"),
                position: row.int("position")
            )
        }
    }

    public func upsertHiitPreset(_ preset: HiitPreset) throws {
        let cleanName = preset.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { throw ValidationError("Preset name cannot be empty") }
        guard preset.highBpm > preset.lowBpm else {
            throw ValidationError("Upper HR threshold must exceed lower recovery threshold")
        }
        let persistedMode: String
        let persistedWorkSec: Int
        if preset.mode == .time {
            persistedMode = HiitTriggerMode.time.rawValue
            persistedWorkSec = max(5, preset.workSec)
        } else {
            switch preset.hrGoalMode {
            case .fixedRounds:
                persistedMode = HiitTriggerMode.hrThreshold.rawValue
                persistedWorkSec = max(5, preset.workSec)
            case .totalDuration:
                persistedMode = "hr_threshold_duration"
                persistedWorkSec = max(60, preset.totalDurationSec)
            case .openUnlimited:
                persistedMode = "hr_threshold_open"
                persistedWorkSec = max(5, preset.workSec)
            }
        }
        try db.execute("""
            INSERT INTO hiit_presets (id, name, mode, work_sec, rest_sec, rounds, high_bpm, low_bpm, position)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                name = excluded.name,
                mode = excluded.mode,
                work_sec = excluded.work_sec,
                rest_sec = excluded.rest_sec,
                rounds = excluded.rounds,
                high_bpm = excluded.high_bpm,
                low_bpm = excluded.low_bpm,
                position = excluded.position
            """, [
                .text(preset.id), .text(cleanName), .text(persistedMode),
                .int(Int64(persistedWorkSec)), .int(Int64(max(5, preset.restSec))),
                .int(Int64(max(1, preset.rounds))), .int(Int64(preset.highBpm)),
                .int(Int64(preset.lowBpm)), .int(Int64(preset.position)),
            ])
    }

    public func deleteHiitPreset(id: String) throws {
        try db.execute("DELETE FROM hiit_presets WHERE id = ?", [.text(id)])
    }

    public func lastUsedHiitSettings() throws -> HiitPreset? {
        let rows = try db.query("SELECT key, value FROM settings WHERE key LIKE 'app_default.hiit_last.%'")
        guard !rows.isEmpty else { return nil }
        let kv = Dictionary(uniqueKeysWithValues: rows.map { ($0.text("key"), $0.text("value")) })
        let mode: HiitTriggerMode = kv["app_default.hiit_last.mode"] == HiitTriggerMode.hrThreshold.rawValue ? .hrThreshold : .time
        let goalMode = kv["app_default.hiit_last.hr_goal"].flatMap(HiitHrGoalMode.init(rawValue:)) ?? .fixedRounds
        let workSec = kv["app_default.hiit_last.work_sec"].flatMap(Int.init) ?? 60
        let restSec = kv["app_default.hiit_last.rest_sec"].flatMap(Int.init) ?? 60
        let rounds = kv["app_default.hiit_last.rounds"].flatMap(Int.init) ?? 4
        let totalDur = kv["app_default.hiit_last.total_dur_sec"].flatMap(Int.init) ?? 1200
        let highBpm = kv["app_default.hiit_last.high_bpm"].flatMap(Int.init) ?? 168
        let lowBpm = kv["app_default.hiit_last.low_bpm"].flatMap(Int.init) ?? 128
        return HiitPreset(
            id: "last-used",
            name: "Last Used",
            mode: mode,
            hrGoalMode: goalMode,
            workSec: max(5, workSec),
            restSec: max(5, restSec),
            rounds: max(1, rounds),
            totalDurationSec: max(60, totalDur),
            highBpm: max(lowBpm + 5, highBpm),
            lowBpm: max(50, lowBpm)
        )
    }

    public func saveLastUsedHiitSettings(_ preset: HiitPreset) throws {
        try db.transaction {
            try put("app_default.hiit_last.mode", preset.mode.rawValue)
            try put("app_default.hiit_last.hr_goal", preset.hrGoalMode.rawValue)
            try put("app_default.hiit_last.work_sec", String(max(5, preset.workSec)))
            try put("app_default.hiit_last.rest_sec", String(max(5, preset.restSec)))
            try put("app_default.hiit_last.rounds", String(max(1, preset.rounds)))
            try put("app_default.hiit_last.total_dur_sec", String(max(60, preset.totalDurationSec)))
            try put("app_default.hiit_last.high_bpm", String(preset.highBpm))
            try put("app_default.hiit_last.low_bpm", String(preset.lowBpm))
        }
    }

    // MARK: 7-Day Silent Alarms CRUD

    public func alarmSchedules() throws -> [WhoopAlarmDaySchedule] {
        try db.query("SELECT * FROM whoop_alarm_schedules ORDER BY weekday ASC").map { row in
            WhoopAlarmDaySchedule(
                weekday: row.int("weekday"),
                hour: row.int("hour"),
                minute: row.int("minute"),
                enabled: row.int("enabled") == 1,
                smartWindowMinutes: row.int("smart_window_minutes")
            )
        }
    }

    public func upsertAlarmSchedule(_ alarm: WhoopAlarmDaySchedule) throws {
        guard (1...7).contains(alarm.weekday) else { throw ValidationError("Weekday must be 1 (Mon) .. 7 (Sun)") }
        try db.execute("""
            INSERT INTO whoop_alarm_schedules (weekday, hour, minute, enabled, smart_window_minutes)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(weekday) DO UPDATE SET
                hour = excluded.hour,
                minute = excluded.minute,
                enabled = excluded.enabled,
                smart_window_minutes = excluded.smart_window_minutes
            """, [
                .int(Int64(alarm.weekday)),
                .int(Int64(alarm.hour)),
                .int(Int64(alarm.minute)),
                .int(alarm.enabled ? 1 : 0),
                .int(Int64(alarm.smartWindowMinutes)),
            ])
    }

    public func deleteAlarmSchedule(weekday: Int) throws {
        try db.execute("DELETE FROM whoop_alarm_schedules WHERE weekday = ?", [.int(Int64(weekday))])
    }

    public func applyAlarmToAllDays(hour: Int, minute: Int, enabled: Bool = true, mode: WhoopAlarmMode = .exact, smartWindowMinutes: Int = 0) throws {
        try db.transaction {
            for wd in 1...7 {
                let item = WhoopAlarmDaySchedule(
                    weekday: wd,
                    hour: hour,
                    minute: minute,
                    enabled: enabled,
                    mode: mode,
                    smartWindowMinutes: mode == .smart ? max(5, smartWindowMinutes) : 0
                )
                try upsertAlarmSchedule(item)
            }
        }
    }

    private func put(_ key: String, _ value: String) throws {
        try db.execute("INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                       [.text(key), .text(value)])
    }
}

public enum LastMealToSleepStatus: String, Equatable, Sendable {
    case noMealTimestamp = "no_meal_timestamp"
    case noSleepOnset = "no_sleep_onset"
    case tooCloseWarning = "too_close_warning"   // < mealToSleepWarnHours (default < 3.0 h)
    case acceptable = "acceptable"               // >= warn, outside optimal 4..6 h
    case optimal = "optimal"                     // inside [optimalMin, optimalMax] (default 4..6 h)
}

public struct LastMealToSleepReport: Equatable, Sendable {
    public let day: ISODate
    public let lastMealLabel: String?
    public let lastMealHm: String?
    public let gapHours: Double?
    public let status: LastMealToSleepStatus
    public let lastMealCarbsGrams: Double
    public let caffeineCompliant: Bool?
    public let alcoholWithinCutoff: Bool?

    public init(day: ISODate, lastMealLabel: String?, lastMealHm: String?, gapHours: Double?,
                status: LastMealToSleepStatus, lastMealCarbsGrams: Double,
                caffeineCompliant: Bool?, alcoholWithinCutoff: Bool?) {
        self.day = day
        self.lastMealLabel = lastMealLabel
        self.lastMealHm = lastMealHm
        self.gapHours = gapHours
        self.status = status
        self.lastMealCarbsGrams = lastMealCarbsGrams
        self.caffeineCompliant = caffeineCompliant
        self.alcoholWithinCutoff = alcoholWithinCutoff
    }
}

/// Evaluates Last-Meal-to-Sleep gap (`< 3 h` warning, `4–6 h` optimal), last-meal carbohydrate load,
/// and caffeine/alcohol check-in flags so autonomic readiness suppression can distinguish lifestyle timing from training fatigue.
public final class LastMealToSleepEvaluator {
    private let db: Database
    private let calendar: Calendar

    public init(db: Database, calendar: Calendar = .current) {
        self.db = db
        self.calendar = calendar
    }

    public func evaluate(day: ISODate, sleepOnsetEpochSec: Int64?) throws -> LastMealToSleepReport {
        let defaults = try AppDefaultsStore(db).load()
        let diet = DietDayService(db)
        let checkIn = try CheckInService(db).day(day)
        let dietDay = try diet.day(day)

        struct TimedIntake {
            let label: String
            let hm: String
            let epochSec: Int64
            let carbs: Double
        }

        var timed: [TimedIntake] = []
        for meal in dietDay.meals {
            let eatenLines = meal.lines.filter { $0.state == .eaten }
            guard !eatenLines.isEmpty else { continue }
            if let hm = try diet.mealAteAt(meal.name, on: day),
               let epoch = Self.epochForHm(hm, on: day, calendar: calendar) {
                let carbs = eatenLines.reduce(0.0) { $0 + $1.nutrition.carbs }
                timed.append(TimedIntake(label: meal.name, hm: hm, epochSec: epoch, carbs: carbs))
            }
        }
        for extra in dietDay.extras {
            if let hm = extra.ateAt,
               let epoch = Self.epochForHm(hm, on: day, calendar: calendar) {
                timed.append(TimedIntake(label: extra.displayName, hm: hm, epochSec: epoch, carbs: extra.nutrition.carbs))
            }
        }

        let alcoholViolation = checkIn.noAlcoholWithin3h.map { !$0 }
        guard let latest = timed.max(by: { $0.epochSec < $1.epochSec }) else {
            return LastMealToSleepReport(
                day: day, lastMealLabel: nil, lastMealHm: nil, gapHours: nil,
                status: .noMealTimestamp, lastMealCarbsGrams: 0,
                caffeineCompliant: checkIn.caffeineBeforeNoon,
                alcoholWithinCutoff: alcoholViolation
            )
        }
        guard let sleepOnset = sleepOnsetEpochSec else {
            return LastMealToSleepReport(
                day: day, lastMealLabel: latest.label, lastMealHm: latest.hm, gapHours: nil,
                status: .noSleepOnset, lastMealCarbsGrams: latest.carbs,
                caffeineCompliant: checkIn.caffeineBeforeNoon,
                alcoholWithinCutoff: alcoholViolation
            )
        }

        let gapHours = Double(sleepOnset - latest.epochSec) / 3600.0
        let status: LastMealToSleepStatus
        if gapHours < defaults.mealToSleepWarnHours {
            status = .tooCloseWarning
        } else if gapHours >= defaults.mealToSleepOptimalMinHours && gapHours <= defaults.mealToSleepOptimalMaxHours {
            status = .optimal
        } else {
            status = .acceptable
        }
        return LastMealToSleepReport(
            day: day, lastMealLabel: latest.label, lastMealHm: latest.hm, gapHours: gapHours,
            status: status, lastMealCarbsGrams: latest.carbs,
            caffeineCompliant: checkIn.caffeineBeforeNoon,
            alcoholWithinCutoff: alcoholViolation
        )
    }

    private static func epochForHm(_ hm: String, on day: ISODate, calendar: Calendar) -> Int64? {
        let parts = hm.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        let dp = day.string.split(separator: "-").compactMap { Int($0) }
        guard dp.count == 3 else { return nil }
        var comps = DateComponents()
        comps.year = dp[0]
        comps.month = dp[1]
        comps.day = dp[2]
        comps.hour = h
        comps.minute = m
        comps.second = 0
        return calendar.date(from: comps).map { Int64($0.timeIntervalSince1970) }
    }
}
