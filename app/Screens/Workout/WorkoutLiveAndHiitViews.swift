import FitnessCore
import SwiftUI

/// 176pt concentric dual-hoop gauge: outer hoop = round progress, inner hoop = live BPM or interval timer.
struct ConcentricHoopView: View {
    let outerProgress: Double
    let innerProgress: Double
    let mainLabel: String
    let subLabel: String
    var innerColor: Color = Theme.green
    var size: CGFloat = 176

    var body: some View {
        let outerWidth: CGFloat = 10
        let innerWidth: CGFloat = 12
        let innerSize = size - 34

        ZStack {
            Circle().stroke(Theme.line, lineWidth: outerWidth)
                .frame(width: size, height: size)
            Circle()
                .trim(from: 0, to: max(0.01, min(1.0, outerProgress)))
                .stroke(Theme.greenSoft, style: StrokeStyle(lineWidth: outerWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: size, height: size)

            Circle().stroke(Theme.line, lineWidth: innerWidth)
                .frame(width: innerSize, height: innerSize)
            Circle()
                .trim(from: 0, to: max(0.01, min(1.0, innerProgress)))
                .stroke(innerColor, style: StrokeStyle(lineWidth: innerWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: innerSize, height: innerSize)

            VStack(spacing: 3) {
                Text(mainLabel)
                    .font(.system(size: 32, weight: .heavy))
                    .foregroundColor(Theme.text)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(subLabel)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
            }
            .padding(.horizontal, 26)
        }
        .frame(width: size, height: size)
    }
}

/// Compact Live WHOOP Session Hoop Strip + Pending Auto-Detected Workout Proposal Banner on WorkoutDayScreen.
struct WorkoutWhoopLiveBar: View {
    let today: ISODate
    /// Only the live heart-rate and zone widget, for pinning at the top of an exercise screen. The Workout screen underneath
    /// keeps owning the lock-screen card, the HIIT engine and the heart-rate hook, so this copy never starts a second one.
    var heroOnly = false
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager

    @State private var activeSession: WorkoutSessionRecord?
    @State private var completedToday: [WorkoutSessionRecord] = []
    @State private var weeklyZ2CompletedMin: Int = 0
    @State private var weeklyZ45CompletedMin: Int = 0
    @State private var activeCoachingMode: WhoopCoachingMode = .generalHealth
    @State private var weeklyZoneHeaderTitle: String = "Mon–Sun HR Zone Targets"
    @State private var weeklyZoneWindowLabel: String = "This week"
    @State private var liveZ2Sec: Int = 0
    @State private var liveZ45Sec: Int = 0
    @State private var recentHrSpark: [Double] = []
    @State private var zones = WhoopTrainingZones(source: "tanaka", boundsBpm: [100, 120, 140, 160, 175], maxHrBpm: 190)
    @State private var lockScreenThrottler = LiveWorkoutLockScreenThrottler(refreshIntervalSec: 15)
    @State private var zoneAlerts = ZoneChangeAlerts.silent
    @State private var pendingProposals: [WhoopActivityProposal] = []
    @State private var showingHiit = false
    @State private var hiitEngine: DualModeHiitEngine?
    @State private var editingSession: WorkoutSessionRecord?
    @State private var hiitSummaryBadge: String?
    @State private var elapsedTick = 0
    @State private var mergeOffer: MergeOffer?
    @State private var zoneBreakdown: WeeklyZoneFocus?

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 10) {
            liveStrip
            if !heroOnly {
                zoneTargetStrip
                if !completedToday.isEmpty {
                    completedSessionsCard
                }
                ForEach(pendingProposals) { prop in
                    proposalCard(prop)
                }
            }
        }
        .task(id: "\(today.string)-\(session.revision)-\(whoop.autoDerivationRevision)") {
            await reloadAsync()
        }
        .onAppear {
            if !heroOnly { attachBackgroundLiveHrHook() }
        }
        .onReceive(timer) { nowDate in
            let nowSec = Int64(nowDate.timeIntervalSince1970)
            if !heroOnly { tickHiitEngineIfActive(nowSec: nowSec, latestBpm: whoop.liveHrBpm) }

            if let active = activeSession {
                elapsedTick += 1
                let bpm = whoop.liveHrBpm
                if let bpm, bpm > 0 {
                    recentHrSpark.append(Double(bpm))
                    if recentHrSpark.count > 24 { recentHrSpark.removeFirst() }
                    let z = WorkoutSessionService.zoneIndex(forBpm: bpm, zones: zones)
                    if z == 2 { liveZ2Sec += 1 }
                    if z >= 4 { liveZ45Sec += 1 }
                }
                let hero = currentHeroPresentation(active: active, bpm: bpm, nowSec: nowSec)
                let decision = lockScreenThrottler.evaluate(tsSec: nowSec, zoneIndex: hero.zoneIndex, alerts: zoneAlerts)
                if decision.shouldPublish && !heroOnly {
                    LiveWorkoutNotificationDispatcher.shared.updateLiveWorkoutCard(
                        hero: hero,
                        playAlertSound: decision.playAlertSound
                    )
                }
            } else if let bpm = whoop.liveHrBpm, bpm > 0 {
                recentHrSpark.append(Double(bpm))
                if recentHrSpark.count > 24 { recentHrSpark.removeFirst() }
            }
        }
        .alert("Merge Split Workout?", isPresented: Binding(get: { mergeOffer != nil }, set: { if !$0 { mergeOffer = nil } }), presenting: mergeOffer) { offer in
            Button("Merge") { mergeOffered(offer) }
            Button("Keep Separate", role: .cancel) { editingSession = offer.second }
        } message: { offer in
            Text(offer.message)
        }
        .sheet(item: $zoneBreakdown) { focus in
            WeeklyZoneBreakdownSheet(focus: focus, zones: zones, today: today)
                .environmentObject(services)
                .environmentObject(whoop)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showingHiit) {
            WhoopHiitSheet(zones: zones, engine: $hiitEngine, hiitSummaryBadge: $hiitSummaryBadge)
                .environmentObject(services)
                .environmentObject(whoop)
                .preferredColorScheme(.dark)
        }
        .sheet(item: $editingSession, onDismiss: {
            reload()
            session.didChange()
        }) { rec in
            WorkoutSessionEditorSheet(sessionRecord: rec, zones: zones)
                .environmentObject(services)
                .environmentObject(whoop)
                .preferredColorScheme(.dark)
        }
    }

    private func zoneAccentColor(_ role: LiveWorkoutZoneThemeRole) -> Color {
        switch role {
        case .neutralGrey: return Theme.muted
        case .blue: return Color(hex: 0x4DA3FF)
        case .emeraldGreen: return Theme.green
        case .amber: return Theme.amber
        case .orange: return Color(hex: 0xFF8A3D)
        case .crimson: return Theme.red
        }
    }

    private func currentHeroPresentation(active: WorkoutSessionRecord, bpm: Int?, nowSec: Int64) -> LiveWorkoutHeroPresentation {
        LiveWorkoutHeroPresentation.build(
            bpm: bpm,
            zones: zones,
            elapsedSec: max(0, Int(nowSec - active.startTs)),
            weeklyZone2DoneMin: weeklyZ2CompletedMin,
            weeklyZone2TargetMin: 150,
            weeklyZone45DoneMin: weeklyZ45CompletedMin,
            weeklyZone45TargetMin: 50,
            sessionZone2Sec: liveZ2Sec,
            sessionZone45Sec: liveZ45Sec,
            activeMode: activeCoachingMode
        )
    }

    @ViewBuilder
    private var liveStrip: some View {
        if let active = activeSession {
            let nowSec = Int64(Date().timeIntervalSince1970) + Int64(elapsedTick * 0)
            let resolvedBpm = whoop.liveHrBpm ?? (recentHrSpark.last.map { Int($0.rounded()) })
            let hero = currentHeroPresentation(active: active, bpm: resolvedBpm, nowSec: nowSec)
            let accent = zoneAccentColor(hero.themeRole)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("● \(hero.zoneBannerText)")
                        .font(.system(size: 12.5, weight: .heavy))
                        .tracking(0.5)
                        .foregroundColor(accent)
                        .accessibilityIdentifier("workout-hero-zone-banner")
                    if !hero.zoneBpmRangeText.isEmpty {
                        Text(hero.zoneBpmRangeText)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Theme.muted)
                    }
                    Spacer(minLength: 4)
                    Text("⏱ \(hero.elapsedText)")
                        .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.text)
                        .accessibilityIdentifier("workout-hero-elapsed")
                }

                HStack(alignment: .lastTextBaseline, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(hero.bpmText)
                            .font(.system(size: 42, weight: .black, design: .rounded))
                            .foregroundColor(Theme.text)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                            .accessibilityIdentifier("workout-hero-bpm")
                        Text("BPM")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(accent)
                    }

                    Spacer(minLength: 4)

                    VStack(alignment: .trailing, spacing: 4) {
                        if let badge = hiitSummaryBadge {
                            Pill(text: badge, tone: .amber)
                        }
                        SparklineView(
                            values: recentHrSpark.count >= 2 ? recentHrSpark : [118, 124, 130, 128],
                            width: 128,
                            height: 26
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(hero.targetProgressText)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Theme.text)
                            .accessibilityIdentifier("workout-hero-target-progress")
                        Spacer(minLength: 4)
                        Text(hero.sessionZoneSummaryText)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Theme.muted)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.line.opacity(0.9))
                            Capsule()
                                .fill(accent)
                                .frame(width: max(8, geo.size.width * CGFloat(hero.targetProgressFraction)))
                        }
                    }
                    .frame(height: 8)
                }

                HStack(spacing: 8) {
                    Text(active.sport)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.muted)
                    Spacer(minLength: 4)
                    if !heroOnly {
                        Button("Activity") { showingHiit = true }
                            .buttonStyle(CompactButtonStyle(ghost: true))
                            .accessibilityIdentifier("workout-open-hiit-button")
                    }
                    Button("Finish") { finishActiveSession(active) }
                        .buttonStyle(CompactButtonStyle())
                        .accessibilityIdentifier("workout-finish-session-button")
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [accent.opacity(0.24), Theme.card],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(accent.opacity(0.65), lineWidth: 1.5))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("workout-live-session-bar")
        } else {
            HStack(spacing: 10) {
                let bpm = whoop.liveHrBpm
                RingView(
                    progress: bpm != nil ? 0.65 : 0.12,
                    size: 44,
                    lineWidth: 4.5,
                    label: bpm.map(String.init) ?? "HR",
                    color: Theme.green
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text("WHOOP Session & Activity")
                        .font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                    Text(hiitSummaryBadge ?? "Live 0x03 zones, wrist haptics & set BPM")
                        .font(.system(size: 11.5)).foregroundColor(Theme.muted).lineLimit(1)
                }
                Spacer(minLength: 4)
                if !heroOnly {
                    Button("Activity") { showingHiit = true }
                        .buttonStyle(CompactButtonStyle(ghost: true))
                        .accessibilityIdentifier("workout-open-hiit-button")
                }
                Button("Start") { startLiveSession() }
                    .buttonStyle(CompactButtonStyle())
                    .accessibilityIdentifier("workout-start-session-button")
            }
            .card(padding: 11)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("workout-idle-session-bar")
        }
    }

    private func proposalCard(_ prop: WhoopActivityProposal) -> some View {
        let durMin = max(1, Int((prop.endTs - prop.startTs) / 60))
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                SectionLabel("Activity Detected · what were you doing?")
                Spacer()
                Pill(text: "\(durMin) min", tone: .amber)
            }
            HStack {
                Text("\(prop.dayId) · \(hm(prop.startTs))–\(hm(prop.endTs))")
                    .font(.system(size: 13.5, weight: .semibold)).foregroundColor(Theme.text)
                Spacer()
                Menu {
                    ForEach(DetectedActivityKind.allCases, id: \.self) { kind in
                        Button(kind.title, role: kind == .ignore ? .destructive : nil) { chooseActivity(prop, kind) }
                    }
                } label: {
                    Text("Choose ▾").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.onGreen)
                        .padding(.horizontal, 12).padding(.vertical, 7).background(Theme.green).clipShape(Capsule())
                }
                .accessibilityIdentifier("workout-activity-picker-\(prop.id)")
            }
        }
        .card(padding: 12, highlighted: true)
        .accessibilityIdentifier("workout-auto-proposal-\(prop.id)")
    }

    private var zoneTargetStrip: some View {
        let z2Done = weeklyZ2CompletedMin + (liveZ2Sec / 60)
        let z2Left = max(0, 150 - z2Done)
        let z45Done = weeklyZ45CompletedMin + (liveZ45Sec / 60)
        let z45Left = max(0, 50 - z45Done)

        return VStack(alignment: .leading, spacing: 6) {
            SectionLabel("\(weeklyZoneHeaderTitle) (\(weeklyZoneWindowLabel))")
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    RingView(
                        progress: min(1.0, max(0.06, Double(z2Done) / 150.0)),
                        size: 36,
                        lineWidth: 3.5,
                        label: "\(z2Done)m",
                        color: Theme.green
                    )
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Zone 2 (\(zones.boundsBpm[1])–\(zones.boundsBpm[2] - 1))")
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.text).lineLimit(1)
                        Text("\(z2Done)/150m · \(z2Left)m left")
                            .font(.system(size: 10.5)).foregroundColor(Theme.muted)
                    }
                    Spacer(minLength: 0)
                }
                .padding(9)
                .background(Theme.card)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .contentShape(RoundedRectangle(cornerRadius: 12))
                .onTapGesture { zoneBreakdown = .zone2 }
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("workout-zone2-card")

                HStack(spacing: 8) {
                    RingView(
                        progress: min(1.0, max(0.06, Double(z45Done) / 50.0)),
                        size: 36,
                        lineWidth: 3.5,
                        label: "\(z45Done)m",
                        color: Theme.gold
                    )
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Zone 4–5 (≥\(zones.boundsBpm[3]))")
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.text).lineLimit(1)
                        Text("\(z45Done)/50m · \(z45Left)m left")
                            .font(.system(size: 10.5)).foregroundColor(Theme.muted)
                    }
                    Spacer(minLength: 0)
                }
                .padding(9)
                .background(Theme.card)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .contentShape(RoundedRectangle(cornerRadius: 12))
                .onTapGesture { zoneBreakdown = .zone4And5 }
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("workout-zone45-card")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout-zone-progress-strip")
    }

    private var completedSessionsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Logged sessions today (\(completedToday.count)) · tap for Timeline × HR")
            ForEach(completedToday) { rec in
                Button {
                    editingSession = rec
                } label: {
                    HStack {
                        Text("\(rec.sport) · \(hm(rec.startTs))–\(rec.endTs.map(hm) ?? "now")")
                            .font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                        Spacer()
                        if let st = rec.strain {
                            Pill(text: String(format: "Strain %.1f", st), tone: .gold)
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold)).foregroundColor(Theme.muted)
                    }
                    .padding(.vertical, 3)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("workout-completed-session-\(rec.id)")
            }
        }
        .card(padding: 11)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout-completed-sessions-list")
    }

    private func attachBackgroundLiveHrHook() {
        whoop.onLiveHeartRateSample = { bpm, tsSec in
            tickHiitEngineIfActive(nowSec: tsSec, latestBpm: bpm)
            guard let active = activeSession else { return }
            let hero = currentHeroPresentation(active: active, bpm: bpm, nowSec: tsSec)
            let decision = lockScreenThrottler.evaluate(tsSec: tsSec, zoneIndex: hero.zoneIndex, alerts: zoneAlerts)
            if decision.shouldPublish {
                LiveWorkoutNotificationDispatcher.shared.updateLiveWorkoutCard(
                    hero: hero,
                    playAlertSound: decision.playAlertSound
                )
            }
        }
    }

    private func tickHiitEngineIfActive(nowSec: Int64, latestBpm: Int?) {
        guard var eng = hiitEngine else { return }
        let prevPhase = eng.phase
        let prevRound = eng.currentRound
        if eng.preset.mode == .time || eng.preset.mode == .hold {
            _ = eng.tick(nowSec: nowSec)
        } else {
            _ = eng.checkHrDurationCap(nowSec: nowSec)
            if eng.phase == prevPhase, let bpm = latestBpm, bpm > 0 {
                _ = eng.ingestHeartRate(tsSec: nowSec, bpm: bpm)
            }
        }
        // Vibrate WHOOP strap ONLY (never phone haptics) whenever phase or round transitions
        if eng.phase != prevPhase || eng.currentRound != prevRound {
            switch eng.phase {
            case .completed:
                _ = whoop.triggerStrapBuzz(pattern: 3, loops: 3)
            case .restOrRecoverLower:
                _ = whoop.triggerStrapBuzz(pattern: 2, loops: 2)
            case .workOrPushUpper:
                _ = whoop.triggerStrapBuzz(pattern: 1, loops: 1)
            case .prep:
                _ = whoop.triggerStrapBuzz(pattern: 2, loops: 2)
            }
        }
        hiitEngine = eng
        if eng.phase == .completed {
            hiitSummaryBadge = "HIIT Complete ✓"
        } else if eng.preset.mode == .hold {
            let dur = eng.phase == .prep ? eng.preset.prepSec : eng.preset.workSec
            let rem = max(0, dur - Int(nowSec - eng.phaseStartedSec))
            hiitSummaryBadge = String(format: "Hold %d/%d · %@ %02d:%02d", eng.currentRound, eng.preset.rounds, eng.phase == .prep ? "Get ready" : "Hold", rem / 60, rem % 60)
        } else if eng.preset.mode == .time {
            let dur = eng.phase == .workOrPushUpper ? eng.preset.workSec : eng.preset.restSec
            let rem = max(0, dur - Int(nowSec - eng.phaseStartedSec))
            let lbl = eng.phase == .workOrPushUpper ? "Work" : "Rest"
            hiitSummaryBadge = String(format: "HIIT R%d/%d · %@ %02d:%02d", eng.currentRound, eng.preset.rounds, lbl, rem / 60, rem % 60)
        } else {
            switch eng.preset.hrGoalMode {
            case .fixedRounds:
                hiitSummaryBadge = "HIIT R\(eng.currentRound)/\(eng.preset.rounds)"
            case .totalDuration:
                let remMin = max(1, (eng.preset.totalDurationSec - Int(nowSec - eng.sessionStartedSec) + 59) / 60)
                hiitSummaryBadge = "HIIT R\(eng.currentRound) (\(remMin)m left)"
            case .openUnlimited:
                hiitSummaryBadge = "HIIT R\(eng.currentRound) ∞"
            }
        }
    }

    private func reload() {
        zoneAlerts = (try? services.appDefaults.load().zoneChangeAlerts) ?? .silent
        let allOnDay = (try? services.workoutSessions.sessions(on: today)) ?? []
        activeSession = allOnDay.first(where: { $0.endTs == nil })
        completedToday = allOnDay.filter { $0.endTs != nil && $0.countsAsWorkout }
        if let snap = whoop.cachedDashboardSnapshot(for: today, fitnessRevision: session.revision) {
            zones = snap.zones
            pendingProposals = snap.pendingWorkoutProposals
            weeklyZ2CompletedMin = snap.coaching.weeklyZone2Minutes
            weeklyZ45CompletedMin = snap.coaching.weeklyZone4And5Minutes
            activeCoachingMode = snap.coaching.evaluation.activeMode
            weeklyZoneHeaderTitle = snap.coaching.weeklyZoneHeaderTitle
            weeklyZoneWindowLabel = snap.coaching.weeklyZoneWindowLabel
        }
    }

    private func reloadAsync() async {
        let allOnDay = (try? services.workoutSessions.sessions(on: today)) ?? []
        activeSession = allOnDay.first(where: { $0.endTs == nil })
        completedToday = allOnDay.filter { $0.endTs != nil && $0.countsAsWorkout }
        if let snap = await whoop.loadDashboardSnapshot(for: today, fitnessDb: services.db, fitnessRevision: session.revision) {
            zones = snap.zones
            pendingProposals = snap.pendingWorkoutProposals
            weeklyZ2CompletedMin = snap.coaching.weeklyZone2Minutes
            weeklyZ45CompletedMin = snap.coaching.weeklyZone4And5Minutes
            activeCoachingMode = snap.coaching.evaluation.activeMode
            weeklyZoneHeaderTitle = snap.coaching.weeklyZoneHeaderTitle
            weeklyZoneWindowLabel = snap.coaching.weeklyZoneWindowLabel
        }
    }

    private func startLiveSession() {
        let nowSec = Int64(Date().timeIntervalSince1970)
        liveZ2Sec = 0
        liveZ45Sec = 0
        lockScreenThrottler.reset()
        zoneAlerts = (try? services.appDefaults.load().zoneChangeAlerts) ?? .silent
        LiveWorkoutNotificationDispatcher.shared.requestAuthorizationIfNeeded()
        attachBackgroundLiveHrHook()
        if let res = try? services.workoutSessions.startSession(
            performedOn: today, kind: .lifting, sport: "Strength", startTs: nowSec, profile: whoop.activeBandProfile
        ) {
            _ = whoop.sendRawCommandFrame(res.toggleHrFrame)
            whoop.toggleLiveHeartRate(true)
            activeSession = res.session
            let hero = currentHeroPresentation(active: res.session, bpm: whoop.liveHrBpm, nowSec: nowSec)
            let decision = lockScreenThrottler.evaluate(tsSec: nowSec, zoneIndex: hero.zoneIndex, alerts: zoneAlerts)
            if decision.shouldPublish {
                LiveWorkoutNotificationDispatcher.shared.updateLiveWorkoutCard(
                    hero: hero, playAlertSound: false
                )
            }
        }
    }

    private func finishActiveSession(_ rec: WorkoutSessionRecord) {
        let nowSec = Int64(Date().timeIntervalSince1970)
        let hrSamples = loadHrSamples(from: rec.startTs, to: nowSec)
        if let res = try? services.workoutSessions.finishSession(
            id: rec.id, endTs: nowSec, hrSamples: hrSamples, zones: zones, rhr: 52.0, isFemale: false, profile: whoop.activeBandProfile
        ) {
            _ = whoop.sendRawCommandFrame(res.toggleHrFrame)
            whoop.toggleLiveHeartRate(false)
            LiveWorkoutNotificationDispatcher.shared.clearLiveWorkoutCard()
            activeSession = nil
            reload()
            let all = (try? services.workoutSessions.sessions(on: res.session.performedOn)) ?? []
            if let earlier = WorkoutSessionService.mergeCandidate(for: res.session, among: all) {
                mergeOffer = MergeOffer(first: earlier.startTs <= res.session.startTs ? earlier : res.session,
                                        second: earlier.startTs <= res.session.startTs ? res.session : earlier)
            } else {
                editingSession = res.session
            }
        }
    }

    private func mergeOffered(_ offer: MergeOffer) {
        if let merged = try? WorkoutMergeActions.merge(offer, services: services, whoop: whoop, zones: zones) {
            reload()
            session.didChange()
            editingSession = merged
        }
    }

    private func chooseActivity(_ prop: WhoopActivityProposal, _ activity: DetectedActivityKind) {
        guard let db = whoop.db else { return }
        let created = try? services.workoutSessions.acceptDetectedActivity(proposalId: prop.id, activity: activity, analyticsStore: WhoopAnalyticsStore(db))
        reload()
        session.didChange()
        if let created, created.countsAsWorkout { editingSession = created }
    }

    private func loadHrSamples(from startTs: Int64, to endTs: Int64) -> [(tsSec: Int64, bpm: Int)] {
        WorkoutHrSamples.load(whoop: whoop, from: startTs, to: endTs)
    }

    private func formatElapsed(_ sec: Int) -> String {
        String(format: "%02d:%02d", sec / 60, sec % 60)
    }

    private func hm(_ epochSec: Int64) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(epochSec)))
    }
}

// MARK: - Concentric Dual-Hoop HIIT Sheet (`0x13` / `0x4F` WHOOP Strap-Only Haptics)

struct WhoopHiitSheet: View {
    let zones: WhoopTrainingZones
    @Binding var engine: DualModeHiitEngine?
    @Binding var hiitSummaryBadge: String?
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager
    @Environment(\.dismiss) private var dismiss

    @State private var mode: HiitTriggerMode = .time
    @State private var hrGoalMode: HiitHrGoalMode = .fixedRounds
    @State private var workSec: Int = 60
    @State private var restSec: Int = 60
    @State private var rounds: Int = 4
    @State private var prepSec: Int = 20
    @State private var totalDurationMin: Int = 20
    @State private var highBpm: Int = 168
    @State private var lowBpm: Int = 128
    @State private var presets: [HiitPreset] = []
    @State private var editingPreset: HiitPreset?
    @State private var nowSec: Int64 = Int64(Date().timeIntervalSince1970)
    @State private var didLoadInitial = false

    private let uiTicker = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private var headerGoalPillText: String {
        let curRound = engine?.currentRound ?? 1
        if mode == .hold { return "Set \(curRound) / \(rounds)" }
        if mode == .time || hrGoalMode == .fixedRounds {
            return "Round \(curRound) / \(rounds)"
        }
        switch hrGoalMode {
        case .fixedRounds:
            return "Round \(curRound) / \(rounds)"
        case .totalDuration:
            if let eng = engine {
                let remSec = max(0, eng.preset.totalDurationSec - Int(nowSec - eng.sessionStartedSec))
                return String(format: "R%d · %02d:%02d left", curRound, remSec / 60, remSec % 60)
            }
            return "R\(curRound) · \(totalDurationMin)m total"
        case .openUnlimited:
            return "Round \(curRound) · ∞"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            SectionLabel("WHOOP Strap Haptics Only · Opcode \(whoop.activeBandProfile.isGen5 ? "0x13" : "0x4F")")
                            Text("Activity Timer").font(.system(size: 20, weight: .bold)).foregroundColor(Theme.text)
                        }
                        Spacer()
                        Pill(text: headerGoalPillText, tone: .green)
                    }

                    modeSwitcher
                    presetBar
                    concentricDial
                    parameterSteppers

                    HStack(spacing: 10) {
                        if engine == nil || engine?.phase == .completed {
                            Button("Start") { startEngine() }
                                .buttonStyle(PrimaryButtonStyle())
                                .accessibilityIdentifier("hiit-start-button")
                        } else {
                            Button("Keep in top bar") {
                                dismiss()
                            }
                            .buttonStyle(PrimaryButtonStyle(ghost: true))
                            Button("End") {
                                engine = nil
                                hiitSummaryBadge = nil
                            }
                            .buttonStyle(PrimaryButtonStyle())
                        }
                    }
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("Activity Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        persistLastUsedSettings()
                        dismiss()
                    }
                    .accessibilityIdentifier("hiit-done-button")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Hide Keyboard") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .font(.system(size: 12))
                }
            }
            .onAppear(perform: loadPresetsAndLastUsed)
            .onReceive(uiTicker) { d in
                nowSec = Int64(d.timeIntervalSince1970)
            }
            .sheet(item: $editingPreset) { p in
                HiitPresetEditorSheet(
                    preset: p,
                    onSave: { updated in
                        try? services.appDefaults.upsertHiitPreset(updated)
                        presets = (try? services.appDefaults.hiitPresets()) ?? presets
                        applyPreset(updated)
                    },
                    onDelete: {
                        try? services.appDefaults.deleteHiitPreset(id: p.id)
                        presets = (try? services.appDefaults.hiitPresets()) ?? presets
                    }
                )
            }
        }
    }

    private var modeSwitcher: some View {
        HStack(spacing: 0) {
            modeOption("HIIT Time", .time, id: "hiit-mode-time")
            modeOption("HIIT HR", .hrThreshold, id: "hiit-mode-hr")
            modeOption("Timed Hold", .hold, id: "hiit-mode-hold")
        }
        .padding(3)
        .background(Theme.card)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func modeOption(_ title: String, _ target: HiitTriggerMode, id: String) -> some View {
        let on = (mode == target)
        return Button {
            mode = target
            engine = nil
            persistLastUsedSettings()
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(on ? Theme.onGreen : Theme.muted)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(on ? Theme.green : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private var presetBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(presets) { p in
                    HStack(spacing: 4) {
                        Button(p.name) {
                            applyPreset(p)
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.green)
                        .buttonStyle(.plain)

                        Button {
                            editingPreset = p
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(Theme.muted)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Edit \(p.name)")
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Theme.card)
                    .overlay(Capsule().stroke(Theme.line))
                    .clipShape(Capsule())
                }
                Button("+ Save preset") { saveCurrentPreset() }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(Theme.card2)
                    .foregroundColor(Theme.muted)
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
            }
        }
    }

    private func applyPreset(_ p: HiitPreset) {
        mode = p.mode
        hrGoalMode = p.hrGoalMode
        workSec = p.workSec
        restSec = p.restSec
        rounds = p.rounds
        prepSec = p.prepSec
        totalDurationMin = max(2, p.totalDurationSec / 60)
        highBpm = p.highBpm
        lowBpm = p.lowBpm
        persistLastUsedSettings()
    }

    private var concentricDial: some View {
        let bpm = whoop.liveHrBpm ?? 0

        if mode == .hrThreshold {
            let outerProg: Double = {
                switch hrGoalMode {
                case .fixedRounds:
                    return Double(engine?.currentRound ?? 1) / Double(max(1, rounds))
                case .totalDuration:
                    guard let eng = engine else { return 0.2 }
                    return min(1.0, max(0.05, Double(nowSec - eng.sessionStartedSec) / Double(max(60, eng.preset.totalDurationSec))))
                case .openUnlimited:
                    return 0.85
                }
            }()
            let phase = engine?.phase ?? .workOrPushUpper
            let innerProg = bpm > 0 ? Double(bpm) / Double(max(1, highBpm)) : 0.75
            let elapsedPhase = engine.map { max(0, Int(nowSec - $0.phaseStartedSec)) } ?? 0
            let swTxt = String(format: "%02d:%02d", elapsedPhase / 60, elapsedPhase % 60)
            let mainTxt = bpm > 0 ? "\(bpm) bpm" : swTxt
            let subTxt: String = {
                if engine?.phase == .completed { return "COMPLETED ✓" }
                let targetTxt = phase == .workOrPushUpper ? "push ≥\(highBpm)" : "rec ≤\(lowBpm)"
                return engine != nil ? "\(swTxt) · \(targetTxt)" : "\(targetTxt) bpm"
            }()
            return VStack(spacing: 8) {
                ConcentricHoopView(
                    outerProgress: outerProg,
                    innerProgress: innerProg,
                    mainLabel: mainTxt,
                    subLabel: subTxt,
                    innerColor: phase == .workOrPushUpper ? Theme.amber : Theme.green
                )
                Text("WHOOP strap vibrates when HR crosses ≥\(highBpm) or drops ≤\(lowBpm) bpm (10s hysteresis · zero phone vibration).")
                    .font(.system(size: 11.5)).foregroundColor(Theme.muted).multilineTextAlignment(.center)
            }
        } else {
            let outerProg = Double(engine?.currentRound ?? 1) / Double(max(1, rounds))
            let phase = engine?.phase ?? .workOrPushUpper
            let targetDur: Int = {
                if mode == .hold { return phase == .prep ? (engine?.preset.prepSec ?? prepSec) : (engine?.preset.workSec ?? workSec) }
                return phase == .workOrPushUpper ? (engine?.preset.workSec ?? workSec) : (engine?.preset.restSec ?? restSec)
            }()
            let elapsed = engine.map { max(0, Int(nowSec - $0.phaseStartedSec)) } ?? 0
            let rem = engine?.phase == .completed ? 0 : max(0, targetDur - elapsed)
            let innerProg = Double(rem) / Double(max(1, targetDur))
            let mainTxt = engine?.phase == .completed ? "DONE" : String(format: "%02d:%02d", rem / 60, rem % 60)
            let subTxt: String = {
                if engine?.phase == .completed { return "COMPLETED ✓" }
                if mode == .hold { return engine == nil || phase == .prep ? "GET READY" : "HOLD · \(bpm > 0 ? "\(bpm) bpm" : "steady")" }
                return phase == .workOrPushUpper ? "WORK · \(bpm > 0 ? "\(bpm) bpm" : "go")" : "REST · \(bpm > 0 ? "\(bpm) bpm" : "recover")"
            }()
            return VStack(spacing: 8) {
                ConcentricHoopView(
                    outerProgress: outerProg,
                    innerProgress: innerProg,
                    mainLabel: mainTxt,
                    subLabel: subTxt,
                    innerColor: phase == .workOrPushUpper ? Theme.green : Theme.amber
                )
                Text(mode == .hold ? "WHOOP wrist strap vibrates when the countdown starts, when each hold begins and when it ends (zero phone vibration)."
                                    : "WHOOP wrist strap vibrates at start and every work/rest transition (zero phone vibration).")
                    .font(.system(size: 11.5)).foregroundColor(Theme.muted).multilineTextAlignment(.center)
            }
        }
    }

    private var parameterSteppers: some View {
        VStack(spacing: 10) {
            if mode == .hrThreshold {
                HStack(spacing: 10) {
                    editableNumberCard(
                        title: "Upper Push",
                        value: Binding(
                            get: { highBpm },
                            set: { highBpm = min(225, max(lowBpm + 5, $0)); persistLastUsedSettings() }
                        ),
                        unit: "bpm",
                        step: 2
                    )
                    editableNumberCard(
                        title: "Recover To",
                        value: Binding(
                            get: { lowBpm },
                            set: { lowBpm = max(50, min(highBpm - 5, $0)); persistLastUsedSettings() }
                        ),
                        unit: "bpm",
                        step: 2
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel("HR-Threshold Goal Mode")
                    HStack(spacing: 4) {
                        ForEach(HiitHrGoalMode.allCases, id: \.rawValue) { gm in
                            let on = (hrGoalMode == gm)
                            Button(gm.shortTitle) {
                                hrGoalMode = gm
                                engine = nil
                                persistLastUsedSettings()
                            }
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(on ? Theme.onGreen : Theme.muted)
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .background(on ? Theme.green : Theme.card)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("hiit-hr-goal-\(gm.rawValue)")
                        }
                    }
                    .padding(3)
                    .background(Theme.card2)
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(Theme.line))
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                }

                switch hrGoalMode {
                case .fixedRounds:
                    editableNumberCard(
                        title: "Rounds",
                        value: Binding(
                            get: { rounds },
                            set: { rounds = min(50, max(1, $0)); persistLastUsedSettings() }
                        ),
                        unit: "rounds",
                        step: 1
                    )
                case .totalDuration:
                    editableNumberCard(
                        title: "Total Session Duration",
                        value: Binding(
                            get: { totalDurationMin },
                            set: { totalDurationMin = min(180, max(1, $0)); persistLastUsedSettings() }
                        ),
                        unit: "min",
                        step: 2
                    )
                case .openUnlimited:
                    HStack {
                        Image(systemName: "infinity.circle.fill")
                            .foregroundColor(Theme.green)
                        Text("Open rounds — push ≥\(highBpm) / recover ≤\(lowBpm) bpm continuously until you tap End.")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.muted)
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.card2)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .accessibilityIdentifier("hiit-hr-open-banner")
                }
            } else if mode == .hold {
                HStack(spacing: 10) {
                    editableNumberCard(
                        title: "Get ready",
                        value: Binding(get: { prepSec }, set: { prepSec = min(300, max(5, $0)); persistLastUsedSettings() }),
                        unit: "s",
                        step: 5
                    )
                    editableNumberCard(
                        title: "Hold",
                        value: Binding(get: { workSec }, set: { workSec = min(3600, max(5, $0)); persistLastUsedSettings() }),
                        unit: "s",
                        step: 5
                    )
                }
                editableNumberCard(
                    title: "Sides / sets",
                    value: Binding(get: { rounds }, set: { rounds = min(50, max(1, $0)); persistLastUsedSettings() }),
                    unit: "sets",
                    step: 1
                )
            } else {
                HStack(spacing: 10) {
                    editableNumberCard(
                        title: "Work (tap # to type)",
                        value: Binding(
                            get: { workSec },
                            set: { workSec = min(3600, max(5, $0)); persistLastUsedSettings() }
                        ),
                        unit: "s",
                        step: 5
                    )
                    editableNumberCard(
                        title: "Rest (tap # to type)",
                        value: Binding(
                            get: { restSec },
                            set: { restSec = min(3600, max(5, $0)); persistLastUsedSettings() }
                        ),
                        unit: "s",
                        step: 5
                    )
                }
                editableNumberCard(
                    title: "Rounds (tap # to type)",
                    value: Binding(
                        get: { rounds },
                        set: { rounds = min(50, max(1, $0)); persistLastUsedSettings() }
                    ),
                    unit: "rounds",
                    step: 1
                )
            }
        }
    }

    private func editableNumberCard(title: String, value: Binding<Int>, unit: String, step: Int) -> some View {
        HiitNumericFieldCard(title: title, value: value, unit: unit, step: step)
    }

    private func loadPresetsAndLastUsed() {
        var loaded = (try? services.appDefaults.hiitPresets()) ?? []
        if loaded.isEmpty {
            let defaults: [HiitPreset] = [
                HiitPreset(id: "norwegian-4x4", name: "Norwegian 4×4", mode: .time, workSec: 240, restSec: 180, rounds: 4, highBpm: 168, lowBpm: 128, position: 1),
                HiitPreset(id: "vo2-hr", name: "Peak 168 / Rec 128", mode: .hrThreshold, hrGoalMode: .fixedRounds, workSec: 60, restSec: 60, rounds: 4, highBpm: 168, lowBpm: 128, position: 2),
                HiitPreset(id: "vo2-hr-20m", name: "20m HR 168/128", mode: .hrThreshold, hrGoalMode: .totalDuration, rounds: 4, totalDurationSec: 1200, highBpm: 168, lowBpm: 128, position: 3),
                HiitPreset(id: "hold-4x30", name: "Hold 4 × 30s", mode: .hold, workSec: 30, rounds: 4, position: 4, prepSec: 20),
            ]
            for p in defaults { try? services.appDefaults.upsertHiitPreset(p) }
            loaded = defaults
        }
        presets = loaded

        if !didLoadInitial {
            didLoadInitial = true
            if let existing = engine {
                mode = existing.preset.mode
                hrGoalMode = existing.preset.hrGoalMode
                workSec = existing.preset.workSec
                restSec = existing.preset.restSec
                rounds = existing.preset.rounds
                prepSec = existing.preset.prepSec
                totalDurationMin = max(1, existing.preset.totalDurationSec / 60)
                highBpm = existing.preset.highBpm
                lowBpm = existing.preset.lowBpm
            } else if let saved = try? services.appDefaults.lastUsedHiitSettings() {
                mode = saved.mode
                hrGoalMode = saved.hrGoalMode
                workSec = saved.workSec
                restSec = saved.restSec
                rounds = saved.rounds
                prepSec = saved.prepSec
                totalDurationMin = max(1, saved.totalDurationSec / 60)
                highBpm = saved.highBpm
                lowBpm = saved.lowBpm
            }
        }
    }

    private func persistLastUsedSettings() {
        let p = HiitPreset(
            id: "last-used",
            name: "Last Used",
            mode: mode,
            hrGoalMode: hrGoalMode,
            workSec: workSec,
            restSec: restSec,
            rounds: rounds,
            totalDurationSec: totalDurationMin * 60,
            highBpm: highBpm,
            lowBpm: lowBpm,
            prepSec: prepSec
        )
        try? services.appDefaults.saveLastUsedHiitSettings(p)
    }

    private func saveCurrentPreset() {
        let name: String
        if mode == .hrThreshold {
            switch hrGoalMode {
            case .fixedRounds: name = "HR \(highBpm)/\(lowBpm) ×\(rounds)"
            case .totalDuration: name = "HR \(highBpm)/\(lowBpm) · \(totalDurationMin)m"
            case .openUnlimited: name = "HR \(highBpm)/\(lowBpm) ∞"
            }
        } else if mode == .hold {
            name = "Hold \(rounds) × \(workSec)s"
        } else {
            name = "\(workSec)s/\(restSec)s ×\(rounds)"
        }
        let p = HiitPreset(
            id: UUID().uuidString,
            name: name,
            mode: mode,
            hrGoalMode: mode == .hrThreshold ? hrGoalMode : .fixedRounds,
            workSec: workSec,
            restSec: restSec,
            rounds: rounds,
            totalDurationSec: totalDurationMin * 60,
            highBpm: highBpm,
            lowBpm: lowBpm,
            position: presets.count + 1,
            prepSec: prepSec
        )
        try? services.appDefaults.upsertHiitPreset(p)
        presets = (try? services.appDefaults.hiitPresets()) ?? presets
    }

    private func startEngine() {
        persistLastUsedSettings()
        whoop.toggleLiveHeartRate(true)
        let start = Int64(Date().timeIntervalSince1970)
        nowSec = start
        let preset = HiitPreset(
            id: "live",
            name: "Live",
            mode: mode,
            hrGoalMode: mode == .hrThreshold ? hrGoalMode : .fixedRounds,
            workSec: workSec,
            restSec: restSec,
            rounds: rounds,
            totalDurationSec: totalDurationMin * 60,
            highBpm: highBpm,
            lowBpm: lowBpm,
            prepSec: prepSec
        )
        engine = DualModeHiitEngine(preset: preset, profile: whoop.activeBandProfile, startSec: start)
        // Buzz WHOOP wrist strap once on start (never vibrates iPhone)
        _ = whoop.triggerStrapBuzz(pattern: 1, loops: 1)
        hiitSummaryBadge = mode == .hold ? "Hold: get ready" : "HIIT R1/\(rounds)"
    }
}

struct HiitNumericFieldCard: View {
    let title: String
    @Binding var value: Int
    let unit: String
    let step: Int

    @State private var text: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 6) {
            SectionLabel(title)
            HStack(spacing: 6) {
                Button {
                    let next = value - step
                    value = next
                    text = "\(value)"
                } label: {
                    Text("−")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Theme.green)
                        .frame(width: 36, height: 36)
                        .background(Theme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)

                HStack(spacing: 3) {
                    TextField("\(value)", text: $text)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundColor(Theme.text)
                        .focused($focused)
                        .onChange(of: text) { newVal in
                            let digits = newVal.filter(\.isNumber)
                            if let parsed = Int(digits), parsed > 0 {
                                value = parsed
                            }
                        }
                    Text(unit)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.muted)
                }
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(Theme.card.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 8))

                Button {
                    let next = value + step
                    value = next
                    text = "\(value)"
                } label: {
                    Text("+")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Theme.green)
                        .frame(width: 36, height: 36)
                        .background(Theme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(Theme.card2)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .onAppear { text = "\(value)" }
        .onChange(of: value) { newVal in
            if !focused { text = "\(newVal)" }
        }
    }
}

struct HiitPresetEditorSheet: View {
    let preset: HiitPreset
    let onSave: (HiitPreset) -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var mode: HiitTriggerMode
    @State private var hrGoalMode: HiitHrGoalMode
    @State private var workSecText: String
    @State private var restSecText: String
    @State private var roundsText: String
    @State private var prepSecText: String
    @State private var highBpmText: String
    @State private var lowBpmText: String
    @State private var confirmDelete = false

    init(preset: HiitPreset, onSave: @escaping (HiitPreset) -> Void, onDelete: @escaping () -> Void) {
        self.preset = preset
        self.onSave = onSave
        self.onDelete = onDelete
        _name = State(initialValue: preset.name)
        _mode = State(initialValue: preset.mode)
        _hrGoalMode = State(initialValue: preset.hrGoalMode)
        _workSecText = State(initialValue: "\(preset.workSec)")
        _restSecText = State(initialValue: "\(preset.restSec)")
        _roundsText = State(initialValue: "\(preset.rounds)")
        _prepSecText = State(initialValue: "\(preset.prepSec)")
        _highBpmText = State(initialValue: "\(preset.highBpm)")
        _lowBpmText = State(initialValue: "\(preset.lowBpm)")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Preset Name & Mode") {
                    TextField("Preset name", text: $name)
                    Picker("Mode", selection: $mode) {
                        Text("HIIT Time").tag(HiitTriggerMode.time)
                        Text("HIIT HR").tag(HiitTriggerMode.hrThreshold)
                        Text("Timed Hold").tag(HiitTriggerMode.hold)
                    }
                    .pickerStyle(.segmented)
                }

                if mode == .time {
                    Section("Time Intervals (seconds)") {
                        HStack { Text("Work (sec)"); Spacer(); TextField("60", text: $workSecText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                        HStack { Text("Rest (sec)"); Spacer(); TextField("60", text: $restSecText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                        HStack { Text("Rounds"); Spacer(); TextField("4", text: $roundsText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                    }
                } else if mode == .hold {
                    Section("Timed Hold (seconds)") {
                        HStack { Text("Get ready (sec)"); Spacer(); TextField("20", text: $prepSecText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                        HStack { Text("Hold (sec)"); Spacer(); TextField("30", text: $workSecText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                        HStack { Text("Sides / sets"); Spacer(); TextField("4", text: $roundsText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                    }
                } else {
                    Section("Heart Rate Thresholds (BPM)") {
                        HStack { Text("Upper Push BPM"); Spacer(); TextField("168", text: $highBpmText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                        HStack { Text("Recover To BPM"); Spacer(); TextField("128", text: $lowBpmText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                        HStack { Text("Rounds"); Spacer(); TextField("4", text: $roundsText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                    }
                }

                Section {
                    Button("Delete Preset", role: .destructive) {
                        confirmDelete = true
                    }
                }
            }
            .navigationTitle("Edit Activity Preset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let w = max(5, Int(workSecText) ?? preset.workSec)
                        let r = max(5, Int(restSecText) ?? preset.restSec)
                        let rnd = max(1, Int(roundsText) ?? preset.rounds)
                        let lo = max(50, Int(lowBpmText) ?? preset.lowBpm)
                        let hi = max(lo + 5, Int(highBpmText) ?? preset.highBpm)
                        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let updated = HiitPreset(
                            id: preset.id,
                            name: cleanName.isEmpty ? preset.name : cleanName,
                            mode: mode,
                            hrGoalMode: hrGoalMode,
                            workSec: w,
                            restSec: r,
                            rounds: rnd,
                            totalDurationSec: preset.totalDurationSec,
                            highBpm: hi,
                            lowBpm: lo,
                            position: preset.position,
                            prepSec: max(5, Int(prepSecText) ?? preset.prepSec)
                        )
                        onSave(updated)
                        dismiss()
                    }
                }
            }
            .confirmationDialog("Delete \(preset.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    onDelete()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

// MARK: - Post-Workout Session & Late-Stop Trim Sheet

struct WorkoutSessionEditorSheet: View {
    let sessionRecord: WorkoutSessionRecord
    let zones: WhoopTrainingZones
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager
    @Environment(\.dismiss) private var dismiss

    @State private var startDate = Date()
    @State private var endDate = Date()
    @State private var kind: WhoopCardioSessionKind = .lifting
    @State private var sport = "Strength"
    @State private var longExempt = false
    @State private var notes = ""
    @State private var suggestedTrimTs: Int64?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        let st = sessionRecord.strain ?? 0
                        RingView(
                            progress: min(1.0, max(0.05, st / 21.0)),
                            size: 54,
                            lineWidth: 5,
                            label: String(format: "%.1f", st),
                            subLabel: "of 21",
                            color: Theme.gold
                        )
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Session review & trim")
                                .font(.system(size: 16, weight: .bold))
                            Text("Editing start or end recomputes Avg HR, Zones, and Strain in place.")
                                .font(.system(size: 12)).foregroundColor(Theme.muted)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if let trimTs = suggestedTrimTs, Int64(endDate.timeIntervalSince1970) > trimTs + 300 {
                    Section("Idle tail spotted after last logged set") {
                        Button("Trim end time to \(hm(trimTs))") {
                            endDate = Date(timeIntervalSince1970: TimeInterval(trimTs))
                        }
                        .foregroundColor(Theme.green)
                    }
                }

                Section("Timeline × Heart Rate & Exercise Pins (✓)") {
                    let sTs = Int64(startDate.timeIntervalSince1970)
                    let eTs = max(sTs + 60, Int64(endDate.timeIntervalSince1970))
                    let samples = loadHrSamples(from: sTs, to: eTs)
                    let sets = (try? services.logSets.sets(on: sessionRecord.performedOn)) ?? []
                    let pins = WorkoutSessionService.exerciseTimelinePins(sets: sets, hrSamples: samples, startTs: sTs, endTs: eTs)
                    let exSummaries = WorkoutSessionService.correlateExerciseHeartRates(sets: sets, hrSamples: samples, zones: zones)

                    WorkoutTimelineHrChartView(startTs: sTs, endTs: eTs, samples: samples, pins: pins)
                        .accessibilityIdentifier("workout-timeline-hr-chart")

                    if !pins.isEmpty {
                        ForEach(pins.prefix(8)) { pin in
                            HStack {
                                Text("✓ \(pin.exerciseName)")
                                    .font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.green)
                                Text(pin.setSummary)
                                    .font(.system(size: 12)).foregroundColor(Theme.muted)
                                Spacer()
                                Text("\(pin.bpmAtPin) bpm @ \(hm(pin.tsSec))")
                                    .font(.system(size: 12, weight: .bold)).foregroundColor(Theme.gold)
                            }
                        }
                    } else if !exSummaries.isEmpty {
                        ForEach(exSummaries) { ex in
                            HStack {
                                Text("✓ \(ex.exerciseName)").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.green)
                                Spacer()
                                Text("Avg \(ex.avgHr ?? 0) · Peak \(ex.peakHr ?? 0) bpm")
                                    .font(.system(size: 12, weight: .bold)).foregroundColor(Theme.gold)
                            }
                        }
                    }
                }

                Section("Timing & modality (late-stop trim)") {
                    DatePicker("Start time", selection: $startDate)
                    DatePicker("End time", selection: $endDate)
                    HStack(spacing: 8) {
                        Text("Quick trim:")
                            .font(.system(size: 12)).foregroundColor(Theme.muted)
                        ForEach([5, 10, 15], id: \.self) { mins in
                            Button("−\(mins)m") {
                                let candidate = endDate.addingTimeInterval(TimeInterval(-mins * 60))
                                if candidate > startDate.addingTimeInterval(60) {
                                    endDate = candidate
                                }
                            }
                            .buttonStyle(CompactButtonStyle(ghost: true))
                        }
                    }
                    Picker("Kind", selection: $kind) {
                        Text("Lifting").tag(WhoopCardioSessionKind.lifting)
                        Text("Easy Cardio (Z1–2)").tag(WhoopCardioSessionKind.easyCardio)
                        Text("Intervals (Z4–5)").tag(WhoopCardioSessionKind.intervals)
                        Text("Tempo / Threshold").tag(WhoopCardioSessionKind.tempo)
                        Text("Long Endurance (1.5–3h)").tag(WhoopCardioSessionKind.longEndurance)
                    }
                    TextField("Sport label", text: $sport)
                    Toggle("Long run gray-zone exempt (Max HRV mode)", isOn: $longExempt)
                    TextField("Notes (optional)", text: $notes)
                }

                Section {
                    Button("Delete workout session", role: .destructive) {
                        try? services.workoutSessions.deleteSession(id: sessionRecord.id)
                        dismiss()
                    }
                }
            }
            .navigationTitle("Review Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .accessibilityIdentifier("workout-save-session-edits")
                }
            }
            .onAppear {
                startDate = Date(timeIntervalSince1970: TimeInterval(sessionRecord.startTs))
                endDate = Date(timeIntervalSince1970: TimeInterval(sessionRecord.endTs ?? Int64(Date().timeIntervalSince1970)))
                kind = sessionRecord.kind
                sport = sessionRecord.sport
                longExempt = sessionRecord.longEnduranceExempt
                notes = sessionRecord.notes ?? ""
                if let lastSetTs = (try? services.logSets.sets(on: sessionRecord.performedOn))?.compactMap(\.loggedAtTs).max() {
                    suggestedTrimTs = lastSetTs + 120
                }
            }
            .errorAlert($errorMessage)
        }
    }

    private func save() {
        do {
            let sTs = Int64(startDate.timeIntervalSince1970)
            let eTs = Int64(endDate.timeIntervalSince1970)
            let hrSamples = loadHrSamples(from: sTs, to: eTs)
            _ = try services.workoutSessions.updateSession(
                id: sessionRecord.id,
                performedOn: sessionRecord.performedOn,
                kind: kind,
                sport: sport,
                startTs: sTs,
                endTs: eTs,
                longEnduranceExempt: longExempt,
                notes: notes.isEmpty ? nil : notes,
                hrSamples: hrSamples,
                zones: zones,
                rhr: 52.0,
                isFemale: false
            )
            dismiss()
        } catch {
            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }

    private func loadHrSamples(from startTs: Int64, to endTs: Int64) -> [(tsSec: Int64, bpm: Int)] {
        WorkoutHrSamples.load(whoop: whoop, from: startTs, to: endTs)
    }

    private func hm(_ epochSec: Int64) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(epochSec)))
    }
}

/// Custom SwiftUI Timeline × Heart Rate Line Chart with overlaid `✓` Exercise Check-Mark Pins.
struct WorkoutTimelineHrChartView: View {
    let startTs: Int64
    let endTs: Int64
    let samples: [(tsSec: Int64, bpm: Int)]
    let pins: [WorkoutExerciseTimelinePin]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if samples.count >= 2 {
                let bpms = samples.map(\.bpm)
                let loBpm = Double(max(45, (bpms.min() ?? 90) - 8))
                let hiBpm = Double(min(220, (bpms.max() ?? 165) + 8))
                let spanSec = Double(max(60, endTs - startTs))

                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height

                    ZStack(alignment: .topLeading) {
                        // Horizontal reference lines
                        ForEach([0.25, 0.5, 0.75], id: \.self) { frac in
                            Path { p in
                                let y = h * frac
                                p.move(to: CGPoint(x: 0, y: y))
                                p.addLine(to: CGPoint(x: w, y: y))
                            }
                            .stroke(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        }

                        // HR Line Path
                        Path { path in
                            let step = max(1, samples.count / 120)
                            var started = false
                            for idx in stride(from: 0, to: samples.count, by: step) {
                                let pt = samples[idx]
                                let x = min(w, max(0, CGFloat(Double(pt.tsSec - startTs) / spanSec) * w))
                                let yFrac = (Double(pt.bpm) - loBpm) / max(10.0, hiBpm - loBpm)
                                let y = h - CGFloat(min(1.0, max(0.0, yFrac))) * h
                                if !started {
                                    path.move(to: CGPoint(x: x, y: y))
                                    started = true
                                } else {
                                    path.addLine(to: CGPoint(x: x, y: y))
                                }
                            }
                        }
                        .stroke(Theme.green, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))

                        // Overlaid ✓ Exercise Check-Mark Pins
                        ForEach(pins) { pin in
                            let x = min(w - 10, max(10, CGFloat(Double(pin.tsSec - startTs) / spanSec) * w))
                            let yFrac = (Double(pin.bpmAtPin) - loBpm) / max(10.0, hiBpm - loBpm)
                            let y = min(h - 10, max(10, h - CGFloat(min(1.0, max(0.0, yFrac))) * h))

                            ZStack {
                                Circle()
                                    .fill(Theme.gold)
                                    .frame(width: 18, height: 18)
                                Text("✓")
                                    .font(.system(size: 10, weight: .black))
                                    .foregroundColor(Color.black)
                            }
                            .position(x: x, y: y)
                        }
                    }
                }
                .frame(height: 145)
                .padding(.vertical, 4)

                HStack {
                    Text("Min \(bpms.min() ?? 0) bpm").font(.system(size: 11)).foregroundColor(Theme.muted)
                    Spacer()
                    Text("\(pins.count) exercise set pin(s) ✓").font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.gold)
                    Spacer()
                    Text("Peak \(bpms.max() ?? 0) bpm").font(.system(size: 11)).foregroundColor(Theme.muted)
                }
            } else {
                Text("Stream 0x28 live HR or sync 1 Hz strap data across this workout window to plot the HR timeline and overlaid ✓ exercise pins.")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.muted)
                    .padding(.vertical, 4)
            }
        }
    }
}
