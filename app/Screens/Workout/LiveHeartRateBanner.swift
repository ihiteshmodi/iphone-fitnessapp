import FitnessCore
import SwiftUI

/// One slim banner above the tab content with the live heart rate, zone and elapsed time of the active workout.
/// It reads the single shared band connection and shows only on the tabs chosen in Profiles & Defaults.
struct LiveHeartRateBanner: View {
    let tabIndex: Int
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager

    @State private var activeSession: WorkoutSessionRecord?
    @State private var settings = HrBannerSettings()

    var body: some View {
        // A stack stays in the tree when it is empty, so the reload below still runs while no banner shows;
        // modifiers on an empty Group have nothing to attach to and never fire.
        VStack(spacing: 0) {
            if let active = activeSession, settings.shouldShow(workoutActive: true, tabIndex: tabIndex) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    banner(active: active, now: context.date)
                }
            }
        }
        .task(id: "\(session.revision)-\(tabIndex)") { reload() }
    }

    private func banner(active: WorkoutSessionRecord, now: Date) -> some View {
        let zones = whoop.cachedDashboardSnapshot(for: active.performedOn, fitnessRevision: session.revision)?.zones
            ?? WhoopTrainingZones(source: "tanaka", boundsBpm: [100, 120, 140, 160, 175], maxHrBpm: 190)
        let hero = LiveWorkoutHeroPresentation.build(
            bpm: whoop.liveHrBpm,
            zones: zones,
            elapsedSec: max(0, Int(now.timeIntervalSince1970) - Int(active.startTs)),
            weeklyZone2DoneMin: 0,
            weeklyZone45DoneMin: 0
        )
        let accent = color(hero.themeRole)
        return HStack(spacing: 10) {
            Image(systemName: "heart.fill").foregroundColor(accent)
            Text(hero.bpmText)
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundColor(Theme.text)
                .accessibilityIdentifier("hr-banner-bpm")
            Text("BPM").font(.system(size: 11, weight: .bold)).foregroundColor(accent)
            Text(hero.zoneBannerText)
                .font(.system(size: 11.5, weight: .heavy))
                .foregroundColor(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            Text("⏱ \(hero.elapsedText)")
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundColor(Theme.text)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(accent.opacity(0.18))
        .overlay(Rectangle().fill(accent.opacity(0.6)).frame(height: 1), alignment: .bottom)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hr-banner")
    }

    private func color(_ role: LiveWorkoutZoneThemeRole) -> Color {
        switch role {
        case .neutralGrey: return Theme.muted
        case .blue: return Color(hex: 0x4DA3FF)
        case .emeraldGreen: return Theme.green
        case .amber: return Theme.amber
        case .orange: return Color(hex: 0xFF8A3D)
        case .crimson: return Theme.red
        }
    }

    private func reload() {
        let today = services.clock.today()
        activeSession = ((try? services.workoutSessions.sessions(on: today)) ?? []).first { $0.endTs == nil }
        settings = (try? services.appDefaults.load().hrBanner) ?? HrBannerSettings()
    }
}
