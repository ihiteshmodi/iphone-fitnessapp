import FitnessCore
import SwiftUI

struct WorkoutDayScreen: View {
    @EnvironmentObject private var session: AppSession
    @StateObject private var vm: WorkoutViewModel
    @AppStorage("selectedDayId") private var storedDayId = 0
    @State private var showingEditor = false
    @State private var showingWhoopDiag = false
    @State private var loggingCalisthenicsNodeId: String?

    private struct SelectedCalisthenicsItem: Identifiable {
        let id: String
    }

    init(services: Services) {
        _vm = StateObject(wrappedValue: WorkoutViewModel(services: services))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    header
                    WorkoutDayPicker(days: vm.days, selectedId: vm.selectedDayId, onSelect: select, onAdd: addDay)
                    if vm.workout != nil {
                        WorkoutHeroCard(vm: vm)
                        WorkoutWhoopLiveBar(today: vm.today)
                        if vm.exercises.isEmpty && vm.calisthenicsCards.isEmpty {
                            emptyState
                        } else {
                            WorkoutFilterToggle(filter: $vm.filter, total: vm.totalWorkoutItemsCount, remaining: vm.remainingCount)
                            if vm.filter == .remaining && vm.isAllDone { allDoneState }
                            ForEach(vm.visibleExercises) { exercise in
                                if let dayId = vm.selectedDayId {
                                    NavigationLink(value: WorkoutExerciseRoute(exerciseId: exercise.exerciseId, dayId: dayId)) {
                                        WorkoutExerciseCard(vm: vm, exercise: exercise)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityElement(children: .combine)
                                    .accessibilityIdentifier("exercise-card-\(exercise.name)")
                                }
                            }
                            if !vm.visibleCalisthenicsCards.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    SectionLabel("Calisthenics Skill Progression")
                                        .padding(.top, 4)
                                    ForEach(vm.visibleCalisthenicsCards) { card in
                                        CalisthenicsSlotCardView(card: card) {
                                            loggingCalisthenicsNodeId = card.nodeId
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .screenBackground()
            .navigationTitle(vm.dayLabel.isEmpty ? "Workout" : vm.dayLabel)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: WorkoutExerciseRoute.self) { route in
                ExerciseDetailView(exerciseId: route.exerciseId, dayId: route.dayId)
            }
        }
        .task(id: "\(session.revision)-\(session.whoop.liveSessionHrSamples.count)") {
            vm.reload(preferredDayId: storedDayId)
            vm.refreshExerciseHr(whoopDb: session.whoop.db, liveSamples: session.whoop.liveSessionHrSamples)
        }
        .sheet(isPresented: $showingEditor, onDismiss: { session.didChange() }) {
            if let dayId = vm.selectedDayId {
                NavigationStack { EditPlanView(focusDayId: dayId) }
            }
        }
        .sheet(isPresented: $showingWhoopDiag) {
            NavigationStack {
                WhoopDiagnosticView(showsCloseButton: true)
            }
            .environmentObject(session.whoop)
            .preferredColorScheme(.dark)
        }
        .sheet(item: Binding(
            get: { loggingCalisthenicsNodeId.map(SelectedCalisthenicsItem.init) },
            set: { loggingCalisthenicsNodeId = $0?.id }
        ), onDismiss: {
            vm.reload(preferredDayId: storedDayId)
        }) { item in
            CalisthenicsStepLogSheet(nodeId: item.id)
        }
        .errorAlert($vm.errorMessage)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(vm.dateCaption).font(.system(size: 13)).foregroundColor(Theme.muted)
                Text("Workout").font(.system(size: 30, weight: .bold)).foregroundColor(Theme.text)
            }
            Spacer()
            HStack(spacing: 8) {
                NavigationLink {
                    CalisthenicsSkillTreeView()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                        Text("Skills")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.green)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Theme.green.opacity(0.14).cornerRadius(8))
                }
                .accessibilityIdentifier("workout-open-calisthenics-tree")

                NavigationLink {
                    WorkoutHistoryView()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar.badge.clock")
                        Text("History")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.green)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.green.opacity(0.14).cornerRadius(8))
                }
                .accessibilityIdentifier("workout-open-history-button")

                Button {
                    showingWhoopDiag = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "waveform.path.ecg")
                        Text("WHOOP Diag")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.green)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.green.opacity(0.14).cornerRadius(8))
                }
                .accessibilityIdentifier("workout-whoop-diag-button")

                if vm.selectedDayId != nil {
                    Button("Edit day") { showingEditor = true }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.green)
                        .accessibilityIdentifier("edit-day-button")
                }
            }
            .padding(.top, 14)
        }
        .padding(.top, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "dumbbell").font(.system(size: 30)).foregroundColor(Theme.muted)
            Text("No exercises on this day yet").font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.text)
            Text("Add exercises to build this workout.").font(.system(size: 13)).foregroundColor(Theme.muted)
            Button("Add exercises") { showingEditor = true }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 4)
                .accessibilityIdentifier("add-exercises-button")
        }
        .frame(maxWidth: .infinity)
        .card(padding: 24)
    }

    private var allDoneState: some View {
        VStack(spacing: 8) {
            Text("All done ✓").font(.system(size: 22, weight: .bold)).foregroundColor(Theme.text)
            Text("Every exercise for today is logged. Nice work.").font(.system(size: 14)).foregroundColor(Theme.muted)
            Button("Show all exercises") { vm.filter = .all }
                .buttonStyle(PrimaryButtonStyle(ghost: true))
                .padding(.top, 6)
                .accessibilityIdentifier("show-all-exercises-button")
        }
        .frame(maxWidth: .infinity)
        .card(padding: 24)
        .accessibilityIdentifier("all-done-state")
    }

    private func select(_ dayId: Int) {
        storedDayId = dayId
        vm.reload(preferredDayId: dayId)
    }

    private func addDay() {
        guard let id = vm.addDay() else { return }
        storedDayId = id
        session.didChange()
    }
}

/// "All / Remaining" under the progress ring. Remaining hides what is already logged today.
private struct WorkoutFilterToggle: View {
    @Binding var filter: WorkoutFilter
    let total: Int
    let remaining: Int

    var body: some View {
        HStack(spacing: 0) {
            option("All", count: total, value: .all, identifier: "filter-all")
            option("Remaining", count: remaining, value: .remaining, identifier: "filter-remaining")
        }
        .padding(3)
        .background(Theme.card)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func option(_ title: String, count: Int, value: WorkoutFilter, identifier: String) -> some View {
        let selected = filter == value
        return Button { filter = value } label: {
            HStack(spacing: 4) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text("\(count)").font(.system(size: 11)).opacity(0.75)
            }
            .foregroundColor(selected ? Theme.onGreen : Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(selected ? Theme.green : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct WorkoutDayPicker: View {
    let days: [PlanDay]
    let selectedId: Int?
    let onSelect: (Int) -> Void
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(days) { day in
                            Button { onSelect(day.id) } label: {
                                Text(day.label)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(day.id == selectedId ? Theme.onGreen : Theme.muted)
                                    .padding(.horizontal, 14)
                                    .frame(height: 34)
                                    .background(day.id == selectedId ? Theme.green : Color.clear)
                                    .clipShape(Capsule())
                            }
                            .id(day.id)
                            .accessibilityIdentifier("day-\(day.position)")
                        }
                    }
                    .padding(4)
                }
                .background(Theme.card)
                .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
                .clipShape(Capsule())
                .onChange(of: selectedId) { id in
                    guard let id else { return }
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                }
            }
            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Theme.green)
                    .frame(width: 42, height: 42)
                    .background(Theme.card)
                    .overlay(Circle().stroke(Theme.line, lineWidth: 1))
                    .clipShape(Circle())
            }
            .accessibilityLabel("Add day")
            .accessibilityIdentifier("add-day-button")
        }
    }
}

private struct WorkoutHeroCard: View {
    @ObservedObject var vm: WorkoutViewModel

    var body: some View {
        HStack(spacing: 16) {
            RingView(progress: vm.ringProgress, size: 92, lineWidth: 9, label: vm.ringLabel, subLabel: "done")
            VStack(alignment: .leading, spacing: 4) {
                if vm.hasTitle { SectionLabel(vm.dayLabel) }
                Text(vm.heroTitle)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Theme.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 18) {
                    stat("\(vm.exercises.count)", "exercises")
                    stat("\(vm.totalSets)", "sets")
                    if vm.prCount > 0 {
                        stat("\(vm.prCount)", "PR to beat", color: Theme.gold)
                    } else {
                        stat("\(vm.toProgressCount)", "to progress", color: Theme.green)
                    }
                }
                .padding(.top, 4)
            }
        }
        .card(padding: 16)
    }

    private func stat(_ value: String, _ caption: String, color: Color = Theme.text) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: 18, weight: .bold)).foregroundColor(color)
            Text(caption).font(.system(size: 10)).foregroundColor(Theme.muted)
        }
    }
}

private struct WorkoutExerciseCard: View {
    @ObservedObject var vm: WorkoutViewModel
    let exercise: WorkoutExercise

    var body: some View {
        HStack(spacing: 8) {
            RingView(progress: vm.ringProgress(exercise), size: 40, lineWidth: 5, label: vm.ringLabel(exercise))
            VStack(alignment: .leading, spacing: 3) {
                Text(exercise.name)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundColor(Theme.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(vm.meta(exercise)).font(.system(size: 12)).foregroundColor(Theme.muted).lineLimit(1)
                if let hr = vm.exerciseHrById[exercise.exerciseId], let avg = hr.avgHr, let peak = hr.peakHr {
                    Text("♥ Avg \(avg) / Peak \(peak) bpm")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.green)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            SparklineView(values: exercise.sparkline, width: 38, height: 26)
            VStack(alignment: .trailing, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(exercise.workingWeight.map { Format.number($0) } ?? "–")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Theme.text)
                    if exercise.workingWeight != nil {
                        Text("kg").font(.system(size: 11)).foregroundColor(Theme.muted)
                    }
                }
                WorkoutBadgePill(badge: vm.badge(exercise))
            }
            .fixedSize()
        }
        .card(padding: 12)
        .contentShape(Rectangle())
    }
}

private struct WorkoutBadgePill: View {
    let badge: WorkoutViewModel.Badge

    var body: some View {
        switch badge.tone {
        case .green: Pill(text: badge.text, tone: .green)
        case .amber: Pill(text: badge.text, tone: .amber)
        case .grey: Pill(text: badge.text, tone: .grey)
        case .gold: Pill(text: badge.text, tone: .gold)
        }
    }
}
