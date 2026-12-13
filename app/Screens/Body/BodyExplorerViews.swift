import Charts
import FitnessCore
import SwiftUI

// MARK: - Heart Rate explorer

/// Heart rate over today, 7 days or 30 days in 15m / 30m / 1h bins (1m and 5m when one day is open), against the personal normal band.
struct HeartRateExplorerView: View {
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var whoop: WhoopBLEManager
    @State private var range: HeartRateRange = .today
    @State private var bin: HeartRateBin = .fifteenMinutes
    @State private var focusDay: ISODate?
    @State private var series: HeartRateExplorerSeries?
    @State private var selected: HeartRateBinPoint?

    private var allowed: [HeartRateBin] { HeartRateExplorer.allowedBins(range: range, zoomedToDay: focusDay != nil) }
    private var loadKey: String { "\(range.title)-\(bin.rawValue)-\(focusDay?.string ?? "-")" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                liveCard
                controls
                chartCard
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Heart Rate")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadKey) { await load() }
        .accessibilityIdentifier("heart-rate-explorer")
    }

    private var liveCard: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(whoop.liveHrBpm.map(String.init) ?? "—")
                .font(.system(size: 44, weight: .black, design: .rounded)).foregroundColor(Theme.text)
                .accessibilityIdentifier("hr-explorer-live-bpm")
            Text("BPM live").font(.system(size: 14, weight: .bold)).foregroundColor(Theme.green)
            Spacer()
            if let bpm = whoop.liveHrBpm, bpm > 0 {
                Text(zoneText(for: bpm)).font(.system(size: 12, weight: .heavy)).foregroundColor(Theme.muted)
            }
        }
        .card()
    }

    private func zoneText(for bpm: Int) -> String {
        let defaults = (try? services.appDefaults.load()) ?? AppDefaultsSnapshot()
        let zones = WhoopReadinessAndStrainEngine.trainingZones(ageYears: 28, manualBounds: defaults.manualHrZoneBounds, oneMileMaxHr: defaults.oneMileTrialMaxHr)
        let zone = WorkoutSessionService.zoneIndex(forBpm: bpm, zones: zones)
        return "ZONE \(zone) · \(LiveWorkoutHeroPresentation.zoneDescriptor(forZone: zone).upperName)"
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let day = focusDay {
                HStack {
                    Text(Format.longDate(day)).font(.system(size: 15, weight: .bold)).foregroundColor(Theme.text)
                    Spacer()
                    Button("Back to \(range.title)") { focusDay = nil; reconcileBin() }
                        .buttonStyle(CompactButtonStyle(ghost: true))
                        .accessibilityIdentifier("hr-explorer-back")
                }
            } else {
                Picker("Range", selection: $range) {
                    ForEach(HeartRateRange.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: range) { _ in reconcileBin() }
                .accessibilityIdentifier("hr-explorer-range")
            }
            HStack(spacing: 6) {
                ForEach(allowed, id: \.self) { option in
                    Button(option.title) { bin = option }
                        .font(.system(size: 12.5, weight: bin == option ? .bold : .semibold))
                        .foregroundColor(bin == option ? Theme.onGreen : Theme.text)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(bin == option ? Theme.green : Theme.card)
                        .overlay(Capsule().stroke(bin == option ? Color.clear : Theme.line))
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("hr-explorer-bin-\(option.title)")
                }
            }
        }
    }

    private func reconcileBin() {
        if !allowed.contains(bin) { bin = .fifteenMinutes }
        selected = nil
    }

    @ViewBuilder
    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let series, !series.bins.isEmpty {
                readout(series)
                Chart {
                    if let low = series.normalLow, let high = series.normalHigh, let first = series.bins.first, let last = series.bins.last {
                        RectangleMark(xStart: .value("From", date(first.startSec)), xEnd: .value("To", date(last.startSec + bin.seconds)),
                                      yStart: .value("Low", low), yEnd: .value("High", high))
                            .foregroundStyle(Theme.green.opacity(0.12))
                    }
                    if let average = series.averageBpm {
                        RuleMark(y: .value("Average", average))
                            .foregroundStyle(Theme.gold)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .annotation(position: .top, alignment: .trailing) {
                                Text("\(series.averageLabel) \(Int(average.rounded()))")
                                    .font(.system(size: 10, weight: .bold)).foregroundColor(Theme.gold)
                            }
                    }
                    ForEach(series.bins) { point in
                        LineMark(x: .value("Time", date(point.startSec)), y: .value("BPM", point.avgBpm))
                            .foregroundStyle(Theme.red)
                            .interpolationMethod(.monotone)
                    }
                    if let selected {
                        RuleMark(x: .value("Selected", date(selected.startSec))).foregroundStyle(Theme.text.opacity(0.85))
                    }
                }
                .chartYScale(domain: yDomain(series))
                .chartOverlay { proxy in
                    GeometryReader { geo in
                        Rectangle().fill(Color.clear).contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                                let x = drag.location.x - geo.frame(in: .local).origin.x
                                guard let time: Date = proxy.value(atX: x) else { return }
                                selected = series.bins.min { abs($0.startSec - Int64(time.timeIntervalSince1970)) < abs($1.startSec - Int64(time.timeIntervalSince1970)) }
                            })
                    }
                }
                .frame(height: 220)
                .accessibilityIdentifier("hr-explorer-chart")
                if focusDay == nil, range != .today, let selected {
                    Button("Open \(Format.shortDate(ISODate(date: date(selected.startSec))))") {
                        focusDay = ISODate(date: date(selected.startSec))
                        bin = .fifteenMinutes
                        self.selected = nil
                    }
                    .buttonStyle(CompactButtonStyle(ghost: true))
                    .accessibilityIdentifier("hr-explorer-zoom-day")
                }
                Text("Shaded band: your usual range (last 30 days, mean ± 1 SD of 15-minute averages).")
                    .font(.system(size: 11)).foregroundColor(Theme.muted)
            } else {
                Text(series == nil ? "Loading…" : "No heart-rate data for this period yet.")
                    .font(.system(size: 13)).foregroundColor(Theme.muted)
            }
        }
        .card()
    }

    private func readout(_ series: HeartRateExplorerSeries) -> some View {
        HStack {
            if let selected {
                Text("SELECTED").font(.system(size: 10, weight: .heavy)).foregroundColor(Theme.muted)
                Text(timeLabel(selected.startSec)).font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundColor(Theme.text)
                Text("\(Int(selected.avgBpm.rounded())) bpm").font(.system(size: 13, weight: .bold)).foregroundColor(Theme.red)
            } else if let average = series.averageBpm {
                Text("\(series.averageLabel): \(Int(average.rounded())) bpm").font(.system(size: 13, weight: .bold)).foregroundColor(Theme.gold)
            }
            Spacer()
        }
    }

    private func yDomain(_ series: HeartRateExplorerSeries) -> ClosedRange<Double> {
        let values = series.bins.map(\.avgBpm) + [series.normalLow, series.normalHigh, series.averageBpm].compactMap { $0 }
        return ((values.min() ?? 50) - 5)...((values.max() ?? 120) + 5)
    }

    private func date(_ sec: Int64) -> Date { Date(timeIntervalSince1970: TimeInterval(sec)) }

    private func timeLabel(_ sec: Int64) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = range == .today || focusDay != nil ? "HH:mm" : "d MMM HH:mm"
        return formatter.string(from: date(sec))
    }

    private func load() async {
        guard let path = whoop.databasePath else { series = nil; return }
        let (range, bin, focus) = (range, bin, focusDay)
        let today = services.clock.today()
        let now = Int64(Date().timeIntervalSince1970)
        series = await Task.detached(priority: .userInitiated) {
            guard let db = try? Database(path: path, readOnly: true) else { return nil }
            return try? HeartRateExplorer.series(whoopDb: db, range: range, bin: bin, focusDay: focus, today: today, nowSec: now)
        }.value
    }
}

// MARK: - Calories & Weight explorer

/// Calories and body weight as two draggable lines, each stretched to fill the chart, so food and the scale can be compared by shape.
struct CaloriesWeightExplorerView: View {
    @EnvironmentObject private var services: Services
    @State private var spanDays = 30
    @State private var alignment: WeightAlignment = .nextDay
    @State private var lines: Set<CaloriesWeightLine> = [.total, .weight]
    @State private var chart: CaloriesWeightChart?
    @State private var selectedIndex: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                controls
                chartCard
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Calories & Weight")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(spanDays)-\(alignment == .nextDay)-\(lines.hashValue)") { load() }
        .accessibilityIdentifier("calories-weight-explorer")
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Range", selection: $spanDays) {
                Text("14D").tag(14)
                Text("30D").tag(30)
                Text("90D").tag(90)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("cw-explorer-range")
            Picker("Weight", selection: $alignment) {
                Text("Same-Day (D)").tag(WeightAlignment.sameDay)
                Text("Next-Day (D+1)").tag(WeightAlignment.nextDay)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("cw-explorer-alignment")
            HStack(spacing: 8) {
                ForEach(CaloriesWeightLine.allCases, id: \.self) { line in
                    Button {
                        if lines.contains(line) { lines.remove(line) } else { lines.insert(line) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: lines.contains(line) ? "checkmark.square.fill" : "square")
                                .foregroundColor(lines.contains(line) ? color(line) : Theme.muted)
                            Text(name(line)).font(.system(size: 11.5, weight: .semibold)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(Theme.card)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.line))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("cw-line-\(line)")
                }
            }
        }
    }

    private func color(_ line: CaloriesWeightLine) -> Color {
        switch line {
        case .total: return Theme.green
        case .planned: return Theme.greenSoft.opacity(0.7)
        case .extra: return Theme.amber
        case .weight: return Theme.text
        }
    }

    private func name(_ line: CaloriesWeightLine) -> String {
        switch line {
        case .total: return "Total kcal"
        case .planned: return "Planned kcal"
        case .extra: return "Extra kcal"
        case .weight: return "Weight kg"
        }
    }

    @ViewBuilder
    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let chart, !chart.points.isEmpty {
                selectedBox(chart)
                Chart {
                    ForEach(chart.visibleLines, id: \.self) { line in
                        let values = chart.line(line)
                        ForEach(Array(chart.points.enumerated()), id: \.offset) { index, _ in
                            if let value = values[index] {
                                LineMark(x: .value("Day", index), y: .value("Level", value), series: .value("Line", name(line)))
                                    .foregroundStyle(color(line))
                                    .interpolationMethod(.monotone)
                            }
                        }
                    }
                    if lines.contains(.extra) {
                        let extra = chart.line(.extra)
                        ForEach(Array(chart.points.enumerated()), id: \.offset) { index, point in
                            if point.hasExtras, let value = extra[index] {
                                PointMark(x: .value("Day", index), y: .value("Level", value))
                                    .foregroundStyle(Theme.amber).symbolSize(70)
                            }
                        }
                    }
                    if let selectedIndex {
                        RuleMark(x: .value("Selected", selectedIndex)).foregroundStyle(Color.white)
                    }
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartYScale(domain: -0.05...1.05)
                .chartOverlay { _ in
                    GeometryReader { geo in
                        Rectangle().fill(Color.clear).contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                                guard geo.size.width > 1 else { return }
                                let fraction = min(1, max(0, drag.location.x / geo.size.width))
                                selectedIndex = Int((fraction * Double(chart.points.count - 1)).rounded())
                            })
                    }
                }
                .frame(height: 220)
                .accessibilityIdentifier("cw-explorer-chart")

                HStack {
                    Text(Format.shortDate(chart.points[0].date)).font(.system(size: 10.5, weight: .medium)).foregroundColor(Theme.muted)
                    Spacer()
                    Text(Format.shortDate(chart.points[chart.points.count - 1].date)).font(.system(size: 10.5, weight: .medium)).foregroundColor(Theme.muted)
                }
                legend(chart)
            } else {
                Text("No calories or weigh-ins in this period yet.").font(.system(size: 13)).foregroundColor(Theme.muted)
            }
        }
        .card()
    }

    private func legend(_ chart: CaloriesWeightChart) -> some View {
        HStack(spacing: 12) {
            ForEach(chart.visibleLines, id: \.self) { line in
                HStack(spacing: 4) {
                    Circle().fill(color(line)).frame(width: 8, height: 8)
                    Text(name(line)).font(.system(size: 10.5)).foregroundColor(Theme.muted)
                }
            }
        }
    }

    private func selectedBox(_ chart: CaloriesWeightChart) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let index = selectedIndex, index < chart.points.count {
                let point = chart.points[index]
                HStack {
                    Text("SELECTED").font(.system(size: 10, weight: .heavy)).foregroundColor(Theme.muted)
                    Text(Format.longDate(point.date)).font(.system(size: 13, weight: .bold)).foregroundColor(Theme.text)
                }
                HStack(spacing: 14) {
                    if lines.contains(.total) { valueText(point.breakdown.total, unit: "kcal", line: .total) }
                    if lines.contains(.planned) { valueText(point.breakdown.planned, unit: "planned", line: .planned) }
                    if lines.contains(.extra) { valueText(point.breakdown.extra, unit: "extra", line: .extra) }
                    if lines.contains(.weight) {
                        Text(point.weightKg.map { String(format: "%.2f kg", $0) } ?? "no weigh-in")
                            .font(.system(size: 13, weight: .bold)).foregroundColor(Theme.text)
                            .accessibilityIdentifier("cw-selected-weight")
                    }
                }
                Text(alignment == .nextDay ? "Weight is the next morning's." : "Weight is the same day's.")
                    .font(.system(size: 10.5)).foregroundColor(Theme.muted)
            } else {
                Text("Drag across the chart to read a day.").font(.system(size: 12)).foregroundColor(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.card2)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func valueText(_ value: Double?, unit: String, line: CaloriesWeightLine) -> some View {
        Text(value.map { "\(BodyNumbers.grouped($0)) \(unit)" } ?? "– \(unit)")
            .font(.system(size: 13, weight: .bold)).foregroundColor(color(line))
    }

    private func load() {
        let today = services.clock.today()
        let start = today.adding(days: -(spanDays - 1))
        let days: [(ISODate, CalorieBreakdown)] = (0..<spanDays).map { offset in
            let day = start.adding(days: offset)
            let known = try? services.calories.breakdown(on: day)
            return (day, known ?? CalorieBreakdown(total: nil, planned: nil, extra: nil, extraCount: 0))
        }
        let weights = (try? services.logBody.morningWeights(from: start, to: today.adding(days: 1))) ?? [:]
        chart = CaloriesWeightChart(days: days, weights: weights, alignment: alignment, lines: lines)
        selectedIndex = nil
    }
}
