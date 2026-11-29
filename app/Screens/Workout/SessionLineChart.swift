import Charts
import FitnessCore
import SwiftUI

struct SessionPoint: Identifiable {
    /// ISO date, unique per session.
    let id: String
    let label: String
    let kg: Double
    let repsText: String
    var mark: SessionMark?
    /// Today's own PR (or the latest one): drawn larger so it is the first thing seen.
    var isPR: Bool { mark == .pr }
}

/// Best set per session: clean Start/End X-axis with touch-and-drag finger scrubbing across every logged session.
struct SessionLineChart: View {
    let points: [SessionPoint]
    var height: CGFloat = 150

    @State private var selectedIndex: Int?

    var body: some View {
        let activePoint: SessionPoint? = {
            guard let idx = selectedIndex, idx >= 0 && idx < points.count else { return nil }
            return points[idx]
        }()

        VStack(alignment: .leading, spacing: 5) {
            if let sel = activePoint {
                HStack(spacing: 8) {
                    Text(sel.label)
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.green)
                    Text("\(Format.number(sel.kg)) kg · \(sel.repsText)")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(sel.isPR ? Theme.gold : Theme.text)
                    if sel.isPR {
                        Pill(text: "★ PR", tone: .gold)
                    }
                    Spacer(minLength: 0)
                    Button { selectedIndex = nil } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Theme.card2)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Chart {
                ForEach(Array(points.enumerated()), id: \.element.id) { index, point in
                    let latest = index == points.count - 1
                    let isSelected = selectedIndex == index
                    AreaMark(x: .value("Session", point.id), yStart: .value("Floor", domain.lowerBound), yEnd: .value("kg", point.kg))
                        .foregroundStyle(Theme.green.opacity(0.10))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("Session", point.id), y: .value("kg", point.kg))
                        .foregroundStyle(Theme.green)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                    if point.isPR && latest {
                        PointMark(x: .value("Session", point.id), y: .value("kg", point.kg))
                            .foregroundStyle(Theme.gold.opacity(0.22))
                            .symbolSize(420)
                    }
                    PointMark(x: .value("Session", point.id), y: .value("kg", point.kg))
                        .foregroundStyle(point.isPR ? Theme.gold : (point.mark == .notClean ? Theme.card : Theme.green))
                        .symbolSize(isSelected ? 140 : (point.isPR ? (latest ? 130 : 90) : (point.mark == .notClean ? 70 : (latest ? 70 : 34))))
                        .annotation(position: .top, spacing: 3) {
                            if isSelected || latest || point.isPR {
                                Text(point.isPR ? "★ \(Format.number(point.kg))" : Format.number(point.kg))
                                    .font(.system(size: point.isPR ? 11.5 : 10.5, weight: point.isPR ? .heavy : .bold))
                                    .foregroundColor(point.isPR ? Theme.gold : Theme.green)
                            }
                        }
                    if point.mark == .notClean {
                        PointMark(x: .value("Session", point.id), y: .value("kg", point.kg))
                            .foregroundStyle(Theme.green)
                            .symbol(.circle.strokeBorder(lineWidth: 2.2))
                            .symbolSize(90)
                    }
                }
                if let sel = activePoint {
                    RuleMark(x: .value("Selected", sel.id))
                        .foregroundStyle(Theme.gold.opacity(0.85))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                }
            }
            .chartYScale(domain: domain)
            .chartYAxis(.hidden)
            .chartXAxis(.hidden)
            .chartOverlay { _ in
                GeometryReader { geo in
                    Rectangle()
                        .fill(Color.clear)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { drag in
                                    guard !points.isEmpty, geo.size.width > 1 else { return }
                                    let frac = min(1.0, max(0.0, drag.location.x / geo.size.width))
                                    selectedIndex = min(points.count - 1, max(0, Int((frac * Double(points.count - 1)).rounded())))
                                }
                        )
                }
            }
            .frame(height: height)

            if let first = points.first {
                HStack {
                    Text("\(first.label) (\(first.repsText))")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(Theme.muted)
                    Spacer()
                    if let last = points.last, last.id != first.id {
                        Text("\(last.label) (\(last.repsText))")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(last.isPR ? Theme.gold : Theme.muted)
                    }
                }
            }
        }
        .accessibilityIdentifier("session-chart")
        .accessibilityLabel(points.contains { $0.isPR } ? "Chart with a PR session" : "Chart")
    }

    /// A little room above and below so the line shows its shape even when the weight barely changes.
    private var domain: ClosedRange<Double> {
        guard let low = points.map(\.kg).min(), let high = points.map(\.kg).max() else { return 0...1 }
        let padding = max((high - low) * 0.35, 1.5)
        return (low - padding)...(high + padding * 1.4)
    }
}
