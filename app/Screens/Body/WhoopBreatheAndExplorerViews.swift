import FitnessCore
import SwiftUI

/// Guided Breathing & Biofeedback Hoop Studio (Physiological Sigh, 4-7-8, Box, Resonance 5.5, L2 Calm Me)
/// + 24-Hour Baevsky Stress Curve + Three-Process Alertness Forecast.
struct WhoopBreatheAndStressView: View {
    let initialDay: ISODate
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager

    @State private var selectedProtocolId = "physiological_sigh"
    @State private var calmMeMode = false
    @State private var targetMinutes = 5
    @State private var wristHapticsEnabled = true
    @State private var isRunning = false
    @State private var sessionStartMs: Int64?
    @State private var elapsedMs = 0
    @State private var lastPhaseIndex = -1
    @State private var lastCycleNum = 0
    @State private var stressPoints: [WhoopHourlyStressPoint] = []
    @State private var timelineEvents: WhoopDayTimelineEvents?
    @State private var alertness: WhoopAlertnessForecast?
    @State private var rsaRespRateText: String?
    @State private var savedBanner: String?

    private let tickTimer = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private var activeProtocol: WhoopBreathProtocol {
        WhoopBreathProtocolCatalog.all.first { $0.id == selectedProtocolId } ?? WhoopBreathProtocolCatalog.all[0]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                breathingStudioCard
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Guided Breathing")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear(perform: reloadCurves)
        .onReceive(tickTimer) { _ in
            guard isRunning, let start = sessionStartMs else { return }
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            elapsedMs = max(0, Int(nowMs - start))

            if calmMeMode {
                let curHr = Double(whoop.liveHrBpm ?? 76)
                if curHr <= WhoopHrDownPacer.calmTargetBpm || elapsedMs >= WhoopHrDownPacer.maxDurationSec * 1000 {
                    finishBreathingSession()
                    return
                }
                let ivMs = WhoopHrDownPacer.intervalMs(currentHr: curHr, elapsedSec: Double(elapsedMs) / 1000.0)
                let beatCycle = elapsedMs / max(500, ivMs)
                if beatCycle != lastCycleNum {
                    lastCycleNum = beatCycle
                    if wristHapticsEnabled {
                        _ = whoop.triggerVibrationTest(loops: 1)
                    }
                }
            } else {
                if elapsedMs >= targetMinutes * 60 * 1000 {
                    finishBreathingSession()
                    return
                }
                let snap = activeProtocol.phaseAt(elapsedMs: elapsedMs)
                if snap.stageIndex != lastPhaseIndex || snap.cycleNumber != lastCycleNum {
                    lastPhaseIndex = snap.stageIndex
                    lastCycleNum = snap.cycleNumber
                    if wristHapticsEnabled && snap.hapticLoops > 0 {
                        if snap.kind == .exhale {
                            // Exhale = 2 distinct pulses separated by a 350 ms gap so wrist feel differs unmistakably from Inhale (1 pulse)
                            Task { @MainActor in
                                _ = whoop.triggerVibrationTest(loops: 1)
                                try? await Task.sleep(nanoseconds: 350_000_000)
                                _ = whoop.triggerVibrationTest(loops: 1)
                            }
                        } else {
                            _ = whoop.triggerVibrationTest(loops: 1)
                        }
                    }
                }
            }
        }
    }

    private var breathingStudioCard: some View {
        let phaseSnap = activeProtocol.phaseAt(elapsedMs: elapsedMs)
        let totalTargetMs = max(1, (calmMeMode ? 180 : targetMinutes * 60) * 1000)
        let sessionFrac = isRunning ? min(1.0, Double(elapsedMs) / Double(totalTargetMs)) : 0.15
        let outerProg: Double = {
            guard isRunning else { return 0.72 }
            if calmMeMode {
                let cur = Double(whoop.liveHrBpm ?? 76)
                let tgt = WhoopHrDownPacer.targetBpm(currentHr: cur, elapsedSec: Double(elapsedMs) / 1000.0)
                return min(1.0, max(0.15, tgt / 100.0))
            }
            return phaseSnap.kind == .exhale ? max(0.08, 1.0 - phaseSnap.stageProgress) : max(0.08, phaseSnap.stageProgress)
        }()

        let centerTitle: String = {
            if !isRunning { return calmMeMode ? "Calm Me" : activeProtocol.title }
            if calmMeMode {
                let cur = Double(whoop.liveHrBpm ?? 76)
                let tgt = Int(WhoopHrDownPacer.targetBpm(currentHr: cur, elapsedSec: Double(elapsedMs) / 1000.0).rounded())
                return "\(tgt) bpm"
            }
            return phaseSnap.label
        }()

        let centerSub: String = {
            if !isRunning {
                if let brpm = activeProtocol.breathsPerMinute {
                    return String(format: "%.1f br/min", brpm)
                }
                return "Guided timer"
            }
            let remSec = max(0, (totalTargetMs - elapsedMs) / 1000)
            return String(format: "%d:%02d left", remSec / 60, remSec % 60)
        }()

        let liveProxy = WhoopCardiacCoherenceEngine.liveRmssdProxy(rrMs: whoop.liveRrMs)

        return VStack(spacing: 12) {
            HStack {
                SectionLabel("Guided Breathing & Wrist Haptic Pacer")
                Spacer()
                if let rsaRespRateText {
                    Pill(text: "Sleep RSA \(rsaRespRateText)", tone: .green)
                }
            }

            // Quick chips for Huberman Physiological Sigh, 4-7-8, Box, Resonance 5.5, and L2 Calm Me
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    quickChip("Physio Sigh", id: "physiological_sigh", isCalm: false)
                    quickChip("4-7-8", id: "four_seven_eight", isCalm: false)
                    quickChip("Box 4-4-4-4", id: "box_4_4_4_4", isCalm: false)
                    quickChip("Resonance 5.5", id: "coherence_5_5", isCalm: false)
                    quickChip("Calm Me (L2)", id: "coherence_5_5", isCalm: true)
                }
            }

            if !calmMeMode {
                HStack {
                    Text("All 23 protocols").font(.system(size: 12.5)).foregroundColor(Theme.muted)
                    Spacer()
                    Picker("Protocol", selection: $selectedProtocolId) {
                        ForEach(WhoopBreathProtocolCatalog.all) { p in
                            Text(p.title).tag(p.id)
                        }
                    }
                    .tint(Theme.green)
                    .accessibilityIdentifier("whoop-breath-protocol-picker")
                }
            }

            ConcentricHoopView(
                outerProgress: sessionFrac,
                innerProgress: outerProg,
                mainLabel: centerTitle,
                subLabel: centerSub,
                innerColor: phaseSnap.kind == .exhale ? Theme.greenSoft : Theme.green,
                size: 172
            )

            Text(calmMeMode ? "Paces 3→8 bpm below your live HR using 1-pulse wrist haptics until HR settles ≤60 bpm." : activeProtocol.subtitle)
                .font(.system(size: 12))
                .foregroundColor(Theme.muted)
                .multilineTextAlignment(.center)

            HStack(spacing: 6) {
                Image(systemName: "applewatch.radiowaves.left.and.right")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.green)
                Text("Wrist buzz pattern: Inhale = 1 pulse · Exhale = 2 pulses (0.35s gap) · Hold = silent")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Theme.muted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.card2)
            .clipShape(Capsule())

            HStack(spacing: 8) {
                ForEach([2, 5, 10, 15], id: \.self) { mins in
                    Button("\(mins)m") { targetMinutes = mins }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(targetMinutes == mins ? Theme.onGreen : Theme.muted)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(targetMinutes == mins ? Theme.green : Theme.card2)
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                }
                Spacer()
                Toggle("Wrist buzz", isOn: $wristHapticsEnabled)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Theme.text)
                    .tint(Theme.green)
                    .fixedSize()
            }

            if let proxy = liveProxy {
                HStack {
                    Pill(text: proxy.label, tone: .green)
                    Text("Live RMSSD \(Int(proxy.rmssd.rounded())) ms")
                        .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.text)
                    Spacer()
                }
            }

            Button(isRunning ? "Finish Breathing Session" : "Start Guided Breathing") {
                if isRunning {
                    finishBreathingSession()
                } else {
                    startBreathingSession()
                }
            }
            .buttonStyle(PrimaryButtonStyle(ghost: isRunning))
            .accessibilityIdentifier("whoop-start-breathing-button")

            if let savedBanner {
                Text(savedBanner).font(.system(size: 12)).foregroundColor(Theme.green)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("whoop-breathing-studio-card")
    }

    private func quickChip(_ label: String, id: String, isCalm: Bool) -> some View {
        let selected = (isCalm && calmMeMode) || (!isCalm && !calmMeMode && selectedProtocolId == id)
        return Button(label) {
            calmMeMode = isCalm
            selectedProtocolId = id
        }
        .font(.system(size: 12, weight: selected ? .bold : .semibold))
        .foregroundColor(selected ? Theme.onGreen : Theme.text)
        .padding(.horizontal, 11).padding(.vertical, 6)
        .background(selected ? Theme.green : Theme.card2)
        .clipShape(Capsule())
        .buttonStyle(.plain)
        .accessibilityIdentifier("whoop-breath-chip-\(isCalm ? "calm_me" : id)")
    }

    private var stressCurveCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel("24-Hour Baevsky Stress Curve · \(initialDay.string)")
                Spacer()
                Pill(text: "Morning peak → Night taper", tone: .amber)
            }

            if stressPoints.count >= 2 {
                AnnotatedStressCurveView(
                    points: stressPoints,
                    events: timelineEvents,
                    height: 138
                )
                let wakeAvg = WhoopMath.mean(stressPoints.filter { !$0.isAsleep }.map(\.score)).map { Int($0.rounded()) } ?? 0
                let sleepAvg = WhoopMath.mean(stressPoints.filter(\.isAsleep).map(\.score)).map { Int($0.rounded()) } ?? 0
                Text("Waking mean \(wakeAvg)/100 vs nocturnal sleep mean \(sleepAvg)/100 (Baevsky SI from R-R intervals).")
                    .font(.system(size: 11.5)).foregroundColor(Theme.muted)
            } else {
                Text("No 1 Hz / R-R timeline recorded on \(initialDay.string) yet — wear WHOOP across waking & sleep hours to populate the 24h Baevsky curve.")
                    .font(.system(size: 12)).foregroundColor(Theme.muted)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("whoop-stress-curve-card")
    }

    private var alertnessForecastCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel("Three-Process Circadian Alertness Forecast")
                Spacer()
                if let al = alertness {
                    Pill(text: "Dip \(al.troughLabel)", tone: .green)
                }
            }

            if let al = alertness, al.points.count >= 4 {
                let sampled = stride(from: 0, to: al.points.count, by: max(1, al.points.count / 10)).map { al.points[$0] }
                let pts = sampled.map { ChartPoint(label: $0.clockLabel, value: $0.value * 100.0, series: "Alertness") }
                TrendChart(points: pts, height: 120, seriesColors: ["Alertness": Theme.greenSoft])
                Text("Åkerstedt & Folkard S + C + U − W shape · Lowest 2-hour alertness trough: \(al.troughLabel).")
                    .font(.system(size: 11.5)).foregroundColor(Theme.muted)
            } else {
                Text("Alertness curve populates once last night's wake time and sleep duration are scored.")
                    .font(.system(size: 12)).foregroundColor(Theme.muted)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("whoop-alertness-forecast-card")
    }

    private func startBreathingSession() {
        whoop.toggleLiveHeartRate(true)
        sessionStartMs = Int64(Date().timeIntervalSince1970 * 1000)
        elapsedMs = 0
        lastPhaseIndex = -1
        lastCycleNum = -1
        savedBanner = nil
        isRunning = true
    }

    private func finishBreathingSession() {
        isRunning = false
        let secs = max(1, elapsedMs / 1000)
        if let db = whoop.db, let startMs = sessionStartMs {
            let startSec = startMs / 1000
            let endSec = startSec + Int64(secs)
            let rr = whoop.liveRrMs.map(Double.init)
            var tAcc: Int64 = startMs
            let ts = whoop.liveRrMs.map { v -> Int64 in tAcc += Int64(v); return tAcc }
            let coh = WhoopCardiacCoherenceEngine.compute(rrMs: rr, rrTsMs: ts, pacedHz: activeProtocol.pacedHz)
            try? db.execute("""
                INSERT OR REPLACE INTO breathing_session (started_at, ended_at, pattern, seconds, coherence, confidence)
                VALUES (?, ?, ?, ?, ?, ?)
                """, [
                    .int(startSec), .int(endSec), .text(calmMeMode ? "calm_me" : activeProtocol.id),
                    .int(Int64(secs)), .optional(coh?.score), .optional(coh?.confidence),
                ])
            let cohText = coh.map { String(format: " · Coherence %.0f/100", $0.score) } ?? ""
            savedBanner = "Saved \(secs)s \(calmMeMode ? "Calm Me" : activeProtocol.title) session\(cohText)."
        }
        if wristHapticsEnabled {
            _ = whoop.sendRawCommandFrame(WhoopCommands.cmdStopHaptics(seq: 1, profile: whoop.activeBandProfile))
        }
    }

    private func reloadCurves() {
        guard let db = whoop.db,
              let snap = try? WhoopDashboardPresenter.build(whoopDb: db, fitnessDb: services.db, on: initialDay) else {
            return
        }
        let targetDay = ISODate(snap.scoredRecoveryDayId) ?? initialDay
        let rhr = snap.longevity.fitnessAge?.medianRhr ?? 54.0
        let maxHr = Double(snap.zones.maxHrBpm)
        let span: (Int64, Int64)? = {
            guard let on = snap.sleep.onsetSec, let off = snap.sleep.offsetSec else { return nil }
            return (on, off)
        }()
        stressPoints = (try? WhoopStressCurveEngine.build24HourCurve(
            whoopDb: db, day: targetDay, rhr: rhr, maxHr: maxHr, sleepSpan: span
        )) ?? []
        timelineEvents = try? WhoopDayTimelineEventsService.resolve(
            whoopDb: db, fitnessDb: services.db, on: targetDay
        )

        if let respRow = snap.contributors.first(where: { $0.id == "resp" }) {
            rsaRespRateText = "\(respRow.ringLabel) br/m"
        }

        let wakeHour: Double = {
            if let off = snap.sleep.offsetSec {
                let dt = Date(timeIntervalSince1970: TimeInterval(off))
                let c = Calendar.current.dateComponents([.hour, .minute], from: dt)
                return Double(c.hour ?? 7) + Double(c.minute ?? 0) / 60.0
            }
            return 7.0
        }()
        let sleepHrs = snap.sleep.totalSleepMinutes > 0 ? Double(snap.sleep.totalSleepMinutes) / 60.0 : 7.5
        alertness = WhoopAlertnessForecastEngine.compute(wakeLocalHour: wakeHour, sleepDurationHours: sleepHrs)
    }
}

/// Dedicated Standalone Stress Screen with in-screen `< Calendar DatePicker >` day selector,
/// 24-Hour Diurnal / Baevsky Stress Curve, and Three-Process Circadian Alertness Forecast.
struct WhoopStressDetailView: View {
    let initialDay: ISODate
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var whoop: WhoopBLEManager

    @State private var currentDay: ISODate
    @State private var stressPoints: [WhoopHourlyStressPoint] = []
    @State private var timelineEvents: WhoopDayTimelineEvents?
    @State private var alertness: WhoopAlertnessForecast?

    init(initialDay: ISODate) {
        self.initialDay = initialDay
        _currentDay = State(initialValue: initialDay)
    }

    private var today: ISODate { services.clock.today() }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                daySelectorBar
                stressCurveCard
                alertnessForecastCard
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Stress")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear(perform: reload)
        .onChange(of: currentDay) { _ in reload() }
        .accessibilityIdentifier("whoop-stress-detail-screen")
    }

    private var daySelectorBar: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                Button {
                    currentDay = currentDay.adding(days: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Theme.green)
                        .frame(width: 36, height: 36)
                        .background(Theme.card)
                        .overlay(Circle().stroke(Theme.line, lineWidth: 1))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("whoop-stress-prev-day")

                Spacer()
                DatePicker(
                    "Stress Date",
                    selection: Binding(
                        get: { BodyDates.date(from: currentDay) },
                        set: { currentDay = BodyDates.day(from: $0) }
                    ),
                    in: ...BodyDates.date(from: today),
                    displayedComponents: .date
                )
                .labelsHidden()
                .accessibilityIdentifier("whoop-stress-date-picker")
                Spacer()

                let canAdvance = currentDay < today
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(canAdvance ? Theme.green : Theme.muted.opacity(0.35))
                    .frame(width: 36, height: 36)
                    .background(Theme.card)
                    .overlay(Circle().stroke(Theme.line, lineWidth: 1))
                    .clipShape(Circle())
                    .contentShape(Circle())
                    .onTapGesture(count: 2) {
                        if canAdvance { currentDay = today }
                    }
                    .onTapGesture(count: 1) {
                        if canAdvance { currentDay = currentDay.adding(days: 1) }
                    }
                    .onLongPressGesture(minimumDuration: 0.45) {
                        if canAdvance { currentDay = today }
                    }
                    .allowsHitTesting(canAdvance)
                    .accessibilityElement()
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("Next day")
                    .accessibilityIdentifier("whoop-stress-next-day")
            }

            if currentDay < today {
                Button("Jump to Today") { currentDay = today }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(Theme.green)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("whoop-stress-today-button")
            }
        }
    }

    private var stressCurveCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel("Diurnal Stress Curve (24h Baevsky) · \(currentDay.string)")
                Spacer()
                Pill(text: "Morning peak → Night taper", tone: .amber)
            }

            if stressPoints.count >= 2 {
                AnnotatedStressCurveView(
                    points: stressPoints,
                    events: timelineEvents,
                    height: 162
                )
                let wakeAvg = WhoopMath.mean(stressPoints.filter { !$0.isAsleep }.map(\.score)).map { Int($0.rounded()) } ?? 0
                let sleepAvg = WhoopMath.mean(stressPoints.filter(\.isAsleep).map(\.score)).map { Int($0.rounded()) } ?? 0
                HStack(spacing: 12) {
                    statPill(label: "WAKING MEAN", value: "\(wakeAvg) / 100", color: Theme.amber)
                    statPill(label: "SLEEP MEAN", value: "\(sleepAvg) / 100", color: Theme.green)
                }
                Text("Derived hourly from beat-to-beat R-R interval tightness (Baevsky Stress Index). Drag across the curve to inspect any hour.")
                    .font(.system(size: 11.5)).foregroundColor(Theme.muted)
            } else {
                Text("No 1 Hz / R-R timeline recorded on \(currentDay.string) yet — wear WHOOP across waking & sleep hours to populate the 24h diurnal stress curve.")
                    .font(.system(size: 12)).foregroundColor(Theme.muted)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("whoop-stress-curve-card")
    }

    private func statPill(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 9.5, weight: .bold)).foregroundColor(Theme.muted)
            Text(value).font(.system(size: 15, weight: .bold)).foregroundColor(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(Theme.card2)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var alertnessForecastCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel("Three-Process Circadian Alertness Forecast")
                Spacer()
                if let al = alertness {
                    Pill(text: "Dip \(al.troughLabel)", tone: .green)
                }
            }

            if let al = alertness, al.points.count >= 4 {
                let sampled = stride(from: 0, to: al.points.count, by: max(1, al.points.count / 12)).map { al.points[$0] }
                let pts = sampled.map { ChartPoint(label: $0.clockLabel, value: $0.value * 100.0, series: "Alertness") }
                TrendChart(points: pts, height: 124, seriesColors: ["Alertness": Theme.greenSoft])
                Text("Åkerstedt & Folkard S + C + U − W shape · Lowest 2-hour alertness trough: \(al.troughLabel).")
                    .font(.system(size: 11.5)).foregroundColor(Theme.muted)
            } else {
                Text("Alertness curve populates once last night's wake time and sleep duration are scored for \(currentDay.string).")
                    .font(.system(size: 12)).foregroundColor(Theme.muted)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("whoop-alertness-forecast-card")
    }

    private func reload() {
        guard let db = whoop.db else {
            stressPoints = []
            timelineEvents = nil
            alertness = nil
            return
        }
        let snap = whoop.cachedDashboardSnapshot(for: currentDay, fitnessRevision: session.revision)
            ?? (try? WhoopDashboardPresenter.build(whoopDb: db, fitnessDb: services.db, on: currentDay))
        let rhr = snap?.longevity.fitnessAge?.medianRhr ?? 54.0
        let maxHr = Double(snap?.zones.maxHrBpm ?? 190)
        let span: (Int64, Int64)? = {
            guard let on = snap?.sleep.onsetSec, let off = snap?.sleep.offsetSec else { return nil }
            return (on, off)
        }()
        stressPoints = (try? WhoopStressCurveEngine.build24HourCurve(
            whoopDb: db, day: currentDay, rhr: rhr, maxHr: maxHr, sleepSpan: span
        )) ?? []
        timelineEvents = try? WhoopDayTimelineEventsService.resolve(
            whoopDb: db, fitnessDb: services.db, on: currentDay
        )

        if let sleep = snap?.sleep, sleep.totalSleepMinutes > 0 {
            let wakeHour: Double = {
                if let off = sleep.offsetSec {
                    let dt = Date(timeIntervalSince1970: TimeInterval(off))
                    let c = Calendar.current.dateComponents([.hour, .minute], from: dt)
                    return Double(c.hour ?? 7) + Double(c.minute ?? 0) / 60.0
                }
                return 7.0
            }()
            alertness = WhoopAlertnessForecastEngine.compute(
                wakeLocalHour: wakeHour,
                sleepDurationHours: Double(sleep.totalSleepMinutes) / 60.0
            )
        } else {
            alertness = nil
        }
    }
}

/// 24-Hour yellow Baevsky Stress Curve with translucent Workout bands (`[start_ts, end_ts]` + top `Workout` pill),
/// vertical Meal (`ate_at`) markers, and smooth finger-drag scrubber.
struct AnnotatedStressCurveView: View {
    let points: [WhoopHourlyStressPoint]
    let events: WhoopDayTimelineEvents?
    var height: CGFloat = 156

    @State private var selectedIndex: Int?

    var body: some View {
        let firstHour = points.first?.hour ?? 0
        let lastHour = max(firstHour + 1, points.last?.hour ?? 23)
        let minMin = Double(firstHour * 60)
        let maxMin = Double(lastHour * 60 + 59)
        let spanMin = max(60.0, maxMin - minMin)

        VStack(alignment: .leading, spacing: 6) {
            if let idx = selectedIndex, idx >= 0, idx < points.count {
                let pt = points[idx]
                let ctx = events?.contextNote(forHour: pt.hour)
                HStack(spacing: 8) {
                    Text("\(pt.label):00")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.amber)
                    Text("Stress \(Int(pt.score.rounded())) / 100")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Theme.text)
                    if let ctx {
                        Pill(text: ctx, tone: .green)
                    }
                    Spacer(minLength: 0)
                    Button {
                        selectedIndex = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Theme.card2)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let h = max(1, geo.size.height)
                let scores = points.map(\.score)
                let low = max(0.0, (scores.min() ?? 0.0) - 8.0)
                let high = min(100.0, max(low + 15.0, (scores.max() ?? 100.0) + 8.0))

                ZStack(alignment: .topLeading) {
                    // Subtle grid lines
                    ForEach([0.2, 0.5, 0.8], id: \.self) { frac in
                        Path { p in
                            let y = h * CGFloat(frac)
                            p.move(to: CGPoint(x: 0, y: y))
                            p.addLine(to: CGPoint(x: w, y: y))
                        }
                        .stroke(Theme.line.opacity(0.65), lineWidth: 1)
                    }

                    // Translucent Workout bands + compact top "Workout" pill badge
                    if let bands = events?.workoutBands {
                        ForEach(bands) { band in
                            let x0 = w * CGFloat(min(1.0, max(0.0, (Double(band.startMinuteOfDay) - minMin) / spanMin)))
                            let x1 = w * CGFloat(min(1.0, max(0.0, (Double(band.endMinuteOfDay) - minMin) / spanMin)))
                            let bw = max(8, x1 - x0)

                            Rectangle()
                                .fill(Theme.green.opacity(0.14))
                                .overlay(
                                    Rectangle()
                                        .stroke(Theme.green.opacity(0.45), lineWidth: 1)
                                )
                                .frame(width: bw, height: h)
                                .offset(x: min(w - bw, x0))

                            Text(band.badgeLabel)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(Theme.onGreen)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.green)
                                .clipShape(Capsule())
                                .offset(x: min(max(2, x0), max(2, w - 54)), y: 4)
                                .accessibilityIdentifier("stress-workout-pill-\(band.id)")
                        }
                    }

                    // Vertical dashed markers for logged meal timestamps (`ate_at`)
                    if let meals = events?.mealMarkers {
                        ForEach(meals) { meal in
                            let mx = w * CGFloat(min(1.0, max(0.0, (Double(meal.minuteOfDay) - minMin) / spanMin)))
                            Path { p in
                                p.move(to: CGPoint(x: mx, y: 0))
                                p.addLine(to: CGPoint(x: mx, y: h))
                            }
                            .stroke(Theme.greenSoft.opacity(0.65), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))

                            Circle()
                                .fill(Theme.greenSoft)
                                .frame(width: 5, height: 5)
                                .position(x: mx, y: h - 6)
                        }
                    }

                    // Yellow Baevsky Stress line
                    Canvas { ctx, size in
                        guard points.count >= 2 else { return }
                        let coords: [CGPoint] = points.enumerated().map { idx, pt in
                            let x = CGFloat(idx) / CGFloat(max(1, points.count - 1)) * size.width
                            let yFrac = (pt.score - low) / max(1.0, high - low)
                            let y = size.height - 8 - CGFloat(min(1.0, max(0.0, yFrac))) * (size.height - 20)
                            return CGPoint(x: x, y: y)
                        }
                        var path = Path()
                        path.move(to: coords[0])
                        for c in coords.dropFirst() {
                            path.addLine(to: c)
                        }
                        ctx.stroke(path, with: .color(Theme.amber), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

                        if let sel = selectedIndex, sel >= 0, sel < coords.count {
                            let sc = coords[sel]
                            var vLine = Path()
                            vLine.move(to: CGPoint(x: sc.x, y: 0))
                            vLine.addLine(to: CGPoint(x: sc.x, y: size.height))
                            ctx.stroke(vLine, with: .color(.white.opacity(0.92)), style: StrokeStyle(lineWidth: 1.8))
                            ctx.fill(Path(ellipseIn: CGRect(x: sc.x - 4.5, y: sc.y - 4.5, width: 9, height: 9)), with: .color(Theme.amber))
                            ctx.stroke(Path(ellipseIn: CGRect(x: sc.x - 4.5, y: sc.y - 4.5, width: 9, height: 9)), with: .color(.white), lineWidth: 1.5)
                        }
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let frac = min(1.0, max(0.0, drag.location.x / w))
                            selectedIndex = min(points.count - 1, max(0, Int((frac * Double(points.count - 1)).rounded())))
                        }
                )
            }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            HStack {
                Text("\(points.first?.label ?? "00"):00")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(Theme.muted)
                Spacer()
                if let events, (!events.workoutBands.isEmpty || !events.mealMarkers.isEmpty) {
                    HStack(spacing: 10) {
                        if !events.workoutBands.isEmpty {
                            HStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 2).fill(Theme.green.opacity(0.45)).frame(width: 8, height: 8)
                                Text("Workout (\(events.workoutBands.count))").font(.system(size: 10)).foregroundColor(Theme.muted)
                            }
                        }
                        if !events.mealMarkers.isEmpty {
                            HStack(spacing: 4) {
                                Circle().fill(Theme.greenSoft).frame(width: 6, height: 6)
                                Text("Meals (\(events.mealMarkers.count))").font(.system(size: 10)).foregroundColor(Theme.muted)
                            }
                        }
                    }
                }
                Spacer()
                Text("\(points.last?.label ?? "23"):00")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(Theme.muted)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("whoop-annotated-stress-chart")
    }
}

/// Complete 24-Variable Physiological Trend Explorer (`7d` / `30d` / `Custom Date Range`) with 28d Personal Normal Bands.
struct WhoopMetricsExplorerView: View {
    let initialDay: ISODate
    var initialMetricId: String = "rmssd"
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager

    enum RangeWindow: String, CaseIterable {
        case d7 = "7d"
        case d30 = "30d"
        case custom = "Custom"
    }

    @State private var selectedMetricId = "rmssd"
    @State private var didApplyInitialMetric = false
    @State private var rangeWindow: RangeWindow = .d30
    @State private var customStart = Date().addingTimeInterval(-30 * 86_400)
    @State private var customEnd = Date()
    @State private var bundle: WhoopMetricTrendBundle?
    @State private var intradayBinning: WhoopIntradayBinning = .m5
    @State private var intradayDay: ISODate = ISODate("2026-11-30")!
    @State private var intradaySeries: WhoopIntradayHrTempSeries?
    @State private var tempUnit: TemperatureUnitPreference = .celsius
    @State private var band: MetricTrendBand?
    @State private var lowerText = ""
    @State private var upperText = ""
    @State private var bandError: String?
    @FocusState private var editingBand: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                controlsCard
                if selectedMetricId == "heart_rate" || selectedMetricId == "skin_temp" {
                    intradayBinningCard
                }
                chartCard
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .navigationTitle("24-Metric Trends")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear {
            if !didApplyInitialMetric {
                selectedMetricId = initialMetricId
                didApplyInitialMetric = true
            }
            tempUnit = (try? services.appDefaults.load().temperatureUnit) ?? .celsius
            intradayDay = initialDay
            if let db = whoop.db,
               let maxDateStr = try? db.query("SELECT MAX(date) AS md FROM metric_series").first?.optionalText("md"),
               let iso = ISODate(maxDateStr) {
                intradayDay = iso
                let parts = iso.string.split(separator: "-").compactMap { Int($0) }
                if parts.count == 3, let endDt = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) {
                    customEnd = endDt
                    customStart = endDt.addingTimeInterval(-29 * 86_400)
                }
            }
            reload()
        }
        .onChange(of: selectedMetricId) { _ in reload() }
        .onChange(of: rangeWindow) { _ in reload() }
        .onChange(of: customStart) { _ in reload() }
        .onChange(of: customEnd) { _ in reload() }
        .onChange(of: intradayBinning) { _ in reloadIntraday() }
        .onChange(of: intradayDay) { _ in reloadIntraday() }
        .accessibilityIdentifier("whoop-metrics-explorer-view")
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Physiological Variable (\(WhoopMetricsExplorerService.catalogue.count) tracked)")
            Picker("Variable", selection: $selectedMetricId) {
                ForEach(WhoopMetricsExplorerService.catalogue) { item in
                    Text("\(item.title) (\(item.unit))").tag(item.id)
                }
            }
            .tint(Theme.green)
            .accessibilityIdentifier("whoop-explorer-metric-picker")

            Picker("Range", selection: $rangeWindow) {
                ForEach(RangeWindow.allCases, id: \.rawValue) { w in
                    Text(w.rawValue).tag(w)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("whoop-explorer-range-picker")

            if rangeWindow == .custom {
                HStack {
                    DatePicker("From", selection: $customStart, displayedComponents: .date)
                        .font(.system(size: 12.5))
                    DatePicker("To", selection: $customEnd, displayedComponents: .date)
                        .font(.system(size: 12.5))
                }
            }
        }
        .card()
    }

    private var intradayBinningCard: some View {
        let isHr = (selectedMetricId == "heart_rate")
        let unitText = isHr ? "bpm" : tempUnit.label
        let pts: [ChartPoint] = (intradaySeries?.buckets ?? []).compactMap { b in
            guard let v = isHr ? b.avgHrBpm : b.avgTempDisplay else { return nil }
            return ChartPoint(label: b.clockLabel, value: v, series: isHr ? "Heart Rate" : "Skin Temp")
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel("Intraday \(isHr ? "Heart Rate" : "Skin Temperature") · \(intradayDay.string)")
                Spacer()
                DatePicker(
                    "Day",
                    selection: Binding(
                        get: { BodyDates.date(from: intradayDay) },
                        set: { intradayDay = BodyDates.day(from: $0) }
                    ),
                    displayedComponents: .date
                )
                .labelsHidden()
            }

            HStack(spacing: 5) {
                ForEach(WhoopIntradayBinning.allCases, id: \.rawValue) { bin in
                    let active = (intradayBinning == bin)
                    Button(bin.label) { intradayBinning = bin }
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(active ? Theme.onGreen : Theme.text)
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .background(active ? Theme.green : Theme.card2)
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("whoop-explorer-bin-\(bin.label)")
                }
            }

            if pts.count >= 2 {
                TrendChart(
                    points: pts,
                    height: 152,
                    seriesColors: [
                        "Heart Rate": Theme.red,
                        "Skin Temp": Theme.greenSoft,
                    ]
                )
                Text("Binned at \(intradayBinning.label) from 1 Hz WHOOP telemetry (\(unitText)).")
                    .font(.system(size: 11)).foregroundColor(Theme.muted)
            } else {
                Text("No 1 Hz samples recorded on \(intradayDay.string) for \(isHr ? "Heart Rate" : "Skin Temperature").")
                    .font(.system(size: 12)).foregroundColor(Theme.muted)
            }

            NavigationLink {
                WhoopWakingPostMealInspectorView(initialDay: intradayDay)
            } label: {
                HStack {
                    Text("Open Waking & Post-Meal HR / Temp Inspector (+25m Jump Pills)")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(Theme.green)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Theme.green)
                }
                .padding(10)
                .background(Theme.card2)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("whoop-explorer-open-waking-postmeal")
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("whoop-explorer-intraday-card")
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let b = bundle {
                HStack {
                    SectionLabel("\(b.definition.title) · \(rangeWindow.rawValue)")
                    Spacer()
                    if let med = b.median28d {
                        Pill(text: "28d Med \(Format.number(med, maxDecimals: 1)) \(b.definition.unit)", tone: .green)
                    }
                }

                if b.points.count >= 2 {
                    let isCustom = band?.mode == .custom
                    let lowSeries = isCustom ? "Lower limit" : "Normal Low"
                    let highSeries = isCustom ? "Upper limit" : "Normal High"
                    let pts: [ChartPoint] = b.points.flatMap { p -> [ChartPoint] in
                        let shortLbl = String(p.date.suffix(5))
                        var rows = [ChartPoint(label: shortLbl, value: p.value, series: b.definition.title)]
                        if let lo = band?.low, let hi = band?.high {
                            rows.append(ChartPoint(label: shortLbl, value: lo, series: lowSeries))
                            rows.append(ChartPoint(label: shortLbl, value: hi, series: highSeries))
                        }
                        return rows
                    }
                    TrendChart(
                        points: pts,
                        height: 184,
                        seriesColors: [
                            b.definition.title: Theme.green,
                            lowSeries: Theme.muted.opacity(0.45),
                            highSeries: Theme.muted.opacity(0.45),
                        ]
                    )
                    Text("Slide your finger across the chart to inspect any day's exact date and \(b.definition.unit) reading.")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.greenSoft)
                    if isCustom, let band, band.low != nil {
                        Text("Your limits: \(band.lowText) – \(band.highText) \(b.definition.unit) · \(b.points.count) days plotted.")
                            .font(.system(size: 11.5)).foregroundColor(Theme.muted)
                    } else if !isCustom, let lo = band?.low, let hi = band?.high {
                        Text("Personal normal band (28d median ± 1.48×MAD): \(Format.number(lo, maxDecimals: 1)) – \(Format.number(hi, maxDecimals: 1)) \(b.definition.unit) · \(b.points.count) days plotted.")
                            .font(.system(size: 11.5)).foregroundColor(Theme.muted)
                    }
                } else {
                    Text("Not enough scored days in this date window for \(b.definition.title) yet.")
                        .font(.system(size: 12.5)).foregroundColor(Theme.muted)
                }
                bandControls(metricId: b.definition.id, unit: b.definition.unit)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("whoop-explorer-chart-card")
    }

    @ViewBuilder
    private func bandControls(metricId: String, unit: String) -> some View {
        Picker("Band", selection: Binding(
            get: { band?.mode ?? .standard },
            set: { mode in
                try? MetricTrendBandStore(services.db).setMode(mode, metricId: metricId)
                refreshBand()
            }
        )) {
            ForEach(MetricTrendBand.Mode.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("whoop-explorer-band-mode")

        if band?.mode == .custom {
            HStack(spacing: 8) {
                TextField("Lower", text: $lowerText)
                    .accessibilityIdentifier("whoop-explorer-band-lower")
                TextField("Upper", text: $upperText)
                    .accessibilityIdentifier("whoop-explorer-band-upper")
                Text(unit).font(.system(size: 12)).foregroundColor(Theme.muted)
                Button("Save") { saveLimits(metricId: metricId) }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.green)
                    .accessibilityIdentifier("whoop-explorer-band-save")
            }
            .keyboardType(.decimalPad)
            .textFieldStyle(.roundedBorder)
            .focused($editingBand)
            if let bandError {
                Text(bandError)
                    .font(.system(size: 12)).foregroundColor(Theme.red)
                    .accessibilityIdentifier("whoop-explorer-band-error")
            }
        }
    }

    private func refreshBand() {
        band = bundle.flatMap { try? MetricTrendBandStore(services.db).band(for: $0, tempUnit: tempUnit) }
        lowerText = band?.lowText ?? ""
        upperText = band?.highText ?? ""
        bandError = nil
    }

    private func saveLimits(metricId: String) {
        do {
            try MetricTrendBandStore(services.db).saveLimits(lower: lowerText, upper: upperText, metricId: metricId, tempUnit: tempUnit)
            editingBand = false
            refreshBand()
        } catch {
            bandError = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }

    private func reload() {
        guard let db = whoop.db else { return }
        let anchorStr = (try? db.query("SELECT MAX(date) AS md FROM metric_series WHERE date <= ?", [.text(initialDay.string)]).first?.optionalText("md")) ?? initialDay.string
        let anchorIso = ISODate(anchorStr) ?? initialDay

        let startIso: ISODate
        let endIso: ISODate
        switch rangeWindow {
        case .d7:
            endIso = anchorIso
            startIso = anchorIso.adding(days: -6)
        case .d30:
            endIso = anchorIso
            startIso = anchorIso.adding(days: -29)
        case .custom:
            startIso = isoFromDate(customStart)
            endIso = max(startIso, isoFromDate(customEnd))
        }
        bundle = try? WhoopMetricsExplorerService.loadTrend(
            whoopDb: db, metricId: selectedMetricId, startDate: startIso, endDate: endIso, tempUnit: tempUnit
        )
        refreshBand()
        reloadIntraday()
    }

    private func reloadIntraday() {
        guard selectedMetricId == "heart_rate" || selectedMetricId == "skin_temp" else { return }
        intradaySeries = try? WhoopWakingPostMealEngine.loadIntradaySeries(
            whoopDb: whoop.db, on: intradayDay, binning: intradayBinning, tempUnit: tempUnit
        )
    }

    private func isoFromDate(_ d: Date) -> ISODate {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        let s = String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
        return ISODate(s) ?? initialDay
    }
}

/// Dedicated 24-Hour Heart Rate & Skin Temperature Stacked Scrubber ("Through the night" layout:
/// no Y-axes, Start Time bottom-left, End Time bottom-right, vertical white finger scrubber,
/// Wake / Meal / Workout markers, and one-tap `+25 min` event zoom pills).
struct WhoopWakingPostMealInspectorView: View {
    let initialDay: ISODate
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager

    @State private var currentDay: ISODate
    @State private var model: WhoopWakingPostMealInspectorModel?

    init(initialDay: ISODate) {
        self.initialDay = initialDay
        _currentDay = State(initialValue: initialDay)
    }

    private var today: ISODate { services.clock.today() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                dayBar
                if let m = model {
                    eventJumpPillsCard(m)
                    stackedDualLineCard(m)
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Waking & Post-Meal HR / Temp")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear(perform: reload)
        .onChange(of: currentDay) { _ in reload() }
        .accessibilityIdentifier("whoop-waking-postmeal-screen")
    }

    private var dayBar: some View {
        HStack {
            Button {
                currentDay = currentDay.adding(days: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Theme.green)
                    .frame(width: 34, height: 34)
                    .background(Theme.card)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("waking-postmeal-prev-day")

            Spacer()
            DatePicker(
                "Date",
                selection: Binding(
                    get: { BodyDates.date(from: currentDay) },
                    set: { currentDay = BodyDates.day(from: $0) }
                ),
                in: ...BodyDates.date(from: today),
                displayedComponents: .date
            )
            .labelsHidden()
            .accessibilityIdentifier("waking-postmeal-date-picker")
            Spacer()

            let canNext = currentDay < today
            Button {
                if canNext { currentDay = currentDay.adding(days: 1) }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(canNext ? Theme.green : Theme.muted.opacity(0.35))
                    .frame(width: 34, height: 34)
                    .background(Theme.card)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canNext)
            .accessibilityIdentifier("waking-postmeal-next-day")
        }
    }

    private func eventJumpPillsCard(_ m: WhoopWakingPostMealInspectorModel) -> some View {
        let pills = m.events.allEventJumpPills
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel("One-Tap Event Jump Pills (+25m Scrubber Lock)")
                Spacer()
                if m.activeEventId != nil {
                    Button("Reset 24h") {
                        model = m.resettingFullDay(binning: .m5)
                    }
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(Theme.green)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("waking-postmeal-reset-24h")
                }
            }

            if pills.isEmpty {
                Text("No Wake, Meal (ate_at), or Workout timestamps logged on \(currentDay.string) yet — full 24h scrubbable curve shown below.")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(pills) { pill in
                            let isActive = (m.activeEventId == pill.id)
                            Button(pill.displayPillLabel) {
                                let res: WhoopIntradayBinning = m.binning == .m5 ? .m5 : .m1
                                model = m.focusing(onEvent: pill, resolution: res)
                            }
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(isActive ? Theme.onGreen : Theme.text)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(isActive ? Theme.green : Theme.card2)
                            .overlay(
                                Capsule()
                                    .stroke(isActive ? Theme.green : Theme.line, lineWidth: 1)
                            )
                            .clipShape(Capsule())
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("waking-postmeal-pill-\(pill.id)")
                        }
                    }
                }
            }

            HStack(spacing: 5) {
                ForEach(WhoopIntradayBinning.allCases, id: \.rawValue) { bin in
                    let active = (m.binning == bin)
                    Button(bin.label) {
                        model = m.withBinning(bin)
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(active ? Theme.onGreen : Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 26)
                    .background(active ? Theme.green : Theme.card2)
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("waking-postmeal-bin-\(bin.label)")
                }
            }
        }
        .card(padding: 12)
    }

    private func stackedDualLineCard(_ m: WhoopWakingPostMealInspectorModel) -> some View {
        let buckets = m.visibleBuckets
        let hasAny = buckets.contains(where: \.hasData)
        let spanMin = Double(max(1, m.windowEndMin - m.windowStartMin))

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel("Heart Rate & Skin Temp (\(m.tempUnit.label)) · \(m.binning.label) Binning")
                Spacer()
                Text("No Y-axis · Drag to scrub")
                    .font(.system(size: 10.5))
                    .foregroundColor(Theme.muted)
            }

            if !hasAny {
                Text("No 1 Hz heart-rate or skin-temperature samples recorded on \(m.day.string) in this window.")
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.muted)
            } else {
                GeometryReader { geo in
                    let w = max(1, geo.size.width)
                    let h = max(1, geo.size.height)
                    let halfH = h * 0.5
                    let hrVals = buckets.compactMap(\.avgHrBpm)
                    let hrLo = (hrVals.min() ?? 50) - 2
                    let hrHi = max(hrLo + 6, (hrVals.max() ?? 110) + 2)
                    let tmpVals = buckets.compactMap(\.avgTempDisplay)
                    let tmpLo = (tmpVals.min() ?? 33.0) - 0.15
                    let tmpHi = max(tmpLo + 0.4, (tmpVals.max() ?? 36.5) + 0.15)

                    ZStack(alignment: .topLeading) {
                        // Workout shaded spans inside visible window
                        ForEach(m.events.workoutBands) { wb in
                            if wb.endMinuteOfDay >= m.windowStartMin && wb.startMinuteOfDay <= m.windowEndMin {
                                let x0 = w * CGFloat(min(1.0, max(0.0, Double(wb.startMinuteOfDay - m.windowStartMin) / spanMin)))
                                let x1 = w * CGFloat(min(1.0, max(0.0, Double(wb.endMinuteOfDay - m.windowStartMin) / spanMin)))
                                Rectangle()
                                    .fill(Theme.green.opacity(0.11))
                                    .frame(width: max(4, x1 - x0), height: h)
                                    .offset(x: x0)
                            }
                        }

                        // Wake & Meal vertical dashed annotation lines
                        ForEach(m.events.allEventJumpPills) { ev in
                            if ev.minuteOfDay >= m.windowStartMin && ev.minuteOfDay <= m.windowEndMin {
                                let ex = w * CGFloat(min(1.0, max(0.0, Double(ev.minuteOfDay - m.windowStartMin) / spanMin)))
                                let markerColor: Color = ev.kind == "wake" ? Theme.gold : (ev.kind == "meal" ? Theme.amber : Theme.green)
                                Path { p in
                                    p.move(to: CGPoint(x: ex, y: 0))
                                    p.addLine(to: CGPoint(x: ex, y: h))
                                }
                                .stroke(markerColor.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
                            }
                        }

                        // Horizontal divider between stacked HR lane and Skin Temp lane
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: halfH))
                            p.addLine(to: CGPoint(x: w, y: halfH))
                        }
                        .stroke(Theme.line, lineWidth: 1)

                        Text("HEART RATE")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(Theme.muted)
                            .offset(x: 8, y: 6)

                        Text("SKIN TEMP (\(m.tempUnit.label))")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(Theme.muted)
                            .offset(x: 8, y: halfH + 6)

                        Canvas { ctx, size in
                            let laneH = size.height * 0.5
                            // Upper lane: HR
                            var hrPath = Path()
                            var hrStarted = false
                            for (idx, b) in buckets.enumerated() {
                                guard let bpm = b.avgHrBpm else { continue }
                                let x = CGFloat(idx) / CGFloat(max(1, buckets.count - 1)) * size.width
                                let frac = min(1.0, max(0.0, (bpm - hrLo) / max(1.0, hrHi - hrLo)))
                                let y = laneH - 8 - CGFloat(frac) * (laneH - 24)
                                if !hrStarted {
                                    hrPath.move(to: CGPoint(x: x, y: y))
                                    hrStarted = true
                                } else {
                                    hrPath.addLine(to: CGPoint(x: x, y: y))
                                }
                            }
                            ctx.stroke(hrPath, with: .color(Theme.red), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))

                            // Lower lane: Skin Temp
                            var tmpPath = Path()
                            var tmpStarted = false
                            for (idx, b) in buckets.enumerated() {
                                guard let td = b.avgTempDisplay else { continue }
                                let x = CGFloat(idx) / CGFloat(max(1, buckets.count - 1)) * size.width
                                let frac = min(1.0, max(0.0, (td - tmpLo) / max(0.1, tmpHi - tmpLo)))
                                let y = size.height - 8 - CGFloat(frac) * (laneH - 24)
                                if !tmpStarted {
                                    tmpPath.move(to: CGPoint(x: x, y: y))
                                    tmpStarted = true
                                } else {
                                    tmpPath.addLine(to: CGPoint(x: x, y: y))
                                }
                            }
                            ctx.stroke(tmpPath, with: .color(Theme.greenSoft), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))

                            // Vertical white finger-scrubber line + intersection dots
                            if let sel = m.selectedBucketIndex, sel >= 0, sel < buckets.count {
                                let sx = CGFloat(sel) / CGFloat(max(1, buckets.count - 1)) * size.width
                                var vLine = Path()
                                vLine.move(to: CGPoint(x: sx, y: 0))
                                vLine.addLine(to: CGPoint(x: sx, y: size.height))
                                ctx.stroke(vLine, with: .color(.white), style: StrokeStyle(lineWidth: 2.0))

                                if let bpm = buckets[sel].avgHrBpm {
                                    let frac = min(1.0, max(0.0, (bpm - hrLo) / max(1.0, hrHi - hrLo)))
                                    let sy = laneH - 8 - CGFloat(frac) * (laneH - 24)
                                    let r = CGRect(x: sx - 4.5, y: sy - 4.5, width: 9, height: 9)
                                    ctx.fill(Path(ellipseIn: r), with: .color(Theme.red))
                                    ctx.stroke(Path(ellipseIn: r), with: .color(.white), lineWidth: 1.5)
                                }
                                if let td = buckets[sel].avgTempDisplay {
                                    let frac = min(1.0, max(0.0, (td - tmpLo) / max(0.1, tmpHi - tmpLo)))
                                    let sy = size.height - 8 - CGFloat(frac) * (laneH - 24)
                                    let r = CGRect(x: sx - 4.5, y: sy - 4.5, width: 9, height: 9)
                                    ctx.fill(Path(ellipseIn: r), with: .color(Theme.greenSoft))
                                    ctx.stroke(Path(ellipseIn: r), with: .color(.white), lineWidth: 1.5)
                                }
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { drag in
                                guard !buckets.isEmpty else { return }
                                let frac = min(1.0, max(0.0, drag.location.x / w))
                                let idx = min(buckets.count - 1, max(0, Int((frac * Double(buckets.count - 1)).rounded())))
                                var copy = m
                                copy.selectedBucketIndex = idx
                                copy.focusedEventNote = nil
                                model = copy
                            }
                    )
                }
                .frame(height: 184)
                .background(Theme.card2.opacity(0.45))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .accessibilityIdentifier("waking-postmeal-dual-canvas")

                // Start Time bottom-left · End Time bottom-right (no Y-axis clutter)
                HStack {
                    Text(m.startTimeLabel)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.muted)
                    Spacer()
                    Text(m.endTimeLabel)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.muted)
                }

                // SELECTED readout box below the chart
                if let sel = m.selectedBucket {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("SELECTED · \(sel.clockLabel)")
                                .font(.system(size: 11.5, weight: .heavy, design: .monospaced))
                                .foregroundColor(.white)
                            if let note = m.focusedEventNote {
                                Text(note)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundColor(Theme.green)
                            }
                        }
                        Spacer(minLength: 4)
                        Text(sel.avgHrBpm.map { "\(Int($0.rounded())) bpm" } ?? "— bpm")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(Theme.red)
                        Text("·")
                            .foregroundColor(Theme.muted)
                        Text(sel.avgTempDisplay.map { String(format: "%.1f %@", $0, m.tempUnit.label) } ?? "— \(m.tempUnit.label)")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(Theme.greenSoft)
                    }
                    .padding(10)
                    .background(Theme.card2)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("waking-postmeal-selected-readout")
                }
            }
        }
        .card(padding: 13)
    }

    private func reload() {
        let unit = (try? services.appDefaults.load().temperatureUnit) ?? .celsius
        model = try? WhoopWakingPostMealEngine.buildInspector(
            whoopDb: whoop.db,
            fitnessDb: services.db,
            on: currentDay,
            binning: .m5,
            tempUnit: unit
        )
    }
}
