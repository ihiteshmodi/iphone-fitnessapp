import FitnessCore
import SwiftUI

/// Every workout (and stretch of time outside workouts) that adds up to a weekly zone card, with minutes in the zone.
struct WeeklyZoneBreakdownSheet: View {
    let slots: ZoneSlots
    let position: ZoneSlot.Position
    let zones: WhoopTrainingZones
    let today: ISODate

    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var whoop: WhoopBLEManager
    @Environment(\.dismiss) private var dismiss
    @State private var range: ZoneDateRange
    @State private var rows: [WeeklyZoneContribution] = []
    @State private var ticks = ZoneTicks()
    @State private var summarize = false
    @State private var loadError: String?
    @State private var tickError: String?
    @State private var showingCustom = false

    init(slots: ZoneSlots, position: ZoneSlot.Position, zones: WhoopTrainingZones, today: ISODate, window: WeeklyWindowConfig) {
        self.slots = slots
        self.position = position
        self.zones = zones
        self.today = today
        _range = State(initialValue: ZoneDateRange.current(window: window, today: today))
    }

    private var slot: ZoneSlot { slots[position] }
    private var model: ZoneDetailModel {
        ZoneDetailModel.build(focus: slot, range: range, rows: rows, excluded: ticks.excluded(position))
    }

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
                    ZoneTickBoxes(categories: ZoneSourceCategory.offered(rows: rows, excluded: ticks.excluded(position)),
                                  excluded: ticks.excluded(position), onToggle: toggle)
                    if let tickError {
                        Text(tickError).font(.system(size: 12)).foregroundColor(Theme.amber)
                    }
                    ZoneCumulativeChart(model: model)
                    if loadError == nil { ZoneSourceBar(shares: model.shares) }
                    if let loadError {
                        emptyCard("Could not load \(slot.title) minutes: \(loadError)", id: "zone-breakdown-error")
                    } else if model.isEmpty {
                        Text(model.emptyMessage).font(.system(size: 12)).foregroundColor(Theme.muted)
                            .accessibilityIdentifier("zone-breakdown-empty")
                    }
                    Toggle("Summarize by Category", isOn: $summarize)
                        .font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                        .tint(Theme.green)
                        .accessibilityIdentifier("zone-breakdown-summarize")
                    if summarize {
                        ForEach(model.summaries) { ZoneSummaryCardView(summary: $0) }
                    } else {
                        ForEach(ZoneSessionCard.cards(rows: model.countedRows, focus: slot, zones: zones)) { card in
                            ZoneSessionCardView(card: card)
                        }
                    }
                    Text("A live workout still running is added once you finish it.").font(.system(size: 11)).foregroundColor(Theme.muted)
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("\(slot.title) minutes")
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
            ticks = try ZoneTickStore(services.db).load()
            let result = try WhoopDetailPresenters.zoneBreakdown(whoopDb: whoop.db, fitnessDb: services.db,
                                                                from: range.start, to: range.end, zones: zones, slots: slots)
            rows = position == .first ? result.first : result.second
            loadError = nil
        } catch {
            rows = []
            loadError = error.localizedDescription
        }
    }

    private func toggle(_ category: ZoneSourceCategory) {
        do {
            let store = ZoneTickStore(services.db)
            try store.set(category, counted: !ticks.counts(category, in: position), for: position)
            ticks = try store.load()
            tickError = nil
            session.didChange()
        } catch {
            tickError = "Could not save the tick: \(error.localizedDescription)"
        }
    }
}
