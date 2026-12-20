import FitnessCore
import SwiftUI

/// Ticks what to include, picks a date range and blood markers, then shares one combined JSON file.
struct AiAnalysisExportView: View {
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager

    private enum RangeChoice: String, CaseIterable, Identifiable {
        case currentPlan = "Current plan only", months3 = "Last 3 months", months6 = "Last 6 months", months12 = "Last 12 months"
        case allTime = "All time", custom = "Custom dates"
        var id: String { rawValue }
    }

    private enum MarkerChoice: String, CaseIterable, Identifiable {
        case all = "All markers", outOfOptimal = "Only out-of-optimal", handPicked = "Hand-picked"
        var id: String { rawValue }
    }

    @State private var included = AiExportSelection.defaults
    @State private var rangeChoice: RangeChoice = .months3
    @State private var markerChoice: MarkerChoice = .all
    @State private var customFrom = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var customTo = Date()
    @State private var picked: Set<String> = []
    @State private var search = ""
    @State private var working = false
    @State private var shareURL: URL?
    @State private var errorMessage: String?

    private var hasCatalogue: Bool { services.labCatalogue != nil }

    /// What will really go into the file: Bloodwork cannot be exported when the catalogue is missing.
    private var effectiveSelection: AiExportSelection { hasCatalogue ? included : included.setting(.bloodwork, to: false) }

    private var markers: [LabMarker] {
        let all = services.labCatalogue?.markers.filter { !$0.computed } ?? []
        return search.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("One JSON file for an AI agent. It opens with a guide to its sections (no analysis instructions).")
                    .font(.system(size: 13)).foregroundColor(Theme.muted)
                checklist
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel("Date range")
                    Picker("Range", selection: $rangeChoice) { ForEach(RangeChoice.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.menu).accessibilityIdentifier("ai-export-range")
                    if rangeChoice == .custom {
                        DatePicker("From", selection: $customFrom, in: ...Date(), displayedComponents: .date)
                        DatePicker("To", selection: $customTo, in: ...Date(), displayedComponents: .date)
                    }
                }
                .card()
                if hasCatalogue && included.contains(.bloodwork) {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel("Blood markers")
                        Picker("Markers", selection: $markerChoice) { ForEach(MarkerChoice.allCases) { Text($0.rawValue).tag($0) } }
                            .pickerStyle(.segmented).accessibilityIdentifier("ai-export-markers")
                        if markerChoice == .handPicked { markerPicker }
                    }
                    .card()
                }
                Button(working ? "Building…" : "Export (.json)") { export() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(working || effectiveSelection.isEmpty
                              || (markerChoice == .handPicked && picked.isEmpty && hasCatalogue && included.contains(.bloodwork)))
                    .accessibilityIdentifier("ai-export-button")
                if effectiveSelection.isEmpty {
                    Text(AiExportSelection.nothingTickedMessage).font(.system(size: 12)).foregroundColor(Theme.muted)
                        .accessibilityIdentifier("ai-export-hint")
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Export for AI analysis")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { included = (try? AiExportSelectionStore(services.db).load()) ?? .defaults }
        .sheet(isPresented: Binding(get: { shareURL != nil }, set: { if !$0 { shareURL = nil } })) {
            if let shareURL { ShareSheet(items: [shareURL]) }
        }
        .errorAlert($errorMessage)
    }

    private var checklist: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionLabel("Include")
            ForEach(AiExportSection.allCases.filter { $0 != .bloodwork || hasCatalogue }, id: \.self) { section in
                Button {
                    included = included.setting(section, to: !included.contains(section))
                } label: {
                    HStack {
                        Image(systemName: included.contains(section) ? "checkmark.square.fill" : "square")
                            .foregroundColor(included.contains(section) ? Theme.green : Theme.muted)
                        Text(section.title).foregroundColor(Theme.text)
                        Spacer()
                    }
                    .frame(minHeight: 36).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("ai-export-section-\(section.rawValue)")
            }
            Text("The date range below applies to every ticked item.").font(.system(size: 11)).foregroundColor(Theme.muted)
        }
        .card()
    }

    private var markerPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Search markers", text: $search).textFieldStyle(.roundedBorder).accessibilityIdentifier("ai-export-marker-search")
            Text("\(picked.count) picked").font(.system(size: 12)).foregroundColor(Theme.muted)
            ForEach(markers.prefix(60), id: \.id) { marker in
                Button {
                    if picked.contains(marker.id) { picked.remove(marker.id) } else { picked.insert(marker.id) }
                } label: {
                    HStack {
                        Image(systemName: picked.contains(marker.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(picked.contains(marker.id) ? Theme.green : Theme.muted)
                        Text(marker.name).foregroundColor(Theme.text)
                        Spacer()
                    }
                    .frame(minHeight: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if markers.count > 60 { Text("Search to narrow the list.").font(.system(size: 11)).foregroundColor(Theme.muted) }
        }
    }

    private var range: AiExportRange {
        switch rangeChoice {
        case .currentPlan: return .currentPlan
        case .months3: return .months(3)
        case .months6: return .months(6)
        case .months12: return .months(12)
        case .allTime: return .allTime
        case .custom: return .custom(from: BodyDates.day(from: customFrom), to: BodyDates.day(from: customTo))
        }
    }

    private var selection: AiMarkerSelection {
        switch markerChoice {
        case .all: return .all
        case .outOfOptimal: return .outOfOptimal
        case .handPicked: return .handPicked(picked)
        }
    }

    private func export() {
        working = true
        let (range, markers, sections, today) = (range, selection, effectiveSelection, services.clock.today())
        let catalogue = services.labCatalogue
        let path = services.db.path
        let fallback = services.db
        let whoopDb = whoop.db
        let whoopPath = whoopDb?.path ?? ""
        try? AiExportSelectionStore(services.db).save(included)
        Task {
            // A second read-only connection keeps the screen responsive while a long range is built.
            let result: Result<URL, Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let db = path.isEmpty || path == ":memory:" ? fallback : try Database(path: path, readOnly: true)
                    let heartRateDb = whoopPath.isEmpty || whoopPath == ":memory:" ? whoopDb : try Database(path: whoopPath, readOnly: true)
                    let data = try AiAnalysisExportService(db, catalogue: catalogue, whoopDb: heartRateDb)
                        .json(range: range, markers: markers, sections: sections, today: today)
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ai-analysis-\(today.string).json")
                    try data.write(to: url, options: .atomic)
                    return .success(url)
                } catch { return .failure(error) }
            }.value
            working = false
            switch result {
            case .success(let url): shareURL = url
            case .failure(let error): errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
            }
        }
    }
}
