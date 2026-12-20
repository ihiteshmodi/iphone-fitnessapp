import FitnessCore
import SwiftUI

/// Every workout (and stretch of time outside workouts) that adds up to a weekly zone card, with minutes in the zone.
struct WeeklyZoneBreakdownSheet: View {
    let focus: WeeklyZoneFocus
    let zones: WhoopTrainingZones
    let today: ISODate

    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager
    @Environment(\.dismiss) private var dismiss
    @State private var range: ZoneDateRange
    @State private var rows: [WeeklyZoneContribution] = []
    @State private var loadError: String?
    @State private var showingCustom = false

    init(focus: WeeklyZoneFocus, zones: WhoopTrainingZones, today: ISODate, window: WeeklyWindowConfig) {
        self.focus = focus
        self.zones = zones
        self.today = today
        _range = State(initialValue: ZoneDateRange.current(window: window, today: today))
    }

    private var model: ZoneDetailModel { ZoneDetailModel.build(focus: focus, range: range, rows: rows) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ZoneRangeBar(range: range, canStepForward: range.canStepForward(today: today),
                                 onPrevious: { range = range.previous() },
                                 onNext: { range = range.next() },
                                 onCustom: { showingCustom = true })
                    HStack {
                        Text(model.header)
                            .font(.system(size: 15, weight: .bold)).foregroundColor(Theme.text)
                            .accessibilityIdentifier("zone-breakdown-total")
                        Spacer()
                        if model.targetMet && loadError == nil {
                            Text("✓ Target Met").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.onGreen)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(Capsule().fill(Theme.green))
                                .accessibilityIdentifier("zone-breakdown-target-met")
                        }
                    }
                    ZoneCumulativeChart(model: model)
                    if loadError == nil { ZoneSourceBar(shares: model.shares) }
                    if let loadError {
                        emptyCard("Could not load \(focus.title) minutes: \(loadError)", id: "zone-breakdown-error")
                    } else if model.isEmpty {
                        Text(model.emptyMessage).font(.system(size: 12)).foregroundColor(Theme.muted)
                            .accessibilityIdentifier("zone-breakdown-empty")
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
            .navigationTitle("\(focus.title) minutes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task(id: range) { load() }
        .sheet(isPresented: $showingCustom) {
            ZoneCustomRangeSheet(initial: range) { range = $0 }
        }
    }

    private func emptyCard(_ text: String, id: String) -> some View {
        HStack {
            Text(text).font(.system(size: 13)).foregroundColor(Theme.muted)
            Spacer()
        }
        .card(padding: 12)
        .accessibilityIdentifier(id)
    }

    private func load() {
        do {
            let result = try WhoopDetailPresenters.zoneBreakdown(whoopDb: whoop.db, fitnessDb: services.db,
                                                                from: range.start, to: range.end, zones: zones)
            rows = focus == .zone2 ? result.zone2 : result.zone4And5
            loadError = nil
        } catch {
            rows = []
            loadError = error.localizedDescription
        }
    }
}
