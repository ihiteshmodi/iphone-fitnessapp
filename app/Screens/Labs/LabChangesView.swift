import FitnessCore
import SwiftUI

private enum ChangeRangeChoice: String, CaseIterable, Identifiable {
    case overall = "Overall"
    case lastDraw = "Since last draw"
    case lastDraws = "Since last N draws"
    case custom = "Custom dates"

    var id: String { rawValue }
}

/// Improved and Deteriorated markers between two points in time; the "Changes" tab of the tested-markers list.
struct LabChangesView: View {
    @ObservedObject var model: LabsModel
    var chapter: String? = nil
    var search = ""
    @State private var choice: ChangeRangeChoice = .overall
    @State private var draws = 2
    @State private var from = Calendar.current.date(byAdding: .month, value: -6, to: Date()) ?? Date()
    @State private var to = Date()
    @State private var changes: LabChanges?

    private var range: LabChangeRange {
        switch choice {
        case .overall: return .overall
        case .lastDraw: return .lastDraw
        case .lastDraws: return .lastDraws(draws)
        case .custom: return .custom(from: ISODate(date: from), to: ISODate(date: to))
        }
    }

    private func visible(_ list: [LabMarkerChange]) -> [LabMarkerChange] {
        let term = search.trimmingCharacters(in: .whitespaces)
        return list.filter { change in
            (chapter == nil || change.marker.chapter == chapter)
                && (term.isEmpty || change.marker.name.localizedCaseInsensitiveContains(term)
                    || change.marker.aliases.contains { $0.localizedCaseInsensitiveContains(term) })
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            rangeControls
            if let changes {
                summary(changes)
                section("Deteriorated", tone: .red, rows: visible(changes.deteriorated),
                        empty: "Nothing moved out of optimal in this range.")
                section("Improved", tone: .green, rows: visible(changes.improved),
                        empty: "Nothing moved into optimal in this range.")
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: choice) { _ in refresh() }
        .onChange(of: draws) { _ in refresh() }
        .onChange(of: from) { _ in refresh() }
        .onChange(of: to) { _ in refresh() }
        .onChange(of: model.draws) { _ in refresh() }
    }

    private func refresh() { changes = model.changes(range) }

    private var rangeControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Compare")
            Picker("Range", selection: $choice) {
                ForEach(ChangeRangeChoice.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("labs-changes-range")
            if choice == .lastDraws {
                Stepper("Last \(draws) draws", value: $draws, in: 1...20)
                    .font(.system(size: 13))
                    .accessibilityIdentifier("labs-changes-draw-count")
            }
            if choice == .custom {
                DatePicker("From", selection: $from, in: ...to, displayedComponents: .date)
                DatePicker("To", selection: $to, in: from..., displayedComponents: .date)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func summary(_ changes: LabChanges) -> some View {
        Group {
            if let start = changes.from, let end = changes.to, changes.drawCount >= 2 {
                Text("Compared \(Format.longDate(start)) → \(Format.longDate(end)) · \(changes.drawCount) draws. A marker needs 2 draws in this range to be listed.")
            } else {
                Text("Fewer than 2 draws in this range, so nothing can be compared.")
            }
        }
        .font(.system(size: 12)).foregroundColor(Theme.muted)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func section(_ title: String, tone: Pill.Tone, rows: [LabMarkerChange], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(title)
                Spacer()
                Pill(text: "\(rows.count)", tone: tone)
            }
            if rows.isEmpty {
                Text(empty).font(.system(size: 13)).foregroundColor(Theme.muted)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, change in
                if index > 0 { Divider().overlay(Theme.line) }
                LabChangeRow(model: model, change: change)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityIdentifier("labs-changes-\(title.lowercased())")
    }
}

private struct LabChangeRow: View {
    @ObservedObject var model: LabsModel
    let change: LabMarkerChange
    @State private var showsGraph = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                NavigationLink {
                    MarkerDetailView(model: model, marker: change.marker)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(change.marker.name).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                        HStack(spacing: 6) {
                            Text("\(value(change.first)) → \(value(change.last))")
                                .font(.system(size: 13, weight: .bold)).foregroundColor(Theme.text)
                        }
                        HStack(spacing: 6) {
                            Pill(text: change.firstStatus.title, tone: tone(change.firstStatus))
                            Image(systemName: "arrow.right").font(.system(size: 10)).foregroundColor(Theme.muted)
                            Pill(text: change.lastStatus.title, tone: tone(change.lastStatus))
                        }
                        Text("\(Format.longDate(change.first.date)) → \(Format.longDate(change.last.date))")
                            .font(.system(size: 11)).foregroundColor(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("labs-changes-marker-\(change.marker.id)")
                Button { showsGraph.toggle() } label: {
                    Image(systemName: showsGraph ? "chevron.up.circle" : "chart.xyaxis.line")
                        .font(.system(size: 18)).foregroundColor(Theme.green)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showsGraph ? "Hide graph" : "Show graph")
                .accessibilityIdentifier("labs-changes-graph-\(change.marker.id)")
            }
            if showsGraph {
                LabTrendChart(points: change.points,
                              bands: LabTrendBands.build(marker: change.marker, sex: model.sex, reading: change.lastReading))
                    .frame(height: 140)
            }
        }
    }

    private func value(_ result: LabResult) -> String {
        if let text = result.textValue { return text }
        if let secondary = result.secondaryValue { return "\(Format.number(result.value))/\(Format.number(secondary)) \(result.unit)" }
        let prefix = result.valueOperator == .belowLimit ? "< " : ""
        return "\(prefix)\(Format.number(result.value)) \(result.unit)"
    }

    private func tone(_ status: LabChangeStatus) -> Pill.Tone {
        switch status {
        case .optimal: return .green
        case .suboptimal: return .amber
        case .labLow, .labHigh: return .red
        }
    }
}
