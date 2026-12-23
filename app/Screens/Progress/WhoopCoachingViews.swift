import FitnessCore
import SwiftUI

/// 5-Mode WHOOP Coaching Ring Hub on ProgressTabView + CTL/ATL TrendChart + Layer 1 Principles & Limiter drill-down.
struct WhoopCoachingSection: View {
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager
    @State private var snapshot: WhoopDashboardSnapshot?
    @State private var previewMode: WhoopCoachingMode?
    @State private var blockDaysElapsed: Int = 0
    @State private var showSeasonalPrompt = false
    @State private var dismissedCycleRules: Set<String> = []

    private var isDeloadModeOn: Bool { (try? services.settings.load().deload.enabled) ?? false }

    private func displayedEvaluation(_ snap: WhoopDashboardSnapshot) -> WhoopCoachingEvaluation {
        let target = previewMode ?? snap.coaching.evaluation.activeMode
        return snap.coaching.evaluationsByMode[target] ?? snap.coaching.evaluation
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let snap = snapshot {
                let activeMode = snap.coaching.evaluation.activeMode
                let shownMode = previewMode ?? activeMode
                let shownEval = displayedEvaluation(snap)

                HStack {
                    SectionLabel("WHOOP Coaching · 5-Mode Block")
                    Spacer()
                    Button("90d Check") { showSeasonalPrompt.toggle() }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Theme.muted)
                        .accessibilityIdentifier("coaching-seasonal-check-button")
                    NavigationLink {
                        WhoopPrinciplesAndLimiterView()
                    } label: {
                        Text("Principles & Max HR ›")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.green)
                    }
                    .accessibilityIdentifier("progress-open-principles")
                }

                if (blockDaysElapsed >= 90 && !dismissedCycleRules.contains("coaching_seasonal_90d")) || showSeasonalPrompt {
                    seasonalReviewBanner(activeMode, cycleKey: snap.coaching.weeklyCycleKey)
                }

                if shownEval.deloadRecommended && !isDeloadModeOn && !dismissedCycleRules.contains("whoop_deload_banner") {
                    coachingDeloadBanner(shownEval, cycleKey: snap.coaching.weeklyCycleKey)
                }

                modeBar(active: activeMode, viewing: shownMode)
                heroModeCard(snap, activeMode: activeMode, eval: shownEval)
                if shownMode == .custom {
                    CustomModeSetupView { customSaved() }
                }
                twinCoachingRings(snap)
                modeRulesChecklistCard(snap, activeMode: activeMode, eval: shownEval)

                if snap.coaching.ctlSeries.count >= 2 {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            SectionLabel("CTL (42d fitness) vs ATL (7d fatigue) load")
                            Spacer()
                            Text("Drag to scrub")
                                .font(.system(size: 10.5))
                                .foregroundColor(Theme.muted)
                        }
                        let pts: [ChartPoint] = snap.coaching.ctlSeries.flatMap { p in
                            [
                                ChartPoint(label: p.label, value: p.ctl, series: "CTL"),
                                ChartPoint(label: p.label, value: p.atl, series: "ATL"),
                            ]
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            TrendChart(
                                points: pts,
                                height: 128,
                                seriesColors: ["CTL": Theme.green, "ATL": Theme.greenSoft]
                            )
                            let firstLbl = snap.coaching.ctlSeries.first?.label ?? ""
                            let lastLbl = snap.coaching.ctlSeries.last?.label ?? ""
                            Text("Live from WHOOP daily Strain (\(snap.coaching.ctlSeries.count)d: \(firstLbl) → \(lastLbl)) · TSB = CTL − ATL")
                                .font(.system(size: 10.5))
                                .foregroundColor(Theme.muted)
                                .accessibilityIdentifier("coaching-ctl-provenance-label")
                        }
                        .card(padding: 12)
                    }
                }
            }
        }
        .task(id: "\(session.revision)-\(whoop.autoDerivationRevision)") {
            await reloadAsync()
        }
    }

    private func reloadAsync() async {
        let today = services.clock.today()
        if let def = try? services.appDefaults.load(),
           let actStr = def.coachingModeActivatedOn,
           let actIso = ISODate(actStr) {
            blockDaysElapsed = max(0, today.days(since: actIso))
        } else {
            blockDaysElapsed = 0
        }
        if let hit = whoop.cachedDashboardSnapshot(for: today, fitnessRevision: session.revision) {
            snapshot = hit
            dismissedCycleRules = (try? CycleScopedBannerDismissalStore(services.db).dismissedRuleIDs(forCycleKey: hit.coaching.weeklyCycleKey)) ?? []
            return
        }
        let built = await whoop.loadDashboardSnapshot(for: today, fitnessDb: services.db, fitnessRevision: session.revision)
        snapshot = built
        if let built {
            dismissedCycleRules = (try? CycleScopedBannerDismissalStore(services.db).dismissedRuleIDs(forCycleKey: built.coaching.weeklyCycleKey)) ?? []
        }
    }

    private func customSaved() {
        whoop.invalidateDashboardCache()
        session.didChange()
    }

    private func activateMode(_ mode: WhoopCoachingMode) {
        if var def = try? services.appDefaults.load() {
            def.whoopCoachingMode = mode
            def.coachingModeActivatedOn = services.clock.today().string
            try? services.appDefaults.save(def)
            previewMode = nil
            whoop.invalidateDashboardCache()
            session.didChange()
            Task { await reloadAsync() }
        }
    }

    private func dismissBannerForCycle(ruleID: String, cycleKey: String) {
        let nowSec = services.clock.nowEpochSec() ?? Int64(Date().timeIntervalSince1970)
        try? CycleScopedBannerDismissalStore(services.db).dismiss(ruleID: ruleID, cycleKey: cycleKey, dismissedAt: nowSec)
        dismissedCycleRules.insert(ruleID)
    }

    private func coachingDeloadBanner(_ ev: WhoopCoachingEvaluation, cycleKey: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                SectionLabel("Deload recommended · \(cycleKey)")
                Spacer()
                Pill(text: "This week", tone: .amber)
            }
            Text("3+ consecutive Red recovery scores, or you reached your scheduled deload week. Nothing changes until you turn Deload Mode on; Not now hides this for this week (\(cycleKey)).")
                .font(.system(size: 12)).foregroundColor(Theme.muted)
            HStack {
                Button("Turn on deload") {
                    try? services.settings.setDeloadEnabled(true)
                    session.didChange()
                }
                .buttonStyle(CompactButtonStyle())
                .accessibilityIdentifier("coaching-turn-on-deload-button")

                Button("Not now") {
                    dismissBannerForCycle(ruleID: "whoop_deload_banner", cycleKey: cycleKey)
                }
                .buttonStyle(CompactButtonStyle(ghost: true))
                .accessibilityIdentifier("coaching-dismiss-deload-week-button")
            }
        }
        .card(padding: 12, highlighted: true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coaching-deload-cycle-banner")
    }

    private func seasonalReviewBanner(_ mode: WhoopCoachingMode, cycleKey: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                SectionLabel("90-Day Seasonal Focus Review")
                Spacer()
                Pill(text: "Day \(max(90, blockDaysElapsed))", tone: .gold)
            }
            Text("You have completed a seasonal training block on \(mode.title). Keep this focus for another 90 days or preview and activate another mode below.")
                .font(.system(size: 12)).foregroundColor(Theme.muted)
            HStack {
                Button("Keep Focus for Next 90d") {
                    if var def = try? services.appDefaults.load() {
                        def.coachingModeActivatedOn = services.clock.today().string
                        try? services.appDefaults.save(def)
                        showSeasonalPrompt = false
                        whoop.invalidateDashboardCache()
                        Task { await reloadAsync() }
                    }
                }
                .buttonStyle(CompactButtonStyle())
                Button("Not now") {
                    showSeasonalPrompt = false
                    dismissBannerForCycle(ruleID: "coaching_seasonal_90d", cycleKey: cycleKey)
                }
                .buttonStyle(CompactButtonStyle(ghost: true))
                .accessibilityIdentifier("coaching-dismiss-seasonal-week-button")
            }
        }
        .card(padding: 12, highlighted: true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coaching-seasonal-review-banner")
    }

    private func modeRulesChecklistCard(_ snap: WhoopDashboardSnapshot, activeMode: WhoopCoachingMode, eval ev: WhoopCoachingEvaluation) -> some View {
        let isPreview = (ev.activeMode != activeMode)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                SectionLabel(isPreview ? "Previewing \(ev.activeMode.title) Rules" : "Active Mode Rules & Guardrails")
                Spacer()
                Pill(text: isPreview ? "Preview" : "Active ✓", tone: isPreview ? .amber : .green)
            }
            switch ev.activeMode {
            case .generalHealth:
                slotLine(ev.firstSlotLabel, minutes: ev.firstSlotMinutes, slot: ev.slots.first, met: ev.firstSlotMet, snap: snap)
                checkLines(CustomSafetySwitch.Group.generalHealth.switches, snap, ev)
            case .maximizingVo2Max:
                checkLines(CustomSafetySwitch.Group.vo2Max.switches, snap, ev)
            case .maximizingHrv:
                checkLines(CustomSafetySwitch.Group.maxHrv.switches, snap, ev)
            case .reducingRhr:
                checkLines(CustomSafetySwitch.Group.reduceRhr.switches, snap, ev)
            case .custom:
                slotLine(ev.firstSlotLabel, minutes: ev.firstSlotMinutes, slot: ev.slots.first, met: ev.firstSlotMet, snap: snap)
                slotLine(ev.secondSlotLabel, minutes: ev.secondSlotMinutes, slot: ev.slots.second, met: ev.secondSlotMet, snap: snap)
                checkLines(CustomSafetySwitch.allCases.filter(ev.customChecks.contains), snap, ev)
            }

            ForEach(ev.coachingNotes, id: \.self) { note in
                Text("• \(note)")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.amber)
                    .padding(.top, 2)
            }
        }
        .card(padding: 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coaching-rules-checklist-card")
    }

    private func slotLine(_ label: String, minutes: Int, slot: ZoneSlot, met: Bool, snap: WhoopDashboardSnapshot) -> some View {
        ruleLine(label, value: "\(minutes)/\(slot.weeklyTargetMinutes)m (\(snap.coaching.weeklyZoneWindowLabel))", ok: met)
    }

    private func checkLines(_ checks: [CustomSafetySwitch], _ snap: WhoopDashboardSnapshot, _ ev: WhoopCoachingEvaluation) -> some View {
        ForEach(checks, id: \.self) { checkLine($0, snap, ev) }
    }

    /// One safety check's line, the same in its built-in mode and in Custom.
    @ViewBuilder
    private func checkLine(_ check: CustomSafetySwitch, _ snap: WhoopDashboardSnapshot, _ ev: WhoopCoachingEvaluation) -> some View {
        switch check {
        case .grayZone:
            ruleLine("Gray-zone drift (>\(ev.grayZoneCeilingBpm) bpm)", value: "\(ev.grayZoneSessionCount) session(s)", ok: ev.grayZoneSessionCount == 0)
        case .splitAndCap:
            ruleLine("Split & +5% weekly cap", value: "80/20 · \(ev.weeklyProgressionExceeded ? ">+5% warn" : "≤+5% ✓")", ok: !ev.weeklyProgressionExceeded)
        case .loadSpacing:
            ruleLine("Order & 1:2 load spacing", value: spacingText(ev), status: ev.loadSpacingStatus)
        case .intervalLegs:
            ruleLine("Intervals away from heavy leg days", value: intervalLegText(ev), status: ev.intervalLegStatus)
        case .redRecovery:
            ruleLine("Red Recovery Override", value: ev.keepNormalStrainOverride ? "1 Red + sleep/meal → Normal targets" : (ev.deloadRecommended ? "Deload recommended (3+ Red / 4–6wk)" : "Standby (<3 Red)"), ok: !ev.deloadRecommended)
        case .highIntensity:
            ruleLine(">85% HRmax (3×/wk)", value: "\(ev.secondSlotMinutes)/\(ev.slots.second.weeklyTargetMinutes)m (\(snap.coaching.weeklyZoneWindowLabel))", ok: ev.vo2WeeklyHighIntensityMet)
        case .aerobicCeiling:
            ruleLine("Aerobic ceiling", value: ev.weeklyCardioCeilingExceeded ? ">7.0 h/wk exceeded" : "≤7.0 h/wk respected ✓", ok: !ev.weeklyCardioCeilingExceeded)
        case .limiterSplit:
            let sp = ev.intensitySplitTarget
            ruleLine("10K (<180−age) limiter split", value: "\(sp.easyPct)% Z2 / \(sp.moderateOrAnaerobicPct)% Threshold / \(sp.hardOrSprintPct)% VO2", ok: true)
        case .longRunExempt:
            ruleLine("Weekly 1.5–3h Z3–5 long run", value: "1.5×→2×→3× ramp (gray-zone exempt)", ok: true)
        case .hrvRebound:
            ruleLine("4-day HRV rebound stage", value: ev.reboundStage.rawValue.replacingOccurrences(of: "_", with: " "), ok: ev.reboundStage != .day2TooEasyFlatStress)
        case .restFlush:
            ruleLine("Plasma volume guard", value: ev.plasmaVolumeDropWarning ? ">2 rest days — add flush" : "≤2 cardio-rest days ✓", ok: !ev.plasmaVolumeDropWarning)
        case .stepScaled:
            let stepMin = ev.stepAdjustedEasyCardioMin ?? 25
            ruleLine("Step-scaled 110–130 bpm", value: "\(snap.steps) steps → \(stepMin)m\(ev.secondaryEasyDayBonusMin > 0 ? " (+\(ev.secondaryEasyDayBonusMin)m 2nd day)" : "")", ok: true)
        case .caffeine:
            ruleLine("Caffeine ≤100mg before 12:00", value: ev.strictCaffeineViolation ? "Late/excess flagged" : "Compliant ✓", ok: !ev.strictCaffeineViolation)
        case .threeWeekCycle:
            ruleLine("3-Week Microcycle", value: String(format: "%.2f× volume (Wk3 = 0.5× deload)", ev.microcycleVolumeMultiplier), ok: true)
        }
    }

    private func spacingBadgeText(_ ev: WhoopCoachingEvaluation) -> String {
        switch ev.loadSpacingStatus {
        case .notEnoughData: return "1:2 spacing: not enough data"
        case .warning: return ev.spacingViolation ? "Back-to-back hard" : "Lift/cardio gap <3h"
        case .ok: return "1:2 spacing ✓"
        }
    }

    private func spacingBadgeColor(_ ev: WhoopCoachingEvaluation) -> Color {
        switch ev.loadSpacingStatus {
        case .notEnoughData: return Theme.muted
        case .warning: return Theme.amber
        case .ok: return Theme.green
        }
    }

    private func spacingText(_ ev: WhoopCoachingEvaluation) -> String {
        switch ev.loadSpacingStatus {
        case .notEnoughData: return "Not enough data"
        case .warning: return ev.spacingViolation ? "Back-to-back hard days" : "<3h lift/cardio gap"
        case .ok: return "Lift 1st / ≥3–6h gap · 1:2 ✓"
        }
    }

    private func intervalLegText(_ ev: WhoopCoachingEvaluation) -> String {
        switch ev.intervalLegStatus {
        case .notEnoughData: return "Not enough data"
        case .warning: return "Within 24h of a heavy leg day"
        case .ok: return "Clear of heavy leg days ✓"
        }
    }

    private func ruleLine(_ label: String, value: String, status: WhoopRuleStatus) -> some View {
        ruleLine(label, value: value, ok: status == .ok, muted: status == .notEnoughData)
    }

    private func ruleLine(_ label: String, value: String, ok: Bool, muted: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(.system(size: 12, weight: .medium)).foregroundColor(Theme.muted)
            Spacer(minLength: 6)
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(muted ? Theme.muted : (ok ? Theme.green : Theme.amber))
                .multilineTextAlignment(.trailing)
        }
    }

    private func modeBar(active: WhoopCoachingMode, viewing: WhoopCoachingMode) -> some View {
        let items: [(String, WhoopCoachingMode)] = [
            ("Health", .generalHealth),
            ("VO2 Max", .maximizingVo2Max),
            ("Max HRV", .maximizingHrv),
            ("Reduce RHR", .reducingRhr),
            ("Custom", .custom),
        ]
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                ForEach(items, id: \.1.rawValue) { label, mode in
                    let isViewing = (viewing == mode)
                    let isActive = (active == mode)
                    let displayLabel = isActive ? "\(label) ✓" : label
                    Button(displayLabel) {
                        previewMode = (mode == active) ? nil : mode
                    }
                    .font(.system(size: 11.5, weight: isViewing ? .bold : .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundColor(isViewing ? Theme.onGreen : (isActive ? Theme.green : Theme.muted))
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(isViewing ? Theme.green : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9)
                            .stroke(isActive && !isViewing ? Theme.green.opacity(0.6) : Color.clear, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("coaching-mode-\(mode.rawValue)")
                }
            }
            .padding(3)
            .background(Theme.card)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
            .clipShape(RoundedRectangle(cornerRadius: 12))

            Text("Tap any mode above to preview its live rules · Active focus has ✓")
                .font(.system(size: 10.5))
                .foregroundColor(Theme.muted)
        }
    }

    private func heroModeCard(_ snap: WhoopDashboardSnapshot, activeMode: WhoopCoachingMode, eval ev: WhoopCoachingEvaluation) -> some View {
        let spec = modePresentation(ev: ev, steps: snap.steps)
        let isPreview = (ev.activeMode != activeMode)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                RingView(
                    progress: spec.progress,
                    size: 84,
                    lineWidth: 8,
                    label: spec.ringLabel,
                    subLabel: spec.ringSub,
                    color: spec.color
                )
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Pill(
                            text: isPreview ? "PREVIEWING" : "ACTIVE FOCUS ✓",
                            tone: isPreview ? .amber : .green
                        )
                        if isPreview {
                            Text("Active: \(activeMode.title)")
                                .font(.system(size: 10.5))
                                .foregroundColor(Theme.muted)
                        }
                    }
                    SectionLabel(spec.kicker)
                    Text(spec.title)
                        .font(.system(size: 16.5, weight: .bold))
                        .foregroundColor(Theme.text)
                        .lineLimit(2)
                    Text(spec.subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            if isPreview {
                HStack(spacing: 8) {
                    Button("Set \(ev.activeMode.title) as Active Focus") {
                        activateMode(ev.activeMode)
                    }
                    .buttonStyle(CompactButtonStyle())
                    .accessibilityIdentifier("coaching-activate-previewed-mode")

                    Button("Back to Active") {
                        previewMode = nil
                    }
                    .buttonStyle(CompactButtonStyle(ghost: true))
                    .accessibilityIdentifier("coaching-cancel-preview-button")
                }
            }
        }
        .card(padding: 14, highlighted: isPreview)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coaching-hero-card")
    }

    private func twinCoachingRings(_ snap: WhoopDashboardSnapshot) -> some View {
        let liftHrs = snap.coaching.weeklyLiftingHours
        let liftFrac = min(1.0, max(0.05, liftHrs / 3.0))
        let tsb = snap.coaching.ctlAtlTsb?.tsb ?? 0.0
        let ctl = snap.coaching.ctlAtlTsb?.ctl ?? 0.0
        let atl = snap.coaching.ctlAtlTsb?.atl ?? 0.0

        return HStack(spacing: 10) {
            HStack(spacing: 10) {
                RingView(progress: liftFrac, size: 46, lineWidth: 5, label: "\(Format.number(liftHrs, maxDecimals: 1))h", color: liftHrs >= 3.0 ? Theme.green : Theme.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lifting Goal").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                    Text("\(Format.number(liftHrs, maxDecimals: 1)) → 3.0 h/wk").font(.system(size: 11)).foregroundColor(Theme.muted)
                    Text(liftHrs >= 3.0 ? "Benchmark met" : "Build toward 3h")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(liftHrs >= 3.0 ? Theme.green : Theme.amber)
                }
                Spacer(minLength: 0)
            }
            .card(padding: 11)

            HStack(spacing: 10) {
                RingView(progress: 0.75, size: 46, lineWidth: 5, label: String(format: "%+.0f", tsb), color: tsb >= -10 ? Theme.greenSoft : Theme.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Load (TSB)").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                    Text("CTL \(Int(ctl.rounded())) · ATL \(Int(atl.rounded()))").font(.system(size: 11)).foregroundColor(Theme.muted)
                    if snap.coaching.evaluation.activeMode != .custom || snap.coaching.evaluation.customChecks.contains(.loadSpacing) {
                        Text(spacingBadgeText(snap.coaching.evaluation))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(spacingBadgeColor(snap.coaching.evaluation))
                    }
                }
                Spacer(minLength: 0)
            }
            .card(padding: 11)
        }
    }

    private struct ModeSpec {
        let progress: Double
        let ringLabel: String
        let ringSub: String
        let color: Color
        let kicker: String
        let title: String
        let subtitle: String
    }

    private func modePresentation(ev: WhoopCoachingEvaluation, steps: Int) -> ModeSpec {
        let first = ev.slots.first
        let second = ev.slots.second
        switch ev.activeMode {
        case .generalHealth:
            return ModeSpec(
                progress: min(1.0, max(0.08, Double(ev.firstSlotMinutes) / Double(first.weeklyTargetMinutes))),
                ringLabel: "\(ev.firstSlotMinutes)m",
                ringSub: "/\(first.weeklyTargetMinutes)m \(first.shortTitle)",
                color: Theme.green,
                kicker: "General Health · \(ev.firstSlotLabel)",
                title: ev.firstSlotMet ? "\(first.weeklyTargetMinutes)m+ \(first.title) floor met ✓" : "Build to \(first.weeklyTargetMinutes)m/wk \(first.title)",
                subtitle: "\(ev.grayZoneSessionCount) gray-zone drifts · Target bedtime \(ev.targetBedtimeHm)"
            )
        case .maximizingVo2Max:
            let s = ev.intensitySplitTarget
            return ModeSpec(
                progress: min(1.0, max(0.08, Double(ev.secondSlotMinutes) / Double(second.weeklyTargetMinutes))),
                ringLabel: "\(ev.secondSlotMinutes)m",
                ringSub: "/\(second.weeklyTargetMinutes)m \(second.shortTitle)",
                color: Theme.gold,
                kicker: "Maximizing VO2 Max · \(s.easyPct)/\(s.moderateOrAnaerobicPct)/\(s.hardOrSprintPct)",
                title: ev.vo2WeeklyHighIntensityMet ? "\(second.weeklyTargetMinutes)m/wk >85% HRmax met ✓" : "Aim: \(second.weeklyTargetMinutes)m/wk >85% HRmax",
                subtitle: ev.weeklyCardioCeilingExceeded ? "Above 7h/wk aerobic cap — protect lean mass" : "7.0 h/wk aerobic ceiling respected ✓"
            )
        case .maximizingHrv:
            return ModeSpec(
                progress: 0.75,
                ringLabel: "Z3–5",
                ringSub: "exempt",
                color: Theme.greenSoft,
                kicker: "Maximizing HRV · Gray-Zone Exempt",
                title: "Weekly 1.5–3h Long Run Mode",
                subtitle: ev.plasmaVolumeDropWarning ? ">2 cardio-rest days — add light flush" : "4-day post-endurance HRV rebound tracker active"
            )
        case .custom:
            return ModeSpec(
                progress: min(1.0, max(0.08, Double(ev.firstSlotMinutes) / Double(first.weeklyTargetMinutes))),
                ringLabel: "\(ev.firstSlotMinutes)m",
                ringSub: "/\(first.weeklyTargetMinutes)m \(first.shortTitle)",
                color: Theme.green,
                kicker: "Custom · \(ev.firstSlotLabel)",
                title: ev.firstSlotMet ? "\(first.weeklyTargetMinutes)m \(first.title) target met ✓" : "Build to \(first.weeklyTargetMinutes)m/wk \(first.title)",
                subtitle: "\(second.title): \(ev.secondSlotMinutes)/\(second.weeklyTargetMinutes)m"
            )
        case .reducingRhr:
            let easyMin = ev.stepAdjustedEasyCardioMin ?? 25
            return ModeSpec(
                progress: min(1.0, max(0.15, Double(40 - easyMin + 10) / 50.0)),
                ringLabel: "\(easyMin)m",
                ringSub: "today",
                color: Theme.green,
                kicker: "Reducing RHR · \(String(format: "%.2fx", ev.microcycleVolumeMultiplier)) microcycle",
                title: "\(steps) steps → \(easyMin)m @ 110–130 bpm",
                subtitle: ev.strictCaffeineViolation ? "Caffeine >100mg or past 12:00 flagged" : "\(ev.firstSlotLabel) & noon caffeine ✓"
            )
        }
    }
}

/// Layer 1 Non-Graded Execution Guardrails + Live WHOOP Peak-HR Calibration Test & 10K Limiter screen.
struct WhoopPrinciplesAndLimiterView: View {
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var whoop: WhoopBLEManager
    @State private var maxHr: Int = 190
    @State private var limiter: Vo2LimiterMode = .aerobicPower
    @State private var testStartSec: Int64?
    @State private var testElapsedSec: Int = 0
    @State private var observedPeakBpm: Int = 0
    @State private var recent30dPeakBpm: Int?
    @State private var calibrationBanner: String?

    private let drillTicker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var previewZones: WhoopTrainingZones {
        WhoopReadinessAndStrainEngine.trainingZones(ageYears: 30.0, manualBounds: nil, oneMileMaxHr: maxHr)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel("VO2 Max 1-Mile Max HR & 10K Limiter")
                    HStack {
                        Text("Calibrated Max HR").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                        Spacer()
                        HStack(spacing: 10) {
                            Button("−") { updateMaxHr(max(140, maxHr - 1)) }.foregroundColor(Theme.green)
                            Text("\(maxHr) bpm").font(.system(size: 15, weight: .bold)).foregroundColor(Theme.text)
                            Button("+") { updateMaxHr(min(225, maxHr + 1)) }.foregroundColor(Theme.green)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Theme.card2).clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    let z = previewZones
                    Text("Resulting Zones: Z1 ≥\(z.boundsBpm[0]) · Z2 ≥\(z.boundsBpm[1]) · Z3 ≥\(z.boundsBpm[2]) · Z4 ≥\(z.boundsBpm[3]) · Z5 ≥\(z.boundsBpm[4]) bpm")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.green)

                    Picker("10K Limiter", selection: $limiter) {
                        ForEach(Vo2LimiterMode.allCases, id: \.rawValue) { m in
                            Text(m.title).tag(m)
                        }
                    }
                    .onChange(of: limiter) { newVal in
                        if var snap = try? services.appDefaults.load() {
                            snap.vo2LimiterMode = newVal
                            try? services.appDefaults.save(snap)
                            session.didChange()
                        }
                    }
                }
                .card()

                livePeakHrCalibrationCard

                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel("Layer 1 · Static daily execution principles")
                    ForEach(WhoopCoachingEngine.layer1Principles) { item in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                            Text(item.detail).font(.system(size: 12)).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .card()
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Principles & Max HR")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadInitial)
        .onReceive(drillTicker) { now in
            guard let start = testStartSec else { return }
            testElapsedSec = max(1, Int(Int64(now.timeIntervalSince1970) - start))
            if let bpm = whoop.liveHrBpm, bpm >= 60, bpm <= 225 {
                if bpm > observedPeakBpm {
                    observedPeakBpm = bpm
                }
            }
        }
    }

    private var livePeakHrCalibrationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel("Live WHOOP Peak-HR Calibration Test (0x03)")
                Spacer()
                if testStartSec != nil {
                    Pill(text: String(format: "%02d:%02d", testElapsedSec / 60, testElapsedSec % 60), tone: .green)
                } else {
                    Pill(text: "1-Mile / Hill Sprint", tone: .gold)
                }
            }

            Text("Warm up 10 min, then run an all-out 1-mile time trial or final 60s hill sprint while streaming WHOOP 0x03 HR to capture your true physiological Max HR.")
                .font(.system(size: 11.5))
                .foregroundColor(Theme.muted)

            if testStartSec != nil {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(whoop.liveHrBpm.map { "\($0) bpm" } ?? "Waiting for strap…")
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundColor(Theme.text)
                        Text("Live 0x03 HR")
                            .font(.system(size: 11)).foregroundColor(Theme.muted)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(observedPeakBpm > 0 ? "\(observedPeakBpm) bpm" : "—")
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundColor(Theme.green)
                        Text("Observed Peak HR")
                            .font(.system(size: 11)).foregroundColor(Theme.muted)
                    }
                }
                .padding(10)
                .background(Theme.card2)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                HStack(spacing: 8) {
                    if observedPeakBpm >= 140 {
                        Button("Apply \(observedPeakBpm) bpm as Max HR") {
                            updateMaxHr(observedPeakBpm)
                            stopDrill()
                            calibrationBanner = "Saved \(observedPeakBpm) bpm as your calibrated Max HR ✓"
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("principles-apply-peak-hr")
                    }
                    Button("Stop Test") {
                        stopDrill()
                    }
                    .buttonStyle(PrimaryButtonStyle(ghost: true))
                    .accessibilityIdentifier("principles-stop-maxhr-test")
                }
            } else {
                Button("▶ Start Live WHOOP Peak-HR Test") {
                    observedPeakBpm = whoop.liveHrBpm ?? 0
                    testElapsedSec = 0
                    testStartSec = Int64(Date().timeIntervalSince1970)
                    whoop.toggleLiveHeartRate(true)
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("principles-start-maxhr-test")
            }

            if let p30 = recent30dPeakBpm, p30 >= 145 {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("30-Day WHOOP 1 Hz Peak Observed: \(p30) bpm")
                            .font(.system(size: 12.5, weight: .semibold)).foregroundColor(Theme.text)
                        Text("Highest plausible 1 Hz BPM recorded in your strap history")
                            .font(.system(size: 10.5)).foregroundColor(Theme.muted)
                    }
                    Spacer()
                    Button("Use \(p30) bpm") {
                        updateMaxHr(p30)
                        calibrationBanner = "Applied 30-day observed peak (\(p30) bpm) ✓"
                    }
                    .buttonStyle(CompactButtonStyle(ghost: true))
                    .accessibilityIdentifier("principles-use-30d-peak-button")
                }
                .padding(.top, 4)
            }

            if let calibrationBanner {
                Text(calibrationBanner)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.green)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("principles-maxhr-calibration-card")
    }

    private func loadInitial() {
        if let snap = try? services.appDefaults.load() {
            maxHr = snap.oneMileTrialMaxHr ?? 190
            limiter = snap.vo2LimiterMode
        }
        if let db = whoop.db,
           let maxTs = try? db.query("SELECT MAX(rec_ts) AS mt FROM decoded_onehz").first?.optionalInt64("mt"),
           maxTs > 0 {
            let floorTs = maxTs - 30 * 86_400
            if let peak = try? db.query(
                "SELECT MAX(hr) AS mh FROM decoded_onehz WHERE rec_ts >= ? AND hr BETWEEN 140 AND 220",
                [.int(floorTs)]
            ).first?.optionalInt("mh") {
                recent30dPeakBpm = peak
            }
        }
    }

    private func stopDrill() {
        testStartSec = nil
        whoop.toggleLiveHeartRate(false)
    }

    private func updateMaxHr(_ newHr: Int) {
        maxHr = newHr
        if var snap = try? services.appDefaults.load() {
            snap.oneMileTrialMaxHr = newHr
            try? services.appDefaults.save(snap)
            session.didChange()
        }
    }
}
