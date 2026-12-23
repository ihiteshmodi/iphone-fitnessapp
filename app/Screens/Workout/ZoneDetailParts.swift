import FitnessCore
import SwiftUI

extension ZoneSourceCategory {
    /// The one colour used for this category in the chart dots, the stacked bar, the legend and the session cards.
    var color: Color { Color(hex: colorHex) }
}

extension ISODate {
    /// Midday in the phone's calendar, so a date picker never shifts the day.
    var pickerDate: Date {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? Date()
    }
}

/// Cumulative minutes as one straight line from dot to dot, with the dashed target line.
struct ZoneCumulativeChart: View {
    let model: ZoneDetailModel

    private var yMax: Double { Double(max(model.targetMinutes, model.totalMinutes, 1)) * 1.15 }

    var body: some View {
        GeometryReader { geo in
            let inset = EdgeInsets(top: 10, leading: 30, bottom: 10, trailing: 10)
            let plot = CGRect(x: inset.leading, y: inset.top,
                              width: geo.size.width - inset.leading - inset.trailing,
                              height: geo.size.height - inset.top - inset.bottom)
            let targetY = y(Double(model.targetMinutes), in: plot)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1)
                Text("0").font(.system(size: 10)).foregroundColor(Theme.muted)
                    .position(x: 14, y: plot.maxY)
                Path { p in
                    p.move(to: CGPoint(x: plot.minX, y: targetY))
                    p.addLine(to: CGPoint(x: plot.maxX, y: targetY))
                }
                .stroke(Theme.amber.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                Text("\(model.targetMinutes) min target").font(.system(size: 10, weight: .semibold)).foregroundColor(Theme.amber)
                    .position(x: plot.minX + 48, y: max(plot.minY + 6, targetY - 8))
                Path { p in
                    for (index, point) in model.linePoints.enumerated() {
                        let at = position(of: point, in: plot)
                        if index == 0 { p.move(to: at) } else { p.addLine(to: at) }
                    }
                }
                .stroke(Theme.green, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                ForEach(Array(model.linePoints.enumerated()), id: \.offset) { _, point in
                    if point.isSession {
                        Circle().fill((point.category ?? .strength).color).frame(width: 9, height: 9)
                            .overlay(Circle().stroke(Theme.background, lineWidth: 1.5))
                            .position(position(of: point, in: plot))
                    }
                }
            }
        }
        .frame(height: 160)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("zone-breakdown-chart")
        .accessibilityLabel("Cumulative \(model.focus.title) minutes, \(model.totalMinutes) of \(model.targetMinutes)")
    }

    private func y(_ minutes: Double, in plot: CGRect) -> CGFloat {
        plot.maxY - CGFloat(minutes / yMax) * plot.height
    }

    private func position(of point: ZoneLinePoint, in plot: CGRect) -> CGPoint {
        let span = max(1, model.range.dayCount - 1)
        let offset = point.day.days(since: model.range.start)
        let x = model.range.dayCount == 1 ? plot.midX : plot.minX + CGFloat(offset) / CGFloat(span) * plot.width
        return CGPoint(x: x, y: y(Double(point.runningTotal), in: plot))
    }
}

/// One thin bar split by category, with the legend (dot, name, %, minutes) underneath.
struct ZoneSourceBar: View {
    let shares: [ZoneCategoryShare]

    var body: some View {
        if !shares.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                GeometryReader { geo in
                    HStack(spacing: 1) {
                        ForEach(shares, id: \.category) { share in
                            Rectangle().fill(share.category.color)
                                .frame(width: max(2, geo.size.width * CGFloat(share.minutes) / CGFloat(total)))
                        }
                    }
                    .clipShape(Capsule())
                }
                .frame(height: 8)
                .accessibilityIdentifier("zone-breakdown-source-bar")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 4) {
                    ForEach(shares, id: \.category) { share in
                        HStack(spacing: 6) {
                            Circle().fill(share.category.color).frame(width: 8, height: 8)
                            Text(share.legend).font(.system(size: 12)).foregroundColor(Theme.text)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("zone-breakdown-legend-\(share.category.title)")
                    }
                }
            }
        }
    }

    private var total: Int { max(1, shares.reduce(0) { $0 + $1.minutes }) }
}

/// One session: colour-coded left border, a background bar scaled to the longest session, and the heart-rate track.
struct ZoneSessionCardView: View {
    let card: ZoneSessionCard

    var body: some View {
        let row = card.row
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Format.longDate(row.date)).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.muted)
                Text(row.name).font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.text)
                if let avg = row.avgHr, let peak = row.peakHr {
                    Text("Avg \(avg) · Peak \(peak) bpm").font(.system(size: 12)).foregroundColor(Theme.muted)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 8) {
                Text("\(row.minutes) min").font(.system(size: 15, weight: .bold)).foregroundColor(card.category.color)
                if let track = card.hrTrack { ZoneHrMicroTrack(track: track, color: card.category.color) }
            }
        }
        .padding(12)
        .background(alignment: .leading) {
            GeometryReader { geo in
                Rectangle().fill(card.category.color.opacity(0.16)).frame(width: geo.size.width * CGFloat(card.fill))
            }
        }
        .background(Color.black)
        .overlay(alignment: .leading) { Rectangle().fill(card.category.color).frame(width: 4) }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("zone-breakdown-row-\(row.id)")
    }
}

/// A dot at Avg bpm and a vertical tick at Peak bpm on the zone's bpm range.
struct ZoneHrMicroTrack: View {
    let track: ZoneHrTrack
    let color: Color

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.card2).frame(height: 4)
                    Rectangle().fill(Theme.text).frame(width: 2, height: 12)
                        .position(x: geo.size.width * CGFloat(track.peakPosition), y: 6)
                    Circle().fill(color).frame(width: 8, height: 8)
                        .position(x: geo.size.width * CGFloat(track.avgPosition), y: 6)
                }
            }
            .frame(width: 96, height: 12)
            Text(track.label).font(.system(size: 10)).foregroundColor(Theme.muted)
        }
        .accessibilityIdentifier("zone-breakdown-hr-track")
    }
}

/// One tick box per activity type; only ticked types count.
struct ZoneTickBoxes: View {
    let categories: [ZoneSourceCategory]
    let excluded: Set<ZoneSourceCategory>
    let onToggle: (ZoneSourceCategory) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 4) {
            ForEach(categories, id: \.self) { category in
                let ticked = !excluded.contains(category)
                Button {
                    onToggle(category)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: ticked ? "checkmark.square.fill" : "square")
                            .foregroundColor(ticked ? category.color : Theme.muted)
                        Text(category.title).font(.system(size: 13)).foregroundColor(ticked ? Theme.text : Theme.muted)
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(ticked ? .isSelected : [])
                .accessibilityIdentifier("zone-tick-\(category.title)")
            }
        }
    }
}

/// One activity type's totals for the range.
struct ZoneSummaryCardView: View {
    let summary: ZoneCategorySummary

    var body: some View {
        HStack {
            Text(summary.text).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.black)
        .overlay(alignment: .leading) { Rectangle().fill(summary.category.color).frame(width: 4) }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("zone-summary-\(summary.category.title)")
    }
}

/// `‹ Prev Week · dates · Next Week ›` and the Custom pill.
struct ZoneRangeBar: View {
    let range: ZoneDateRange
    let canStepForward: Bool
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onCustom: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button(action: onPrevious) { Label("Prev Week", systemImage: "chevron.left").labelStyle(.titleAndIcon) }
                    .accessibilityIdentifier("zone-breakdown-prev")
                Spacer()
                Text(range.fullLabel).font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundColor(Theme.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityIdentifier("zone-breakdown-range")
                Spacer()
                Button(action: onNext) {
                    HStack(spacing: 4) { Text("Next Week"); Image(systemName: "chevron.right") }
                }
                .disabled(!canStepForward)
                .accessibilityIdentifier("zone-breakdown-next")
            }
            .font(.system(size: 13, weight: .semibold))
            .tint(Theme.green)
            Button(action: onCustom) {
                Label("Custom", systemImage: "calendar").font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Capsule().fill(Theme.card2))
            }
            .tint(Theme.green)
            .accessibilityIdentifier("zone-breakdown-custom")
        }
    }
}

/// Pick any week or date range; the end can never be before the start.
struct ZoneCustomRangeSheet: View {
    let initial: ZoneDateRange
    let onApply: (ZoneDateRange) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var from: Date
    @State private var to: Date

    init(initial: ZoneDateRange, onApply: @escaping (ZoneDateRange) -> Void) {
        self.initial = initial
        self.onApply = onApply
        _from = State(initialValue: initial.start.pickerDate)
        _to = State(initialValue: initial.end.pickerDate)
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("From", selection: $from, in: ...to, displayedComponents: .date)
                DatePicker("To", selection: $to, in: from..., displayedComponents: .date)
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Custom range")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        onApply(ZoneDateRange(start: ISODate(date: from), end: ISODate(date: to)))
                        dismiss()
                    }
                    .accessibilityIdentifier("zone-custom-apply")
                }
            }
        }
        .presentationDetents([.medium])
        .preferredColorScheme(.dark)
    }
}
