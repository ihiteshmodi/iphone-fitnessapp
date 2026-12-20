import FitnessCore
import SwiftUI

/// 7-Day Silent Haptic Alarms (`0x42` / `0x45` with RTC drift compensation) + `stepTicksPerStep` divisor inside WhoopBandView.
struct WhoopSilentAlarmsSection: View {
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager
    @EnvironmentObject private var session: AppSession

    @State private var schedules: [WhoopAlarmDaySchedule] = []
    @State private var stepDivisor: Double = 1.0
    @State private var editingDay: WhoopAlarmDaySchedule?
    @State private var applyAllTimeDate: Date = {
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = 7
        comps.minute = 0
        return Calendar.current.date(from: comps) ?? Date()
    }()
    @State private var applyAllMode: WhoopAlarmMode = .exact
    @State private var applyAllSmartMinutes: Int = 15
    @State private var syncBanner: String?

    private static let weekdayLabels = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionLabel("7-day silent haptic alarms (0x42 / 0x43 / 0x45)")
                    Spacer()
                    Pill(text: "Exact + Smart", tone: .green)
                }
                Text("Tap any day's wake time to customize individually, or set one wake time below and apply it across all 7 days.")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        DatePicker("Wake time", selection: $applyAllTimeDate, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .tint(Theme.green)
                        Picker("Mode", selection: $applyAllMode) {
                            Text("Exact").tag(WhoopAlarmMode.exact)
                            Text("Smart").tag(WhoopAlarmMode.smart)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 128)
                        Spacer(minLength: 4)
                        Button("Apply All 7 Days") {
                            let comps = Calendar.current.dateComponents([.hour, .minute], from: applyAllTimeDate)
                            let h = comps.hour ?? 7
                            let m = comps.minute ?? 0
                            try? services.appDefaults.applyAlarmToAllDays(
                                hour: h,
                                minute: m,
                                enabled: true,
                                mode: applyAllMode,
                                smartWindowMinutes: applyAllMode == .smart ? applyAllSmartMinutes : 0
                            )
                            reload()
                            syncBanner = String(format: "Applied %02d:%02d (%@) across all 7 days ✓", h, m, applyAllMode == .smart ? "Smart \(applyAllSmartMinutes)m" : "Exact")
                        }
                        .buttonStyle(CompactButtonStyle())
                        .accessibilityIdentifier("whoop-alarm-apply-all-button")
                    }
                    if applyAllMode == .smart {
                        Stepper("Smart wake window: \(applyAllSmartMinutes) min", value: $applyAllSmartMinutes, in: 5...60, step: 5)
                            .font(.system(size: 12))
                            .foregroundColor(Theme.muted)
                    }
                }
                .padding(10)
                .background(Theme.card2)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                ForEach(schedules) { item in
                    HStack(spacing: 8) {
                        Text(Self.weekdayLabels[max(0, min(6, item.weekday - 1))])
                            .font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                            .frame(width: 40, alignment: .leading)
                        Button {
                            editingDay = item
                        } label: {
                            HStack(spacing: 6) {
                                Text(item.formattedHm)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(item.enabled ? Theme.green : Theme.muted)
                                Pill(
                                    text: item.mode == .smart ? "Smart \(item.smartWindowMinutes)m" : "Normal",
                                    tone: item.mode == .smart ? .amber : .grey
                                )
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("whoop-alarm-day-\(item.weekday)")
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { item.enabled },
                            set: { on in
                                var copy = item
                                copy.enabled = on
                                try? services.appDefaults.upsertAlarmSchedule(copy)
                                reload()
                            }
                        ))
                        .labelsHidden()
                        .tint(Theme.green)
                    }
                    .padding(.vertical, 2)
                }

                Button("Sync next alarm to strap (0x42)") {
                    pushNextAlarmToStrap()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("whoop-push-alarm-button")

                HStack(spacing: 8) {
                    Button("Read (0x43)") {
                        _ = whoop.readStrapAlarm()
                        syncBanner = whoop.lastAlarmStatusText
                    }
                    .buttonStyle(CompactButtonStyle(ghost: true))
                    .accessibilityIdentifier("whoop-read-alarm-button")

                    Button("Disable (0x45)") {
                        _ = whoop.disableStrapAlarm()
                        syncBanner = whoop.lastAlarmStatusText
                    }
                    .buttonStyle(CompactButtonStyle(ghost: true))
                    .accessibilityIdentifier("whoop-disable-alarm-button")

                    Spacer(minLength: 4)

                    Button("Test Buzz") {
                        let sent = whoop.triggerVibrationTest(loops: 1)
                        syncBanner = sent ? "Sent wrist haptic buzz test!" : "Band offline — connect strap to test buzz."
                    }
                    .buttonStyle(CompactButtonStyle())
                    .accessibilityIdentifier("whoop-alarm-test-buzz-button")
                }

                if let status = whoop.lastAlarmStatusText ?? syncBanner {
                    HStack(spacing: 8) {
                        Image(systemName: status.contains("✓") ? "checkmark.seal.fill" : "bell.badge.fill")
                            .foregroundColor(status.contains("✓") ? Theme.green : Theme.amber)
                        Text(status)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(status.contains("✓") ? Theme.green : Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.card2)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .accessibilityIdentifier("whoop-alarm-confirm-banner")
                }
            }
            .card()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("whoop-silent-alarms-card")

            VStack(alignment: .leading, spacing: 8) {
                SectionLabel("Gen5 walk/run step filter (no HealthKit)")
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ticks per step").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                        Text("Counts strictly activity_class 1 (walk) & 2 (run)")
                            .font(.system(size: 11.5)).foregroundColor(Theme.muted)
                    }
                    Spacer()
                    HStack(spacing: 10) {
                        Button("−") { updateDivisor(max(0.5, stepDivisor - 0.25)) }.foregroundColor(Theme.green)
                        Text(String(format: "%.2f", stepDivisor)).font(.system(size: 14, weight: .bold)).foregroundColor(Theme.text)
                        Button("+") { updateDivisor(min(30.0, stepDivisor + 0.25)) }.foregroundColor(Theme.green)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Theme.card2).clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .card()
            .accessibilityIdentifier("whoop-step-divisor-card")
        }
        .onAppear(perform: reload)
        .sheet(item: $editingDay, onDismiss: reload) { item in
            AlarmDayEditorSheet(schedule: item, store: services.appDefaults)
        }
    }

    private func reload() {
        var loaded = (try? services.appDefaults.alarmSchedules()) ?? []
        if loaded.count < 7 {
            for wd in 1...7 where !loaded.contains(where: { $0.weekday == wd }) {
                let def = WhoopAlarmDaySchedule(
                    weekday: wd,
                    hour: 7,
                    minute: 0,
                    enabled: wd <= 5,
                    mode: wd <= 5 ? .exact : .smart,
                    smartWindowMinutes: wd <= 5 ? 0 : 15
                )
                try? services.appDefaults.upsertAlarmSchedule(def)
                loaded.append(def)
            }
            loaded.sort { $0.weekday < $1.weekday }
        }
        schedules = loaded
        stepDivisor = (try? services.appDefaults.load().stepTicksPerStep) ?? 1.0
    }

    private func updateDivisor(_ v: Double) {
        stepDivisor = v
        if var snap = try? services.appDefaults.load() {
            snap.stepTicksPerStep = v
            try? services.appDefaults.save(snap)
            session.didChange()
        }
    }

    private func pushNextAlarmToStrap() {
        let nowSec = Int64(Date().timeIntervalSince1970)
        guard let next = WhoopAlarmReconciler.nextOccurrence(schedules: schedules, afterWallSec: nowSec, calendar: .current) else {
            _ = whoop.disableStrapAlarm()
            syncBanner = "All alarms off — sent 0x45 DISABLE_ALARM."
            return
        }
        let enabledFirst = next.schedule
        let target = Date(timeIntervalSince1970: TimeInterval(next.wallEpochSec))
        if let frame = try? WhoopSilentAlarmCommands.buildSetAlarmFrame(
            wallAlarmEpochSec: Int64(target.timeIntervalSince1970),
            strapClockDriftSec: whoop.strapClockDriftSec,
            profile: whoop.activeBandProfile
        ) {
            let sent = whoop.sendRawCommandFrame(frame)
            if enabledFirst.mode == .smart,
               let pollFrame = try? WhoopSilentAlarmCommands.buildSmartWakePollFrame(
                   smartWindowMinutes: enabledFirst.smartWindowMinutes,
                   profile: whoop.activeBandProfile
               ) {
                _ = whoop.sendRawCommandFrame(pollFrame)
            }
            let modeLabel = enabledFirst.mode == .smart ? "Smart \(enabledFirst.smartWindowMinutes)m" : "Normal Exact"
            if sent {
                syncBanner = "Sent 0x42 \(modeLabel) alarm (\(enabledFirst.formattedHm)) — reading back 0x43 from strap…"
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    _ = whoop.readStrapAlarm()
                }
            } else {
                syncBanner = "Saved \(modeLabel) schedule (\(enabledFirst.formattedHm)) locally — connect WHOOP strap to arm 0x42 & verify 0x43."
            }
        }
    }
}

struct AlarmDayEditorSheet: View {
    let schedule: WhoopAlarmDaySchedule
    let store: AppDefaultsStore
    @Environment(\.dismiss) private var dismiss
    @State private var timeDate = Date()
    @State private var mode: WhoopAlarmMode = .exact
    @State private var smartWindow = 15

    var body: some View {
        NavigationStack {
            Form {
                Section("Alarm Mode (OpenStrap Edge compatible)") {
                    Picker("Mode", selection: $mode) {
                        ForEach(WhoopAlarmMode.allCases, id: \.rawValue) { m in
                            Text(m.title).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("whoop-alarm-mode-picker")

                    if mode == .exact {
                        Text("Normal (Exact): buzzes strictly at your target wake time in the strap's RTC clock frame.")
                            .font(.system(size: 12)).foregroundColor(Theme.muted)
                    } else {
                        Text("Smart Wake: arms 61s high-frequency sync (0x60) inside your window to wake you in light sleep before the latest time.")
                            .font(.system(size: 12)).foregroundColor(Theme.muted)
                    }
                }

                Section(mode == .smart ? "Latest wake time & window" : "Exact wake time") {
                    DatePicker("Wake time", selection: $timeDate, displayedComponents: .hourAndMinute)
                    if mode == .smart {
                        Stepper("Smart window: \(smartWindow) min", value: $smartWindow, in: 5...60, step: 5)
                            .accessibilityIdentifier("whoop-alarm-smart-window-stepper")
                    }
                }
            }
            .navigationTitle("Edit Alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: timeDate)
                        try? store.upsertAlarmSchedule(WhoopAlarmDaySchedule(
                            weekday: schedule.weekday,
                            hour: comps.hour ?? 7,
                            minute: comps.minute ?? 0,
                            enabled: schedule.enabled,
                            mode: mode,
                            smartWindowMinutes: mode == .smart ? max(5, smartWindow) : 0
                        ))
                        dismiss()
                    }
                    .accessibilityIdentifier("whoop-alarm-save-button")
                }
            }
            .onAppear {
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                comps.hour = schedule.hour
                comps.minute = schedule.minute
                timeDate = Calendar.current.date(from: comps) ?? Date()
                mode = schedule.mode
                smartWindow = schedule.smartWindowMinutes > 0 ? schedule.smartWindowMinutes : 15
            }
        }
    }
}

/// Centralized `Profile & Defaults` screen reachable from the top of MoreTabView.
struct AppDefaultsView: View {
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var whoop: WhoopBLEManager

    @State private var snap = AppDefaultsSnapshot()
    @State private var birthDateValue: Date = {
        var comps = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        comps.year = (comps.year ?? 2026) - 28
        comps.month = 6
        comps.day = 15
        return Calendar(identifier: .gregorian).date(from: comps) ?? Date()
    }()
    @State private var profileSex: LabSex = .male
    @State private var syncedWeightSummary = "Log in Body"
    @State private var quickWeightOverrideText = ""
    @State private var syncedWaistSummary = "Log in Body → Measurements"
    @State private var oneMileMaxHrText = ""
    @State private var useManualHrZones = false
    @State private var manualZoneFloors: [Int] = [110, 128, 146, 164, 178]
    @State private var mealRows: [MealDefaultRow] = []
    @State private var otherMealTimes: [MealDefaultRow] = []
    @State private var mealHmText: [String: String] = [:]
    @State private var warmupSet1Pct: Int = 70
    @State private var warmupSet2Pct: Int = 90
    @State private var hiitPresets: [HiitPreset] = []
    @State private var editingHiitPreset: HiitPreset?
    @State private var newPresetName = ""
    @State private var stepBreakdown: WhoopStepsEngine.StepBreakdown?
    @State private var deloadEnabled = false
    @State private var zoneHistory: [WhoopDatedMetric] = []
    @State private var savedBanner = false
    @State private var errorMessage: String?

    private var computedAgeYears: Int {
        let today = services.clock.today()
        let dob = BodyDates.day(from: birthDateValue)
        return max(14, min(95, Int((Double(today.days(since: dob)) / 365.25).rounded(.down))))
    }

    private var computedZones: WhoopTrainingZones {
        let mileHr = Int(oneMileMaxHrText.trimmingCharacters(in: .whitespaces))
        let manual: [Int]? = useManualHrZones && manualZoneFloors.count == 5 ? manualZoneFloors : nil
        return zones(manualBounds: manual, oneMileMaxHr: mileHr)
    }

    /// The same calculation the Workout tab counts with, so the preview here is the range that is really used.
    private func zones(manualBounds: [Int]?, oneMileMaxHr: Int?) -> WhoopTrainingZones {
        WhoopDashboardPresenter.trainingZones(
            ageYears: Double(computedAgeYears), manualBounds: manualBounds, oneMileMaxHr: oneMileMaxHr,
            history: zoneHistory, on: services.clock.today()
        )
    }

    private static let hrZoneTitles = [
        "Zone 1 · Recovery",
        "Zone 2 · Aerobic Base",
        "Zone 3 · Tempo",
        "Zone 4 · Threshold",
        "Zone 5 · VO2 Max",
    ]
    private static let hrZoneTones: [Pill.Tone] = [.grey, .green, .amber, .gold, .red]

    var body: some View {
        Form {
            Section("Profile & Body Anchors (VO2, Energy & Zones)") {
                HStack {
                    Text("Name")
                    Spacer()
                    TextField("Name", text: $snap.userName)
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("defaults-profile-name")
                }
                DatePicker("Date of Birth", selection: $birthDateValue, in: ...Date(), displayedComponents: .date)
                    .accessibilityIdentifier("defaults-birth-date-picker")
                HStack {
                    Text("Computed Age & Tanaka Max HR")
                        .font(.system(size: 12.5))
                        .foregroundColor(Theme.muted)
                    Spacer()
                    Text("\(computedAgeYears) yrs · \(Int((208.0 - 0.7 * Double(computedAgeYears)).rounded())) bpm")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.green)
                }
                Picker("Sex", selection: $profileSex) {
                    Text("Male").tag(LabSex.male)
                    Text("Female").tag(LabSex.female)
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Weight (Auto-Synced from Body)")
                        Spacer()
                        Text(syncedWeightSummary)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(Theme.green)
                            .accessibilityIdentifier("defaults-auto-weight-label")
                    }
                    HStack {
                        Text("Log today's weigh-in (optional kg)")
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.muted)
                        Spacer()
                        TextField("Update kg", text: $quickWeightOverrideText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.system(size: 13))
                            .frame(width: 90)
                    }
                }
                Stepper("Height: \(Int(snap.heightCm.rounded())) cm", value: $snap.heightCm, in: 120...230, step: 1)
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Waist (Nes VO2 · Auto-Synced)")
                        Spacer()
                        Text(syncedWaistSummary)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(Theme.green)
                            .accessibilityIdentifier("defaults-auto-waist-label")
                    }
                    Text("Read-only from Body → Measurements (strictly site 'Waist', never 'Belly Button').")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.muted)
                }
                Picker("Skin Temp Unit", selection: $snap.temperatureUnit) {
                    ForEach(TemperatureUnitPreference.allCases, id: \.rawValue) { u in
                        Text(u.label).tag(u)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Weekly Window (HR Zones, 80/20 Split, +5% Cap & Strength)") {
                Picker("Window Mode", selection: $snap.weeklyWindow.mode) {
                    Text("Calendar Week").tag(WeeklyWindowMode.calendarWeek)
                    Text("Rolling N Days").tag(WeeklyWindowMode.rollingDays)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("defaults-weekly-window-mode-picker")

                if snap.weeklyWindow.mode == .calendarWeek {
                    Picker("Week Starts On", selection: $snap.weeklyWindow.startWeekday) {
                        Text("Monday (Mon–Sun)").tag(1)
                        Text("Sunday (Sun–Sat)").tag(7)
                        Text("Tuesday (Tue–Mon)").tag(2)
                        Text("Wednesday (Wed–Tue)").tag(3)
                        Text("Thursday (Thu–Wed)").tag(4)
                        Text("Friday (Fri–Thu)").tag(5)
                        Text("Saturday (Sat–Fri)").tag(6)
                    }
                    .accessibilityIdentifier("defaults-weekly-window-start-picker")
                } else {
                    Stepper("Rolling window: \(snap.weeklyWindow.rollingDays) days",
                            value: $snap.weeklyWindow.rollingDays, in: 3...28)
                        .accessibilityIdentifier("defaults-weekly-window-rolling-stepper")
                }

                let previewSpan = snap.weeklyWindow.resolve(asOf: services.clock.today())
                Text("Active span: \(previewSpan.headerTitle) (\(previewSpan.windowLabel)) · Cycle \(previewSpan.cycleKey)")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.green)
                    .accessibilityIdentifier("defaults-weekly-window-preview")
            }

            Section("Heart Rate Zones (Tanaka / 1-Mile / Karvonen / Manual)") {
                Picker("Zone Calculation", selection: $useManualHrZones) {
                    Text("Auto (\(computedZones.source.capitalized))").tag(false)
                    Text("Manual 5-Zone").tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("defaults-hr-zone-mode-picker")

                HStack {
                    Text("1-Mile Time Trial Max HR")
                    Spacer()
                    TextField("Optional BPM", text: $oneMileMaxHrText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
                NavigationLink {
                    WhoopPrinciplesAndLimiterView()
                } label: {
                    Text("Run Live WHOOP Peak-HR Calibration Test ›")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.green)
                }
                .accessibilityIdentifier("defaults-open-maxhr-test")

                let z = computedZones
                ForEach(0..<5, id: \.self) { idx in
                    hrZoneRow(idx: idx, zones: z)
                }
            }

            Section("Workout alerts on HR zone change") {
                Toggle("Vibrate on HR Zone Change", isOn: $snap.zoneChangeAlerts.vibrate)
                    .accessibilityIdentifier("defaults-zone-vibrate")
                Toggle("Wake Screen / Banner on HR Zone Change", isOn: $snap.zoneChangeAlerts.wakeScreen)
                    .accessibilityIdentifier("defaults-zone-wake")
                Text("Wake Screen off: no zone-change notification is posted at all, the zone chip in the app just follows. Vibrate works on its own and vibrates the phone. HIIT and Hold timer buzzes always stay on.")
                    .font(.system(size: 12)).foregroundColor(Theme.muted)
            }

            Section("Live heart-rate banner") {
                ForEach(HrBannerSection.allCases, id: \.self) { section in
                    Toggle(section.title, isOn: Binding(
                        get: { snap.hrBanner.isEnabled(section) },
                        set: { on in
                            if on { snap.hrBanner.enabledSections.insert(section) } else { snap.hrBanner.enabledSections.remove(section) }
                        }
                    ))
                    .accessibilityIdentifier("defaults-hr-banner-\(section.rawValue)")
                }
                Text("While a workout is active, a small banner with your live heart rate, zone and time shows above the tabs you switch on. It never shows when no workout is active.")
                    .font(.system(size: 12)).foregroundColor(Theme.muted)
            }

            Section("Gen5 Step Filter, Divisor & Category Breakdown") {
                Toggle("Strict walk/run gait filter (ignore class 0)", isOn: $snap.stepFilterGaitOnly)
                Stepper("stepTicksPerStep: \(String(format: "%.2f", snap.stepTicksPerStep))",
                        value: $snap.stepTicksPerStep, in: 0.5...30.0, step: 0.25)

                if let bd = stepBreakdown {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Detected steps by firmware activity_class:")
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.text)
                        Text("• Class 1 (Walk): \(bd.walkSteps) · Class 2 (Run): \(bd.runSteps) · Class 0 rejected: \(bd.rejectedNonGaitTicks) ticks")
                            .font(.system(size: 11.5)).foregroundColor(Theme.muted)
                        Text("By HR Zone: Z1 \(bd.zoneSteps[1]) · Z2 \(bd.zoneSteps[2]) · Z3 \(bd.zoneSteps[3]) · Z4 \(bd.zoneSteps[4]) · Z5 \(bd.zoneSteps[5])")
                            .font(.system(size: 11.5)).foregroundColor(Theme.green)
                    }
                    .padding(.vertical, 2)
                    .accessibilityIdentifier("defaults-step-breakdown")
                }
            }

            Section("HIIT Time & HR Presets (Tap row to Edit)") {
                ForEach(hiitPresets) { preset in
                    HStack {
                        Button {
                            editingHiitPreset = preset
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.name).font(.system(size: 13.5, weight: .semibold)).foregroundColor(Theme.text)
                                Text(preset.mode == .hrThreshold
                                     ? "HR Trigger: \(preset.highBpm) → \(preset.lowBpm) bpm ×\(preset.rounds)"
                                     : "Time: \(preset.workSec)s / \(preset.restSec)s ×\(preset.rounds)")
                                    .font(.system(size: 11.5)).foregroundColor(Theme.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)

                        Button(role: .destructive) {
                            try? services.appDefaults.deleteHiitPreset(id: preset.id)
                            hiitPresets = (try? services.appDefaults.hiitPresets()) ?? []
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 13))
                                .foregroundColor(Theme.red)
                                .padding(6)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Delete \(preset.name)")
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Delete", role: .destructive) {
                            try? services.appDefaults.deleteHiitPreset(id: preset.id)
                            hiitPresets = (try? services.appDefaults.hiitPresets()) ?? []
                        }
                    }
                }
                HStack {
                    TextField("New preset (e.g. Norwegian 4×4)", text: $newPresetName)
                    Button("Add 4×4") {
                        let title = newPresetName.trimmingCharacters(in: .whitespaces).isEmpty ? "Norwegian 4×4" : newPresetName
                        let p = HiitPreset(id: UUID().uuidString, name: title, mode: .time, workSec: 240, restSec: 180, rounds: 4, highBpm: 168, lowBpm: 130, position: hiitPresets.count + 1)
                        try? services.appDefaults.upsertHiitPreset(p)
                        newPresetName = ""
                        hiitPresets = (try? services.appDefaults.hiitPresets()) ?? []
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 12.5, weight: .bold))
                }
            }

            Section("Default Meal Times & Pre-Sleep Cutoffs") {
                if mealRows.isEmpty {
                    Text("No meals in the Active Diet or Saved Plans yet.")
                        .font(.system(size: 12)).foregroundColor(Theme.muted)
                }
                ForEach(mealRows, id: \.name) { row in
                    HStack {
                        Text(row.name)
                        Spacer()
                        TextField("HH:MM", text: Binding(
                            get: { mealHmText[row.name] ?? row.hm },
                            set: { mealHmText[row.name] = $0 }))
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("defaults-meal-time-\(AppDefaultsSnapshot.mealKey(row.name))")
                        if row.hasSavedTime {
                            Button { removeSavedMealTime(row.name) } label: { Image(systemName: "xmark.circle.fill").foregroundColor(Theme.muted) }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Remove saved time for \(row.name)")
                                .accessibilityIdentifier("defaults-meal-time-remove-\(AppDefaultsSnapshot.mealKey(row.name))")
                        }
                    }
                }
                if !otherMealTimes.isEmpty {
                    Text("Saved times for meals not in any current plan. A new meal with the same name would use them.")
                        .font(.system(size: 12)).foregroundColor(Theme.muted)
                    ForEach(otherMealTimes, id: \.name) { row in
                        HStack {
                            Text(row.name)
                            Spacer()
                            Text(row.hm).foregroundColor(Theme.muted)
                            Button { removeSavedMealTime(row.name) } label: { Image(systemName: "xmark.circle.fill").foregroundColor(Theme.muted) }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Remove saved time for \(row.name)")
                                .accessibilityIdentifier("defaults-other-meal-time-remove-\(AppDefaultsSnapshot.mealKey(row.name))")
                        }
                    }
                }
                Stepper("Meal-to-sleep warn: \(Format.number(snap.mealToSleepWarnHours, maxDecimals: 1))h (opt 4–6h)",
                        value: $snap.mealToSleepWarnHours, in: 1.5...5.0, step: 0.5)
                Stepper("Caffeine max: \(Int(snap.caffeineMaxMg)) mg",
                        value: $snap.caffeineMaxMg, in: 0...400, step: 25)
                HStack {
                    Text("Caffeine cutoff (HH:MM)")
                    Spacer()
                    TextField("12:00", text: $snap.caffeineCutoffHm).multilineTextAlignment(.trailing)
                }
                Stepper("Alcohol cutoff: \(Format.number(snap.alcoholCutoffHours, maxDecimals: 1))h before bed",
                        value: $snap.alcoholCutoffHours, in: 1.0...6.0, step: 0.5)
                Stepper("Hard training cutoff: \(Format.number(snap.hardTrainingCutoffHours, maxDecimals: 1))h before bed",
                        value: $snap.hardTrainingCutoffHours, in: 1.5...5.0, step: 0.5)
            }

            Section("Dynamic Sleep Targets & Wake Anchor") {
                Stepper("Rest day: \(Format.number(snap.sleepRestHours, maxDecimals: 1))h",
                        value: $snap.sleepRestHours, in: 5.5...10.0, step: 0.25)
                Stepper("Lifting day: \(Format.number(snap.sleepLiftingHours, maxDecimals: 1))h",
                        value: $snap.sleepLiftingHours, in: 6.0...10.5, step: 0.25)
                Stepper("Endurance day: \(Format.number(snap.sleepEnduranceHours, maxDecimals: 1))h",
                        value: $snap.sleepEnduranceHours, in: 6.5...11.0, step: 0.25)
                HStack {
                    Text("Target daily wake (HH:MM)")
                    Spacer()
                    TextField("07:00", text: $snap.targetWakeHm).multilineTextAlignment(.trailing)
                }
            }

            Section("Warm-Up Sets (Single Source of Truth), PR & Deload") {
                Stepper("Warm-up Set 1: \(warmupSet1Pct)% of working weight", value: $warmupSet1Pct, in: 35...90, step: 5)
                    .accessibilityIdentifier("defaults-warmup-set1-stepper")
                Stepper("Warm-up Set 2: \(warmupSet2Pct)% of working weight", value: $warmupSet2Pct, in: 45...95, step: 5)
                    .accessibilityIdentifier("defaults-warmup-set2-stepper")
                Text("Used directly across Workout exercise cards (1 warm-up = \(warmupSet1Pct)%, 2 warm-ups = \(warmupSet1Pct)% & \(warmupSet2Pct)%).")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.muted)
                Toggle("Require clean form for PR credit", isOn: $snap.requireCleanFormForPR)
                Stepper("Scheduled deload block: every \(snap.deloadScheduleWeeks) wks",
                        value: $snap.deloadScheduleWeeks, in: ScheduledDeload.weeks)
                Toggle("Active deload week ON", isOn: $deloadEnabled)
            }

            if savedBanner {
                Section {
                    Text("Saved Profile & Defaults ✓").foregroundColor(Theme.green)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Profile & Defaults")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .accessibilityIdentifier("app-defaults-save")
            }
        }
        .onAppear(perform: load)
        .sheet(item: $editingHiitPreset) { preset in
            HiitPresetEditorSheet(
                preset: preset,
                onSave: { updated in
                    try? services.appDefaults.upsertHiitPreset(updated)
                    hiitPresets = (try? services.appDefaults.hiitPresets()) ?? hiitPresets
                },
                onDelete: {
                    try? services.appDefaults.deleteHiitPreset(id: preset.id)
                    hiitPresets = (try? services.appDefaults.hiitPresets()) ?? hiitPresets
                }
            )
        }
        .errorAlert($errorMessage)
    }

    private func load() {
        let today = services.clock.today()
        zoneHistory = WhoopDashboardPresenter.zoneHistory(whoopDb: whoop.db, before: today)
        if let loaded = try? services.appDefaults.load() {
            snap = loaded
            mealRows = (try? services.appDefaults.mealDefaultRows(on: today)) ?? []
            otherMealTimes = (try? services.appDefaults.otherSavedMealTimes(on: today)) ?? []
            mealHmText = [:]
            oneMileMaxHrText = loaded.oneMileTrialMaxHr.map(String.init) ?? ""
            if let manual = loaded.manualHrZoneBounds, manual.count == 5 {
                useManualHrZones = true
                manualZoneFloors = manual
            } else {
                useManualHrZones = false
                let autoZ = zones(manualBounds: nil, oneMileMaxHr: loaded.oneMileTrialMaxHr)
                manualZoneFloors = autoZ.boundsBpm
            }
            let p1 = loaded.warmupPercents.first.map { Int(($0 * 100.0).rounded()) } ?? 70
            let p2 = loaded.warmupPercents.dropFirst().first.map { Int(($0 * 100.0).rounded()) } ?? 90
            warmupSet1Pct = p1
            warmupSet2Pct = max(p1 + 5, p2)
        }
        if let prefs = try? services.labSettings.load() {
            profileSex = prefs.sex
            if let bd = prefs.birthDate {
                birthDateValue = BodyDates.date(from: bd)
            }
        }
        if let latestW = (try? services.logBody.recentWeights(limit: 1))?.first {
            syncedWeightSummary = "\(Format.number(latestW.kg, maxDecimals: 1)) kg (\(latestW.date.string))"
        } else {
            syncedWeightSummary = "Not logged (Body → Weight)"
        }
        if let wc = try? WhoopLongevityEngines.latestWaistCm(from: services.db) {
            let waistDate = (try? services.db.query("""
                SELECT measured_on FROM body_measurements
                WHERE site = 'Waist' COLLATE NOCASE
                ORDER BY measured_on DESC, id DESC LIMIT 1
                """).first?.optionalText("measured_on")) ?? ""
            syncedWaistSummary = waistDate.isEmpty
                ? "\(Format.number(wc, maxDecimals: 1)) cm"
                : "\(Format.number(wc, maxDecimals: 1)) cm (\(waistDate))"
        } else {
            syncedWaistSummary = "Not logged (Body → Measurements)"
        }
        if let s = try? services.settings.load() {
            deloadEnabled = s.deload.enabled
        }
        var loadedPresets = (try? services.appDefaults.hiitPresets()) ?? []
        if loadedPresets.isEmpty {
            let def1 = HiitPreset(id: "norwegian-4x4", name: "Norwegian 4×4", mode: .time, workSec: 240, restSec: 180, rounds: 4, highBpm: 168, lowBpm: 130, position: 1)
            let def2 = HiitPreset(id: "hr-recovery", name: "HR 168/128 Trigger", mode: .hrThreshold, workSec: 60, restSec: 60, rounds: 6, highBpm: 168, lowBpm: 128, position: 2)
            try? services.appDefaults.upsertHiitPreset(def1)
            try? services.appDefaults.upsertHiitPreset(def2)
            loadedPresets = [def1, def2]
        }
        hiitPresets = loadedPresets

        if let db = whoop.db {
            let anchorDayStr = (try? db.query("SELECT MAX(date) AS md FROM metric_series").first?.optionalText("md")) ?? today.string
            let anchorDay = ISODate(anchorDayStr) ?? today
            if let bounds = WhoopSubstrateGates.calendarDayBounds(for: anchorDay) {
                stepBreakdown = try? WhoopStepsEngine.stepBreakdownFromDatabase(
                    whoopDb: db, startSec: bounds.dayStartSec, endSec: bounds.dayEndSec,
                    zones: computedZones, stepTicksPerStep: snap.stepTicksPerStep, filterGaitOnly: snap.stepFilterGaitOnly
                )
            }
        }
    }

    /// Takes effect at once, like deleting a HIIT preset; times typed in the other rows stay in the form until Save.
    private func removeSavedMealTime(_ name: String) {
        do {
            let key = AppDefaultsSnapshot.mealKey(name)
            try services.appDefaults.removeDefaultMealTime(forMeal: name)
            for existing in snap.defaultMealTimes.keys where AppDefaultsSnapshot.mealKey(existing) == key { snap.defaultMealTimes[existing] = nil }
            mealHmText[name] = nil
            let today = services.clock.today()
            mealRows = try services.appDefaults.mealDefaultRows(on: today)
            otherMealTimes = try services.appDefaults.otherSavedMealTimes(on: today)
            session.didChange()
        } catch {
            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }

    private func save() {
        do {
            let today = services.clock.today()
            var copy = snap
            for row in mealRows {
                let typed = (mealHmText[row.name] ?? row.hm).trimmingCharacters(in: .whitespaces)
                if typed != row.hm { copy.setMealTime(typed, forMeal: row.name) }
            }
            let mileTrimmed = oneMileMaxHrText.trimmingCharacters(in: .whitespaces)
            copy.oneMileTrialMaxHr = mileTrimmed.isEmpty ? nil : Int(mileTrimmed)
            if useManualHrZones {
                copy.manualHrZoneBounds = manualZoneFloors
                copy.zone2FloorBpm = manualZoneFloors[1]
                copy.zone2CeilingBpm = max(manualZoneFloors[1] + 5, manualZoneFloors[2] - 1)
            } else {
                copy.manualHrZoneBounds = nil
                let autoZ = zones(manualBounds: nil, oneMileMaxHr: copy.oneMileTrialMaxHr)
                copy.zone2FloorBpm = autoZ.boundsBpm[1]
                copy.zone2CeilingBpm = max(autoZ.boundsBpm[1] + 5, autoZ.boundsBpm[2] - 1)
            }
            let s1 = min(warmupSet1Pct, warmupSet2Pct - 5)
            let s2 = max(s1 + 5, warmupSet2Pct)
            copy.warmupPercents = [Double(s1) / 100.0, Double(s2) / 100.0]

            try services.appDefaults.save(copy)

            // Sync Profile (Name, Sex, BirthDate) + optional new weigh-in & Deload toggle
            let dobIso = BodyDates.day(from: birthDateValue)
            try LabProfileService(services.db).updateProfile(
                LabProfileService.defaultProfileID,
                name: copy.userName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Hitesh" : copy.userName,
                sex: profileSex,
                birthDate: dobIso
            )
            try services.labSettings.setSex(profileSex)
            try services.labSettings.setBirthDate(dobIso)
            let trimmedW = quickWeightOverrideText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedW.isEmpty, let wKg = Format.decimal(trimmedW), wKg > 20 {
                _ = try services.logBody.logWeight(kg: wKg, on: today)
                quickWeightOverrideText = ""
                syncedWeightSummary = "\(Format.number(wKg, maxDecimals: 1)) kg (\(today.string))"
            }
            try services.settings.setDeloadEnabled(deloadEnabled)

            mealRows = try services.appDefaults.mealDefaultRows(on: today)
            otherMealTimes = try services.appDefaults.otherSavedMealTimes(on: today)
            mealHmText = [:]
            savedBanner = true
            session.didChange()
        } catch {
            savedBanner = false
            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }

    @ViewBuilder
    private func hrZoneRow(idx: Int, zones: WhoopTrainingZones) -> some View {
        let lowBpm = useManualHrZones ? manualZoneFloors[idx] : zones.boundsBpm[idx]
        let highBpm = idx < 4 ? ((useManualHrZones ? manualZoneFloors[idx + 1] : zones.boundsBpm[idx + 1]) - 1) : zones.maxHrBpm
        if useManualHrZones {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Pill(text: "Z\(idx + 1)", tone: Self.hrZoneTones[idx])
                    Text(Self.hrZoneTitles[idx]).font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Text("\(manualZoneFloors[idx])–\(max(manualZoneFloors[idx], highBpm)) bpm")
                        .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.green)
                }
                Stepper("Zone \(idx + 1) floor: \(manualZoneFloors[idx]) bpm", value: Binding(
                    get: { manualZoneFloors[idx] },
                    set: { newVal in
                        manualZoneFloors[idx] = newVal
                        for next in (idx + 1)..<5 where manualZoneFloors[next] <= manualZoneFloors[next - 1] {
                            manualZoneFloors[next] = manualZoneFloors[next - 1] + 5
                        }
                        for prev in stride(from: idx - 1, through: 0, by: -1) where manualZoneFloors[prev] >= manualZoneFloors[prev + 1] {
                            manualZoneFloors[prev] = max(40, manualZoneFloors[prev + 1] - 5)
                        }
                        snap.zone2FloorBpm = manualZoneFloors[1]
                        snap.zone2CeilingBpm = max(manualZoneFloors[1] + 5, manualZoneFloors[2] - 1)
                    }
                ), in: 50...220, step: 1)
                .font(.system(size: 12))
                .foregroundColor(Theme.muted)
            }
            .accessibilityIdentifier("defaults-hr-zone-row-\(idx + 1)")
        } else {
            HStack {
                Pill(text: "Z\(idx + 1)", tone: Self.hrZoneTones[idx])
                Text(Self.hrZoneTitles[idx]).font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(lowBpm)–\(highBpm) bpm")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.green)
            }
            .accessibilityIdentifier("defaults-hr-zone-row-\(idx + 1)")
        }
    }
}
