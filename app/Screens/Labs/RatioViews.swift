import FitnessCore
import SwiftUI

/// "What this ratio says": the explanation behind a computed ratio, shown at the top of its detail screen.
struct RatioExplanationCard: View {
    let info: LabRatioInfo
    let catalogue: LabCatalogue

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("About this ratio")
            Text(info.summary).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text).fixedSize(horizontal: false, vertical: true)
            field("Formula", info.formula)
            field("Needs", info.requiredMarkers.map { catalogue.marker($0)?.name ?? $0 }.joined(separator: " · "))
            field("Optimal band", info.optimalBand)
            field("What it measures", info.whatItMeasures)
            field("When it is high", info.highInterpretation)
            field("When it is low", info.lowInterpretation)
            field("Caveats", info.assayAndContextCaveats)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityIdentifier("labs-ratio-explanation")
    }

    private func field(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.muted)
            Text(text).font(.system(size: 13)).foregroundColor(Theme.text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The ratios worked out from the latest results; tap one to see what it means.
struct RatiosCard: View {
    @ObservedObject var model: LabsModel
    let rows: [LabTestedMarkerRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Computed ratios (\(rows.count))")
            ForEach(rows) { row in
                NavigationLink { MarkerDetailView(model: model, marker: row.marker) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.marker.ratioInfo?.name ?? row.marker.name).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                            Text(row.marker.ratioInfo?.summary ?? "").font(.system(size: 11)).foregroundColor(Theme.muted)
                                .lineLimit(2).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(Self.format(row.result.value)).font(.system(size: 14, weight: .bold)).foregroundColor(Theme.text)
                            LabStatusPill(reading: row.reading)
                        }
                        Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(Theme.muted)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("labs-ratio-\(row.marker.id)")
                if row.id != rows.last?.id { Divider().overlay(Theme.line) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityIdentifier("labs-dashboard-ratios")
    }

    static func format(_ value: Double) -> String {
        abs(value) < 1 ? String(format: "%.3f", value) : abs(value) < 10 ? String(format: "%.2f", value) : String(format: "%.1f", value)
    }
}
