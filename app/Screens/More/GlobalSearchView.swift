import FitnessCore
import SwiftUI

struct GlobalSearchSheet: View {
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var whoop: WhoopBLEManager
    @Environment(\.dismiss) private var dismiss

    @StateObject private var queryBox = DebouncedSearch()
    @State private var entries: [GlobalSearchEntry] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    searchInputCard
                    let query = queryBox.committed
                    let results = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? Array(entries.prefix(16))
                        : GlobalSearchIndex.search(query, in: entries, limit: 30)

                    if results.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("No matching screens, metrics, or markers")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(Theme.text)
                            Text("Try searching \"stress\", \"VO2\", \"HRV\", \"sleep\", \"HIIT\", \"alarm\", or any lab marker.")
                                .font(.system(size: 12.5))
                                .foregroundColor(Theme.muted)
                        }
                        .card()
                        .accessibilityIdentifier("global-search-empty")
                    } else {
                        SectionLabel(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Quick jump" : "Matches (\(results.count))")
                        VStack(spacing: 8) {
                            ForEach(results) { item in
                                resultRow(item)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("global-search-done")
                }
            }
            .onAppear(perform: buildIndexIfNeeded)
        }
    }

    private var searchInputCard: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(Theme.green)
            TextField("Search stress, VO2, HRV, ferritin, alarm…", text: $queryBox.text)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Theme.text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("global-search-field")
            if !queryBox.text.isEmpty {
                Button { queryBox.reset() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Theme.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(Theme.card)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private func resultRow(_ item: GlobalSearchEntry) -> some View {
        switch item.destination {
        case .workoutToday:
            Button {
                session.selectedTab = 0
                dismiss()
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("global-search-result-\(item.id)")

        case .dietToday:
            Button {
                session.selectedTab = AppSession.dietTab
                dismiss()
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("global-search-result-\(item.id)")

        default:
            NavigationLink {
                destinationView(for: item.destination)
            } label: {
                rowContent(item)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("global-search-result-\(item.id)")
        }
    }

    private func rowContent(_ item: GlobalSearchEntry) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Pill(text: item.category, tone: .green)
                }
                Text(item.subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Theme.muted)
        }
        .card(padding: 12)
    }

    @ViewBuilder
    private func destinationView(for destination: GlobalSearchDestination) -> some View {
        let today = services.clock.today()
        switch destination {
        case .stress:
            WhoopStressDetailView(initialDay: today)
        case .breathing:
            WhoopBreatheAndStressView(initialDay: today)
        case .recovery:
            WhoopRecoveryDetailView(initialDay: today)
        case .sleep:
            WhoopSleepDetailView(initialDay: today)
        case .strain:
            WhoopStrainDetailView(initialDay: today)
        case .longevityVo2:
            WhoopLongevityView(initialDay: today)
        case .stepsAndZones:
            WhoopStepsDetailView(initialDay: today)
        case .wakingPostMeal:
            WhoopWakingPostMealInspectorView(initialDay: today)
        case .trendMetric(let metricId):
            WhoopMetricsExplorerView(initialDay: today, initialMetricId: metricId)
        case .workoutHistory:
            WorkoutHistoryView()
        case .calisthenicsSkillTree:
            CalisthenicsSkillTreeView()
        case .workoutToday, .hiitTimer:
            WorkoutTabView()
        case .dietToday:
            EmptyView()
        case .savedDiets:
            SavedDietsView(services: services, day: today, onChange: { session.didChange() })
        case .stackBuilder:
            SupplementsView()
        case .bloodwork:
            if let catalogue = services.labCatalogue {
                LabsView(services: services, catalogue: catalogue)
            } else {
                Text("Bloodwork catalogue not bundled in this build.").foregroundColor(Theme.muted)
            }
        case .bloodworkMarker(let markerId):
            if let catalogue = services.labCatalogue, let marker = catalogue.marker(markerId) {
                SearchLabMarkerDestinationView(services: services, catalogue: catalogue, marker: marker)
            } else if let catalogue = services.labCatalogue {
                LabsView(services: services, catalogue: catalogue)
            } else {
                Text("Bloodwork catalogue not bundled in this build.").foregroundColor(Theme.muted)
            }
        case .principlesAndMaxHr:
            WhoopPrinciplesAndLimiterView()
        case .profileAndDefaults:
            AppDefaultsView()
        case .whoopBand:
            WhoopBandView()
        case .whoopDiagnostics:
            WhoopDiagnosticView()
        }
    }

    private func buildIndexIfNeeded() {
        guard entries.isEmpty else { return }
        let markers: [(id: String, name: String, chapter: String)] = services.labCatalogue?.markers.map {
            (id: $0.id, name: $0.name, chapter: $0.chapter)
        } ?? []
        entries = GlobalSearchIndex.buildEntries(extraLabMarkers: markers)
    }
}

private struct SearchLabMarkerDestinationView: View {
    @StateObject private var model: LabsModel
    let marker: LabMarker

    init(services: Services, catalogue: LabCatalogue, marker: LabMarker) {
        _model = StateObject(wrappedValue: LabsModel(services: services, catalogue: catalogue))
        self.marker = marker
    }

    var body: some View {
        MarkerDetailView(model: model, marker: marker)
            .onAppear { model.load() }
    }
}
