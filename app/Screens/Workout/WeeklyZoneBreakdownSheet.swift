import FitnessCore
import SwiftUI

enum WeeklyZoneFocus: String, Identifiable {
    case zone2, zone4And5
    var id: String { rawValue }
    var title: String { self == .zone2 ? "Zone 2" : "Zone 4–5" }
    var target: Int { self == .zone2 ? 150 : 50 }
}

/// Every workout (and stretch of time outside workouts) that adds up to a weekly zone card, with minutes in the zone.
struct WeeklyZoneBreakdownSheet: View {
    let focus: WeeklyZoneFocus
    let zones: WhoopTrainingZones
    let today: ISODate

    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [WeeklyZoneContribution] = []
    @State private var windowLabel = ""

    private var total: Int { rows.reduce(0) { $0 + $1.minutes } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(total) of \(focus.target) min · \(windowLabel)")
                        .font(.system(size: 15, weight: .bold)).foregroundColor(Theme.text)
                        .accessibilityIdentifier("zone-breakdown-total")
                    if rows.isEmpty {
                        Text("No time in \(focus.title) yet this week.").font(.system(size: 13)).foregroundColor(Theme.muted)
                    }
                    ForEach(rows) { row in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Format.longDate(row.date)).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.muted)
                                Text(row.name).font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.text)
                                if let avg = row.avgHr, let peak = row.peakHr {
                                    Text("Avg \(avg) · Peak \(peak) bpm").font(.system(size: 12)).foregroundColor(Theme.muted)
                                }
                            }
                            Spacer()
                            Text("\(row.minutes) min").font(.system(size: 15, weight: .bold)).foregroundColor(Theme.green)
                        }
                        .card(padding: 12)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("zone-breakdown-row-\(row.id)")
                    }
                    Text("A live workout still running is added once you finish it.").font(.system(size: 11)).foregroundColor(Theme.muted)
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("\(focus.title) this week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task { load() }
    }

    private func load() {
        let window = ((try? services.appDefaults.load()) ?? AppDefaultsSnapshot()).weeklyWindow
        guard let result = try? WhoopDetailPresenters.weeklyZoneBreakdown(whoopDb: whoop.db, fitnessDb: services.db, endingOn: today,
                                                                          zones: zones, window: window) else { return }
        rows = focus == .zone2 ? result.zone2 : result.zone4And5
        windowLabel = result.windowLabel
    }
}
