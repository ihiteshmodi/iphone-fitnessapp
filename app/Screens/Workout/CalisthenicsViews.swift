import FitnessCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Workout Day Calisthenics Slot Card

struct CalisthenicsSlotCardView: View {
    let card: CalisthenicsWorkoutCard
    let onTap: () -> Void

    var body: some View {
        let reqSets = max(1, card.activeSubStep.gateSpec.requiredSets)
        let ringFrac = min(1.0, Double(card.setsLoggedToday) / Double(reqSets))

        Button(action: onTap) {
            HStack(spacing: 12) {
                RingView(
                    progress: card.isDoneToday ? 1.0 : max(0.06, ringFrac),
                    size: 46,
                    lineWidth: 4.5,
                    label: "\(card.setsLoggedToday)/\(reqSets)",
                    color: card.isDoneToday ? Theme.green : Theme.greenSoft
                )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Pill(text: "CALISTHENICS", tone: .green)
                        Pill(text: card.slot, tone: .grey)
                        if card.tendonSafetyLock {
                            Pill(text: "🔒 Tendon Lock", tone: .amber)
                        }
                    }

                    Text(card.activeSubStep.name)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Theme.text)
                        .multilineTextAlignment(.leading)

                    Text("\(card.nodeName) · Step \(card.activeSubStep.step)/\(card.totalSteps)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        Text("Rx: \(card.activeSubStep.prescription)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.greenSoft)
                        Text("· Gate: \(card.activeSubStep.gate)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.gold)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Theme.muted)
            }
            .card(padding: 13, highlighted: card.isDoneToday)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("calisthenics-slot-card-\(card.nodeId)")
    }
}

// MARK: - Step Logging + Gate Graduation + Progression Chart Sheet

struct CalisthenicsStepLogSheet: View {
    let nodeId: String
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession
    @Environment(\.dismiss) private var dismiss

    @State private var node: CalisthenicsNode?
    @State private var setValues: [Int] = [5, 5, 5]
    @State private var draftReady = false
    @State private var cleanForm = true
    @State private var tendonPainFree = true
    @State private var notes = ""
    @State private var history: [CalisthenicsProgressionPoint] = []
    @State private var outcomeBanner: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let n = node, let activeStep = n.currentSubStep {
                        headerCard(node: n, step: activeStep)
                        if let outcomeBanner {
                            Text(outcomeBanner)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(Theme.onGreen)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Theme.green)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .accessibilityIdentifier("calisthenics-graduation-banner")
                        }
                        loggingCard(node: n, step: activeStep)
                        if history.count >= 2 {
                            progressionChartCard(node: n)
                        } else if let only = history.first {
                            VStack(alignment: .leading, spacing: 4) {
                                SectionLabel("Progression History")
                                Text("Latest session (\(only.dateLabel)): \(only.summaryBadge). Log one more session to plot your progression line.")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(Theme.muted)
                            }
                            .card()
                        }
                        allSubStepsChecklist(node: n)
                    }
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("Log Skill Step")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("calisthenics-log-done")
                }
            }
            .onAppear(perform: reload)
            .onChange(of: setValues) { _ in saveDraft() }
            .errorAlert($errorMessage)
        }
    }

    private func headerCard(node: CalisthenicsNode, step: CalisthenicsSubStep) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Pill(text: "CALISTHENICS", tone: .green)
                Pill(text: node.status.title, tone: node.status == .mastered ? .gold : .green)
                if node.tendonSafetyLock {
                    Pill(text: "🔒 Tendon Safety Lock", tone: .amber)
                }
                Spacer()
            }
            Text(node.name)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Theme.text)
            Text("Active Step \(step.step) of \(node.subSteps.count) · \(step.name)")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Theme.green)
            HStack(spacing: 10) {
                Text("Prescription: \(step.prescription)")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Theme.text)
                Spacer()
                Text("Gate: \(step.gate)")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(Theme.gold)
            }
        }
        .card()
    }

    private func loggingCard(node: CalisthenicsNode, step: CalisthenicsSubStep) -> some View {
        let unitLabel = step.gateSpec.metricKind.unitLabel
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel("Log Sets (\(unitLabel))")
                Spacer()
                HStack(spacing: 8) {
                    Button("− Set") {
                        if setValues.count > 1 { setValues.removeLast() }
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(setValues.count > 1 ? Theme.green : Theme.muted)
                    Button("+ Set") {
                        setValues.append(setValues.last ?? step.gateSpec.targetValue)
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Theme.green)
                }
            }

            ForEach(Array(setValues.enumerated()), id: \.offset) { idx, val in
                HStack {
                    Text("Set \(idx + 1)")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Spacer()
                    HStack(spacing: 12) {
                        HoldRepeatButton { if idx < setValues.count { setValues[idx] = max(0, setValues[idx] - 1) } } label: {
                            Text("−")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(Theme.green)
                                .frame(width: 32, height: 32)
                                .background(Theme.card2)
                                .clipShape(Circle())
                        }
                        .accessibilityIdentifier("calisthenics-set-\(idx + 1)-minus")

                        Text("\(val) \(unitLabel)")
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundColor(val >= step.gateSpec.targetValue ? Theme.green : Theme.text)
                            .frame(minWidth: 74, alignment: .center)

                        HoldRepeatButton { if idx < setValues.count { setValues[idx] += 1 } } label: {
                            Text("+")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(Theme.green)
                                .frame(width: 32, height: 32)
                                .background(Theme.card2)
                                .clipShape(Circle())
                        }
                        .accessibilityIdentifier("calisthenics-set-\(idx + 1)-plus")
                    }
                }
            }

            Divider().overlay(Theme.line)

            Toggle("Clean form on every rep / hold", isOn: $cleanForm)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundColor(Theme.text)
                .tint(Theme.green)
                .accessibilityIdentifier("calisthenics-clean-form-toggle")

            if node.tendonSafetyLock {
                Toggle("Tendon safety check: zero elbow, bicep, or wrist pain", isOn: $tendonPainFree)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(tendonPainFree ? Theme.amber : Theme.red)
                    .tint(Theme.amber)
                    .accessibilityIdentifier("calisthenics-tendon-safe-toggle")
            }

            TextField("Optional session note", text: $notes)
                .font(.system(size: 13))
                .foregroundColor(Theme.text)
                .padding(10)
                .background(Theme.card2)
                .clipShape(RoundedRectangle(cornerRadius: 10))

            Button("Save Skill Sets & Check Gate") {
                saveSession()
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("calisthenics-save-sets-button")
        }
        .card()
    }

    private func progressionChartCard(node: CalisthenicsNode) -> some View {
        let pts = history.map { p in
            ChartPoint(
                label: p.dateLabel,
                value: p.compositeProgressScore,
                series: "Skill Level",
                caption: "S\(p.step)·\(p.bestValue)\(p.metricKind.unitLabel)"
            )
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel("Skill Progression (Step Level + Reps / Hold)")
                Spacer()
                Pill(text: "Bodyweight · No kg penalty", tone: .green)
            }
            TrendChart(points: pts, height: 146, seriesColors: ["Skill Level": Theme.green])
            if let latest = history.last {
                Text("Latest: \(latest.summaryBadge) on \(latest.dateLabel)")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calisthenics-progression-chart")
    }

    private func allSubStepsChecklist(node: CalisthenicsNode) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("All Sub-Steps (\(node.subSteps.count))")
            ForEach(node.subSteps) { s in
                let isActive = (s.step == node.activeStep && !node.mastered)
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: s.completed ? "checkmark.circle.fill" : (isActive ? "target" : "circle"))
                        .foregroundColor(s.completed ? Theme.green : (isActive ? Theme.gold : Theme.muted))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Step \(s.step) · \(s.name)")
                            .font(.system(size: 13, weight: isActive ? .bold : .semibold))
                            .foregroundColor(isActive ? Theme.text : (s.completed ? Theme.greenSoft : Theme.muted))
                        Text("Rx \(s.prescription) · Gate \(s.gate)")
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.muted)
                    }
                    Spacer()
                }
                .padding(.vertical, 3)
            }
        }
        .card()
    }

    private func reload() {
        node = try? services.calisthenics.node(id: nodeId)
        history = (try? services.calisthenics.progressionHistory(nodeId: nodeId)) ?? []
        if let step = node?.currentSubStep {
            let count = max(1, step.gateSpec.requiredSets)
            // Edited but unsaved values come back after leaving the screen or locking the phone.
            setValues = (try? services.calisthenics.draft(nodeId: nodeId, step: step.step)) ?? Array(repeating: step.gateSpec.targetValue, count: count)
            draftReady = true
        }
    }

    private func saveDraft() {
        guard draftReady, let step = node?.currentSubStep,
              setValues != Array(repeating: step.gateSpec.targetValue, count: max(1, step.gateSpec.requiredSets)) else { return }
        try? services.calisthenics.saveDraft(nodeId: nodeId, step: step.step, setValues: setValues)
    }

    private func saveSession() {
        do {
            let today = services.clock.today()
            let nowTs = services.clock.nowEpochSec() ?? Int64(Date().timeIntervalSince1970)
            let out = try services.calisthenics.logStepSession(
                nodeId: nodeId,
                performedOn: today,
                setValues: setValues,
                cleanForm: cleanForm,
                tendonPainFree: tendonPainFree,
                loggedAtTs: nowTs,
                notes: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes
            )
            if out.masteredNode {
                let unlockedNote = out.newlyUnlockedNodeIds.isEmpty ? "" : " · Unlocked \(out.newlyUnlockedNodeIds.joined(separator: ", "))!"
                outcomeBanner = "★ Node Mastered!\(unlockedNote)"
            } else if out.graduatedStep {
                outcomeBanner = "✓ Gate passed! Advanced to Step \(out.newActiveStep)."
            } else {
                outcomeBanner = "Logged sets ✓ (Complete gate with clean form\(node?.tendonSafetyLock == true ? " & zero tendon pain" : "") to advance)."
            }
            notes = ""
            reload()
            session.didChange()
        } catch {
            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }
}

// MARK: - Full Calisthenics Skill Tree & In-App DAG Editor Screen

struct CalisthenicsSkillTreeView: View {
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession

    @State private var pipelines: [CalisthenicsPipeline] = []
    @State private var planDays: [PlanDay] = []
    @State private var loggingNodeId: String?
    @State private var editingNode: CalisthenicsNode?
    @State private var addingNodePipelineId: String?
    @State private var showingAddPipeline = false
    @State private var newPipelineName = ""
    @State private var sharedJsonURL: URL?
    @State private var importingJson = false
    @State private var statusBanner: String?
    @State private var errorMessage: String?

    private struct IdentifiableNodeId: Identifiable {
        let id: String
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                topActionsCard
                if let statusBanner {
                    Text(statusBanner)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(Theme.green)
                        .padding(.horizontal, 4)
                        .accessibilityIdentifier("calisthenics-tree-banner")
                }
                ForEach(pipelines) { pipeline in
                    pipelineSection(pipeline)
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Calisthenics Skill Tree")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear(perform: reload)
        .sheet(item: Binding(
            get: { loggingNodeId.map(IdentifiableNodeId.init) },
            set: { loggingNodeId = $0?.id }
        ), onDismiss: reload) { item in
            CalisthenicsStepLogSheet(nodeId: item.id)
        }
        .sheet(item: $editingNode, onDismiss: {
            reload()
            session.didChange()
        }) { node in
            CalisthenicsNodeEditorSheet(
                existing: node,
                pipelineId: node.pipelineId,
                allNodeIds: pipelines.flatMap(\.nodes).map(\.nodeId),
                planDays: planDays
            )
        }
        .sheet(item: Binding(
            get: { addingNodePipelineId.map(IdentifiableNodeId.init) },
            set: { addingNodePipelineId = $0?.id }
        ), onDismiss: {
            reload()
            session.didChange()
        }) { pItem in
            CalisthenicsNodeEditorSheet(
                existing: nil,
                pipelineId: pItem.id,
                allNodeIds: pipelines.flatMap(\.nodes).map(\.nodeId),
                planDays: planDays
            )
        }
        .sheet(isPresented: Binding(get: { sharedJsonURL != nil }, set: { if !$0 { sharedJsonURL = nil } })) {
            if let sharedJsonURL { ShareSheet(items: [sharedJsonURL]) }
        }
        .fileImporter(isPresented: $importingJson, allowedContentTypes: [.json, .plainText, .data], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let summary = try services.calisthenics.importJSON(data, preserveProgress: true)
                statusBanner = "Imported \(summary.pipelinesUpserted) pipelines & \(summary.nodesUpserted) skill nodes ✓"
                reload()
                session.didChange()
            } catch {
                errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
            }
        }
        .alert("New Skill Pipeline", isPresented: $showingAddPipeline) {
            TextField("Pipeline name (e.g. Back Lever)", text: $newPipelineName)
            Button("Add") {
                do {
                    try services.calisthenics.upsertPipeline(id: "", name: newPipelineName)
                    newPipelineName = ""
                    reload()
                    session.didChange()
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            Button("Cancel", role: .cancel) { newPipelineName = "" }
        }
        .errorAlert($errorMessage)
        .accessibilityIdentifier("calisthenics-skill-tree-screen")
    }

    private var topActionsCard: some View {
        let allNodes = pipelines.flatMap(\.nodes)
        let masteredCnt = allNodes.filter { $0.status == .mastered }.count
        let unlockedCnt = allNodes.filter { $0.status == .unlocked }.count

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel("\(pipelines.count) Pipelines · \(allNodes.count) Skill Nodes")
                Spacer()
                Pill(text: "\(unlockedCnt) Active · \(masteredCnt) Mastered", tone: .green)
            }
            Text("Inspect prerequisites, manually unlock or override any step, customize prescriptions/gates/slots or workout days, add new skills, and export/import JSON.")
                .font(.system(size: 12))
                .foregroundColor(Theme.muted)

            HStack(spacing: 8) {
                Button("Export JSON") {
                    do {
                        let data = try services.calisthenics.exportJSON()
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent("calisthenics_pipelines.json")
                        try data.write(to: url, options: .atomic)
                        sharedJsonURL = url
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                .buttonStyle(CompactButtonStyle())
                .accessibilityIdentifier("calisthenics-export-json-button")

                Button("Import JSON") {
                    importingJson = true
                }
                .buttonStyle(CompactButtonStyle(ghost: true))
                .accessibilityIdentifier("calisthenics-import-json-button")

                Spacer(minLength: 4)

                Button("+ Pipeline") {
                    showingAddPipeline = true
                }
                .buttonStyle(CompactButtonStyle(ghost: true))
                .accessibilityIdentifier("calisthenics-add-pipeline-button")
            }
        }
        .card()
    }

    private func pipelineSection(_ pipeline: CalisthenicsPipeline) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(pipeline.name)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(Theme.text)
                Spacer()
                Button("+ Skill Node") {
                    addingNodePipelineId = pipeline.id
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Theme.green)
                .buttonStyle(.plain)
                .accessibilityIdentifier("calisthenics-add-node-\(pipeline.id)")
            }

            ForEach(pipeline.nodes) { node in
                nodeRow(node)
            }
        }
    }

    private func nodeRow(_ node: CalisthenicsNode) -> some View {
        let tone: Pill.Tone = node.status == .mastered ? .gold : (node.status == .unlocked ? .green : .grey)
        let activeSub = node.currentSubStep

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Pill(text: node.status.title.uppercased(), tone: tone)
                        Pill(text: node.slot, tone: .grey)
                        if node.tendonSafetyLock {
                            Pill(text: "🔒 Tendon Lock", tone: .amber)
                        }
                    }
                    Text(node.name)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Theme.text)
                }
                Spacer()
                Text("Step \(node.activeStep)/\(max(1, node.subSteps.count))")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.green)
            }

            if !node.unlockedBy.isEmpty {
                Text("Unlocked by: \(node.unlockedBy.joined(separator: " + "))")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
            }

            if let sub = activeSub {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Current: \(sub.name)")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Text("Prescription: \(sub.prescription) · Gate: \(sub.gate)")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.greenSoft)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card2)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if node.status != .locked {
                        Button("Log Sets") { loggingNodeId = node.nodeId }
                            .buttonStyle(CompactButtonStyle())
                            .accessibilityIdentifier("calisthenics-log-btn-\(node.nodeId)")
                    } else {
                        Button("Unlock Now") {
                            try? services.calisthenics.setManualUnlock(nodeId: node.nodeId, unlocked: true)
                            reload()
                            session.didChange()
                        }
                        .buttonStyle(CompactButtonStyle())
                        .accessibilityIdentifier("calisthenics-unlock-btn-\(node.nodeId)")
                    }

                    Button("Edit / Steps") {
                        editingNode = node
                    }
                    .buttonStyle(CompactButtonStyle(ghost: true))
                    .accessibilityIdentifier("calisthenics-edit-btn-\(node.nodeId)")

                    if !node.mastered {
                        if node.activeStep < node.subSteps.count {
                            Button("Next Step ›") {
                                try? services.calisthenics.overrideNodeProgress(
                                    nodeId: node.nodeId,
                                    activeStep: node.activeStep + 1,
                                    mastered: false
                                )
                                reload()
                                session.didChange()
                            }
                            .buttonStyle(CompactButtonStyle(ghost: true))
                        }
                        Button("Mark Mastered ★") {
                            try? services.calisthenics.overrideNodeProgress(
                                nodeId: node.nodeId,
                                activeStep: max(1, node.subSteps.count),
                                mastered: true
                            )
                            reload()
                            session.didChange()
                        }
                        .buttonStyle(CompactButtonStyle(ghost: true))
                        .accessibilityIdentifier("calisthenics-master-btn-\(node.nodeId)")
                    } else {
                        Button("Reopen Step 1") {
                            try? services.calisthenics.overrideNodeProgress(nodeId: node.nodeId, activeStep: 1, mastered: false)
                            reload()
                            session.didChange()
                        }
                        .buttonStyle(CompactButtonStyle(ghost: true))
                    }
                }
            }
        }
        .card(padding: 13, highlighted: node.status == .unlocked)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calisthenics-tree-node-\(node.nodeId)")
    }

    private func reload() {
        var loaded = (try? services.calisthenics.pipelines()) ?? []
        if loaded.isEmpty,
           let seedUrl = Bundle.main.url(forResource: "calisthenics_pipelines", withExtension: "json"),
           let data = try? Data(contentsOf: seedUrl) {
            _ = try? services.calisthenics.importJSON(data, preserveProgress: true)
            loaded = (try? services.calisthenics.pipelines()) ?? []
        }
        pipelines = loaded
        planDays = (try? services.workout.days()) ?? []
    }
}

// MARK: - In-App Skill Node, Slot, Workout Day & Sub-Step Editor Sheet

struct CalisthenicsNodeEditorSheet: View {
    let existing: CalisthenicsNode?
    let pipelineId: String
    let allNodeIds: [String]
    let planDays: [PlanDay]

    @EnvironmentObject private var services: Services
    @Environment(\.dismiss) private var dismiss

    @State private var nodeId = ""
    @State private var name = ""
    @State private var slot = "mon_post"
    @State private var tendonSafetyLock = false
    @State private var unlockedByCsv = ""
    @State private var useCustomDays = false
    @State private var selectedDayIds: Set<Int> = []
    @State private var stepDrafts: [CalisthenicsSubStepDraft] = []
    @State private var errorMessage: String?

    private static let presetSlots = ["mon_wed_bridge", "mon_bridge", "mon_post", "wed_post", "fri_post", "all_days"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Skill Node & Slot") {
                    TextField("Skill Name (e.g. Back Lever)", text: $name)
                        .accessibilityIdentifier("calisthenics-node-name-field")
                    if existing == nil {
                        TextField("Optional Node ID (auto-generated if blank)", text: $nodeId)
                    }
                    Picker("Slot Preset", selection: $slot) {
                        ForEach(Self.presetSlots, id: \.self) { s in
                            Text(s).tag(s)
                        }
                        if !Self.presetSlots.contains(slot) {
                            Text(slot).tag(slot)
                        }
                    }
                    TextField("Or type custom slot key", text: $slot)
                    Toggle("Tendon Safety Lock (straight-arm guard)", isOn: $tendonSafetyLock)
                    TextField("Prerequisite node IDs (comma-separated)", text: $unlockedByCsv)
                }

                if !planDays.isEmpty {
                    Section("Workout Day Binding") {
                        Toggle("Bind to specific Workout Plan Days", isOn: $useCustomDays)
                        if useCustomDays {
                            ForEach(planDays) { d in
                                Toggle(d.label, isOn: Binding(
                                    get: { selectedDayIds.contains(d.id) },
                                    set: { on in
                                        if on { selectedDayIds.insert(d.id) } else { selectedDayIds.remove(d.id) }
                                    }
                                ))
                            }
                        } else {
                            Text("Uses automatic slot mapping (\(slot)) across Monday / Wednesday / Friday workout days.")
                                .font(.system(size: 12))
                                .foregroundColor(Theme.muted)
                        }
                    }
                }

                Section("Sub-Steps (\(stepDrafts.count)) · Prescription & Gate") {
                    ForEach($stepDrafts, id: \.step) { $draft in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Step \(draft.step)").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.green)
                            TextField("Step name", text: $draft.name)
                            HStack {
                                TextField("Prescription (e.g. 3x8 reps)", text: $draft.prescription)
                                TextField("Gate (e.g. 3x8 reps)", text: $draft.gate)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { offsets in
                        stepDrafts.remove(atOffsets: offsets)
                        for idx in stepDrafts.indices {
                            stepDrafts[idx].step = idx + 1
                        }
                    }

                    Button("+ Add Sub-Step") {
                        let nextNum = stepDrafts.count + 1
                        stepDrafts.append(CalisthenicsSubStepDraft(
                            step: nextNum,
                            name: "Step \(nextNum)",
                            prescription: "3x5 reps",
                            gate: "3x5 reps"
                        ))
                    }
                    .foregroundColor(Theme.green)
                    .accessibilityIdentifier("calisthenics-editor-add-step")
                }

                if let existing {
                    Section {
                        Button("Delete Skill Node", role: .destructive) {
                            try? services.calisthenics.deleteNode(nodeId: existing.nodeId)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(existing == nil ? "New Skill Node" : "Edit Skill Node")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .accessibilityIdentifier("calisthenics-editor-save")
                }
            }
            .onAppear(perform: populate)
            .errorAlert($errorMessage)
        }
    }

    private func populate() {
        guard let ex = existing else {
            if stepDrafts.isEmpty {
                stepDrafts = [CalisthenicsSubStepDraft(step: 1, name: "Step 1 Foundation", prescription: "3x5 reps", gate: "3x5 reps")]
            }
            return
        }
        nodeId = ex.nodeId
        name = ex.name
        slot = ex.slot
        tendonSafetyLock = ex.tendonSafetyLock
        unlockedByCsv = ex.unlockedBy.joined(separator: ", ")
        if let days = ex.assignedDayIds, !days.isEmpty {
            useCustomDays = true
            selectedDayIds = Set(days)
        }
        stepDrafts = ex.subSteps.map {
            CalisthenicsSubStepDraft(step: $0.step, name: $0.name, prescription: $0.prescription, gate: $0.gate)
        }
    }

    private func save() {
        do {
            let prereqs = unlockedByCsv
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            try services.calisthenics.upsertNode(
                nodeId: existing?.nodeId ?? nodeId,
                pipelineId: pipelineId,
                name: name,
                slot: slot,
                unlockedBy: prereqs,
                nextNodes: existing?.nextNodes ?? [],
                tendonSafetyLock: tendonSafetyLock,
                assignedDayIds: useCustomDays ? Array(selectedDayIds).sorted() : nil,
                subSteps: stepDrafts
            )
            dismiss()
        } catch {
            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }
}
