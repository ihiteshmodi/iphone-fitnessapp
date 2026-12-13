import FitnessCore
import SwiftUI

struct WorkoutHistoryView: View {
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var whoop: WhoopBLEManager

    @State private var selectedDay: ISODate = ISODate(date: Date())
    @State private var availableDates: [ISODate] = []
    @State private var sessions: [DailyWorkoutHistorySession] = []
    @State private var didInitialize = false

    private var today: ISODate { services.clock.today() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                daySelectorBar
                if !availableDates.isEmpty {
                    recentDatesStrip
                }

                if sessions.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No workout sessions on \(Format.longDate(selectedDay))")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Theme.text)
                        Text("Pick another date above or tap one of your recent workout days.")
                            .font(.system(size: 12.5))
                            .foregroundColor(Theme.muted)
                    }
                    .card()
                    .accessibilityIdentifier("workout-history-empty")
                } else {
                    ForEach(sessions) { sess in
                        sessionCard(sess)
                    }
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Workout History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear {
            if !didInitialize {
                selectedDay = today
                didInitialize = true
            }
            reload(selectLatestIfTodayEmpty: true)
        }
        .onChange(of: selectedDay) { _ in
            reload(selectLatestIfTodayEmpty: false)
        }
        .accessibilityIdentifier("workout-history-screen")
    }

    private var daySelectorBar: some View {
        HStack(spacing: 10) {
            Button {
                selectedDay = selectedDay.adding(days: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Theme.green)
                    .frame(width: 36, height: 36)
                    .background(Theme.card)
                    .overlay(Circle().stroke(Theme.line, lineWidth: 1))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("workout-history-prev-day")

            Spacer()
            DatePicker(
                "Workout Date",
                selection: Binding(
                    get: { BodyDates.date(from: selectedDay) },
                    set: { selectedDay = BodyDates.day(from: $0) }
                ),
                in: ...BodyDates.date(from: today),
                displayedComponents: .date
            )
            .labelsHidden()
            .accessibilityIdentifier("workout-history-date-picker")
            Spacer()

            let canForward = selectedDay < today
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(canForward ? Theme.green : Theme.muted.opacity(0.35))
                .frame(width: 36, height: 36)
                .background(Theme.card)
                .overlay(Circle().stroke(Theme.line, lineWidth: 1))
                .clipShape(Circle())
                .contentShape(Circle())
                .onTapGesture(count: 2) {
                    if canForward { selectedDay = today }
                }
                .onTapGesture(count: 1) {
                    if canForward { selectedDay = selectedDay.adding(days: 1) }
                }
                .onLongPressGesture(minimumDuration: 0.45) {
                    if canForward { selectedDay = today }
                }
                .allowsHitTesting(canForward)
                .accessibilityElement()
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("workout-history-next-day")
        }
    }

    private var recentDatesStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Recent Workout Days")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(availableDates.prefix(14)), id: \.self) { day in
                        let on = (day == selectedDay)
                        Button(Format.shortDate(day)) {
                            selectedDay = day
                        }
                        .font(.system(size: 12, weight: on ? .bold : .semibold))
                        .foregroundColor(on ? Theme.onGreen : Theme.text)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(on ? Theme.green : Theme.card)
                        .overlay(Capsule().stroke(on ? Color.clear : Theme.line))
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func sessionCard(_ sess: DailyWorkoutHistorySession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    SectionLabel("\(sess.kind.rawValue.uppercased()) · \(selectedDay.string)")
                    Text(sess.title)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(Theme.text)
                    if let s0 = sess.startTs, let s1 = sess.endTs, s1 > s0 {
                        let mins = max(1, Int((s1 - s0) / 60))
                        Text("\(hm(s0)) → \(hm(s1)) · \(mins) min")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(Theme.muted)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    if let avg = sess.avgHr, let mx = sess.maxHr {
                        Pill(text: "Avg \(avg) · Peak \(mx) bpm", tone: .green)
                    }
                    if let st = sess.strain {
                        Pill(text: String(format: "Strain %.1f", st), tone: .gold)
                    }
                }
            }

            if !sess.exercises.isEmpty {
                Divider().background(Theme.line)
                SectionLabel("Exercises Performed (\(sess.exercises.count))")
                VStack(spacing: 8) {
                    ForEach(sess.exercises) { ex in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                if let number = ex.number {
                                    Text("\(number)")
                                        .font(.system(size: 10, weight: .black)).foregroundColor(.black)
                                        .frame(width: 18, height: 18).background(Theme.gold).clipShape(Circle())
                                        .accessibilityIdentifier("history-exercise-number-\(number)")
                                }
                                Text(ex.exerciseName)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Theme.text)
                                Spacer()
                                if let t0 = ex.firstLoggedTs {
                                    Text(hm(t0))
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                        .foregroundColor(Theme.muted)
                                }
                                if let avg = ex.avgHr, let pk = ex.peakHr {
                                    Pill(text: "\(avg)/\(pk) bpm", tone: .green)
                                }
                            }
                            Text(ex.setsSummary.joined(separator: "  ·  "))
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(Theme.greenSoft)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.card2)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }

            if sess.hrPoints.count >= 2 {
                Divider().background(Theme.line)
                SectionLabel("Session Heart Rate Curve")
                let cPts = sess.hrPoints.map { ChartPoint(label: $0.label, value: $0.value, series: "BPM") }
                let pins = sess.pins.compactMap { pin -> ChartPin? in
                    guard let index = pin.pointIndex, index < sess.hrPoints.count else { return nil }
                    return ChartPin(number: pin.number, label: sess.hrPoints[index].label, value: sess.hrPoints[index].value)
                }
                TrendChart(points: cPts, height: 136, seriesColors: ["BPM": Theme.red], pins: pins)
            }

            let trackedMin = sess.zoneRows.reduce(0) { $0 + $1.minutes }
            if trackedMin > 0 {
                Divider().background(Theme.line)
                SectionLabel("Heart Rate Zone Breakdown")
                VStack(spacing: 6) {
                    ForEach(sess.zoneRows) { zr in
                        HStack(spacing: 8) {
                            Text(zr.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(Theme.text)
                            Text(zr.bpmRangeText)
                                .font(.system(size: 11))
                                .foregroundColor(Theme.muted)
                            Spacer()
                            Text("\(zr.minutes)m (\(zr.pctOfTracked)%)")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(zr.id >= 4 ? Theme.gold : (zr.id == 2 ? Theme.green : Theme.muted))
                        }
                    }
                }
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout-history-session-\(sess.id)")
    }

    private func reload(selectLatestIfTodayEmpty: Bool) {
        let svc = DailyWorkoutHistoryService(fitnessDb: services.db)
        let allDates = (try? svc.availableDates()) ?? []
        availableDates = allDates
        if selectLatestIfTodayEmpty, !allDates.contains(selectedDay), let newest = allDates.first {
            selectedDay = newest
            return
        }
        let snap = whoop.cachedDashboardSnapshot(for: selectedDay, fitnessRevision: session.revision)
        let def = (try? services.appDefaults.load()) ?? AppDefaultsSnapshot()
        let zones = snap?.zones ?? WhoopReadinessAndStrainEngine.trainingZones(
            ageYears: 28, manualBounds: def.manualHrZoneBounds, oneMileMaxHr: def.oneMileTrialMaxHr
        )
        sessions = (try? svc.sessions(on: selectedDay, whoopDb: whoop.db, zones: zones)) ?? []
    }

    private func hm(_ epochSec: Int64) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(epochSec)))
    }
}
