import Charts
import FitnessCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class LabsModel: ObservableObject {
    @Published private(set) var dashboard: LabDashboard?
    @Published private(set) var draws: [LabDraw] = []
    @Published private(set) var resultCounts: [Int: Int] = [:]
    @Published private(set) var validityCounts: [Int: Int] = [:]
    @Published private(set) var doctorItems: [Insight] = []
    @Published private(set) var activePatterns: [LabPatternMatch] = []
    @Published private(set) var simplePatterns: [LabSimplePatternMatch] = []
    @Published private(set) var discordances: [LabDiscordanceAlert] = []
    @Published private(set) var reverseGeneticRecommendations: [LabReverseGeneticRecommendation] = []
    @Published private(set) var genotypes: [GenotypeEntry] = []
    @Published private(set) var coreSummary: CoreBloodworkSummary?
    @Published private(set) var preferences: LabPreferences?
    @Published private(set) var profiles: [LabProfile] = []
    @Published private(set) var activeProfile: LabProfile = LabProfile(id: LabProfileService.defaultProfileID, name: "Hitesh", isDefault: true)
    @Published var errorMessage: String?

    let services: Services
    let catalogue: LabCatalogue
    let draw: LabDrawService
    let profileService: LabProfileService

    init(services: Services, catalogue: LabCatalogue) {
        self.services = services
        self.catalogue = catalogue
        draw = LabDrawService(services.db, catalogue: catalogue)
        profileService = LabProfileService(services.db)
    }

    var today: ISODate { services.clock.today() }
    var sex: LabSex { preferences?.sex ?? .male }
    var showDrugNotes: Bool { preferences?.showDrugNotes ?? false }
    var assayContext: LabAssayContext { preferences.map { LabAssayContext(preferences: $0) } ?? LabAssayContext(sex: sex) }

    func selectProfile(_ id: String) {
        do {
            try profileService.setActiveProfile(id)
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func load() {
        do {
            profiles = (try? profileService.profiles()) ?? []
            activeProfile = (try? profileService.activeProfile()) ?? activeProfile
            let prefs = try services.labSettings.load()
            preferences = prefs
            genotypes = (try? services.genetics?.entries()) ?? []
            dashboard = try LabDashboard.build(catalogue: catalogue, db: services.db, today: today)
            coreSummary = try CoreBloodworkGuide.summarize(catalogue: catalogue, draws: draw, sex: prefs.sex, today: today)
            draws = try draw.draws()
            var counts: [Int: Int] = [:]
            var vCounts: [Int: Int] = [:]
            for item in draws {
                let res = try draw.results(inDraw: item.id)
                counts[item.id] = res.count
                vCounts[item.id] = res.reduce(0) { sum, r in
                    guard let m = catalogue.marker(r.markerID) else { return sum }
                    let w = LabValidityGate.evaluate(result: r, marker: m, draw: item.draft,
                                                     sameDrawResults: res, catalogue: catalogue, sex: prefs.sex)
                    return sum + (w.isEmpty ? 0 : 1)
                }
            }
            resultCounts = counts
            validityCounts = vCounts
            doctorItems = try services.insights.labs(on: today).filter {
                $0.severity == .fix && ($0.ruleID.hasPrefix("lab-doctor") || $0.ruleID.hasPrefix("lab-gene"))
            }
            activePatterns = dashboard?.snapshot.activePatterns ?? []
            simplePatterns = dashboard?.snapshot.simplePatterns ?? []
            discordances = dashboard?.snapshot.discordances ?? []
            reverseGeneticRecommendations = GeneticsModifierEvaluator.evaluateReverseTriggers(
                catalogue: catalogue, db: services.db, today: today, genotypes: genotypes,
                preferences: prefs, latestResults: dashboard?.snapshot.testedRows.map(\.result) ?? [])
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Which markers got better or worse in `range`, read the same way as on the marker page.
    func changes(_ range: LabChangeRange) -> LabChanges? {
        let prefs = preferences ?? LabPreferences(sex: sex, showDrugNotes: showDrugNotes)
        let overrides = Dictionary(((try? services.markerOverrides.overrides()) ?? []).map { ($0.markerID, $0) },
                                   uniquingKeysWith: { first, _ in first })
        return try? LabChanges.build(range: range, catalogue: catalogue, draws: draw, preferences: prefs,
                                     genotypes: genotypes, overrides: overrides)
    }

    func confirmSex(_ chosen: LabSex) {
        do {
            try services.labSettings.setSex(chosen)
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func dismiss(_ item: Insight) {
        do {
            try services.insights.dismiss(item)
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Opens Blood Labs from the Body tab; hidden when the build has no catalogue.
struct LabsEntryCard: View {
    @EnvironmentObject private var services: Services

    var body: some View {
        if let catalogue = services.labCatalogue {
            NavigationLink { LabsView(services: services, catalogue: catalogue) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Bloodwork").font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.text)
                        Text("Results, biological age, what to order next, genetics")
                            .font(.system(size: 12)).foregroundColor(Theme.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundColor(Theme.muted)
                }
                .card()
            }
            .accessibilityIdentifier("labs-entry")
        }
    }
}

/// Blood Labs: doctor alerts first, then the guided core checklist, dashboard, biological age, heart, hormones and every draw.
struct LabsView: View {
    @StateObject private var model: LabsModel
    @State private var addingDraw = false
    @State private var editingSettings = false
    @State private var editingContext = false
    @State private var showingGuide = false
    @State private var showingJsonInserter = false
    @State private var managingProfiles = false
    @State private var exportURL: URL?

    init(services: Services, catalogue: LabCatalogue) {
        _model = StateObject(wrappedValue: LabsModel(services: services, catalogue: catalogue))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                profileBar
                if model.preferences?.isSexConfirmed == false { sexConfirmationCard }
                ForEach(model.doctorItems) { doctorBanner($0) }
                HowBloodworkWorksCard()
                if let coreSummary = model.coreSummary {
                    CoreBloodworkPendingCard(summary: coreSummary)
                }
                actions
                if !model.reverseGeneticRecommendations.isEmpty { reverseGeneticsSection }
                if !model.activePatterns.isEmpty { activePatternsSection }
                if !model.discordances.isEmpty || !model.simplePatterns.isEmpty { discordancesSection }
                if let dashboard = model.dashboard {
                    biologicalAgeCard(dashboard.biologicalAge, from: dashboard.biologicalAgeDraw)
                    if !dashboard.systems.isEmpty { systemsSection(dashboard.systems) }
                    heartCard(dashboard.heart)
                    hormonesSection(dashboard.hormones.filter { !$0.points.isEmpty })
                }
                drawsSection
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Bloodwork")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 14) {
                    Button { showingGuide = true } label: { Image(systemName: "questionmark.circle") }
                        .accessibilityLabel("How Bloodwork Works")
                        .accessibilityIdentifier("labs-guide-button")
                    Button(action: export) { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("Export labs for AI review")
                        .accessibilityIdentifier("labs-export-button")
                    Button { editingSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityIdentifier("labs-settings-button")
                }
            }
        }
        .sheet(isPresented: Binding(get: { exportURL != nil }, set: { if !$0 { exportURL = nil } })) {
            if let exportURL { ShareSheet(items: [exportURL]) }
        }
        .onAppear { model.load() }
        .sheet(isPresented: $addingDraw, onDismiss: model.load) {
            AddDrawSheet(catalogue: model.catalogue, draws: model.draw, sex: model.sex, today: model.today)
        }
        .sheet(isPresented: $editingSettings, onDismiss: model.load) {
            LabsSettingsSheet(settings: model.services.labSettings, db: model.services.db, catalogue: model.catalogue)
        }
        .sheet(isPresented: $editingContext, onDismiss: model.load) {
            LabClinicalContextSheet(settings: model.services.labSettings)
        }
        .sheet(isPresented: $showingGuide) {
            BloodworkGuideSheet()
        }
        .sheet(isPresented: $showingJsonInserter, onDismiss: model.load) {
            LabJsonInserterSheet(db: model.services.db, catalogue: model.catalogue, today: model.today)
        }
        .sheet(isPresented: $managingProfiles, onDismiss: model.load) {
            LabProfilesSheet(db: model.services.db)
        }
        .errorAlert($model.errorMessage)
    }

    private var profileBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.2.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.green)
            Menu {
                ForEach(model.profiles) { profile in
                    Button {
                        model.selectProfile(profile.id)
                    } label: {
                        HStack {
                            Text("\(profile.name) (\(profile.sex == .female ? "Female" : "Male"))")
                            if profile.id == model.activeProfile.id {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
                Divider()
                Button {
                    managingProfiles = true
                } label: {
                    Label("Manage / Add Profiles…", systemImage: "person.badge.plus")
                }
            } label: {
                HStack(spacing: 6) {
                    Text(model.activeProfile.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Theme.text)
                    Text("· \(model.activeProfile.sex == .female ? "Female" : "Male")")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.muted)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Theme.green)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Theme.card2)
                .clipShape(Capsule())
            }
            .accessibilityIdentifier("labs-profile-picker")

            Spacer()

            Button("+ Profile") {
                managingProfiles = true
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(Theme.green)
            .accessibilityIdentifier("labs-manage-profiles-button")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Theme.card)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var sexConfirmationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Confirm profile")
            Text("Choose your sex so reference ranges, panels, and prep checklists match you.")
                .font(.system(size: 13)).foregroundColor(Theme.text).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Male") { model.confirmSex(.male) }
                    .buttonStyle(CompactButtonStyle())
                    .accessibilityIdentifier("labs-confirm-male")
                Button("Female") { model.confirmSex(.female) }
                    .buttonStyle(CompactButtonStyle(ghost: true))
                    .accessibilityIdentifier("labs-confirm-female")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(highlighted: true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("labs-sex-confirm-card")
    }

    private var reverseGeneticsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Conditional genetic tests warranted")
            ForEach(model.reverseGeneticRecommendations) { rec in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(rec.geneName).font(.system(size: 14, weight: .semibold))
                            .foregroundColor(rec.isSafetyGate ? Theme.red : Theme.amber)
                        Spacer()
                        if rec.requiresClinicalGradeAssay {
                            Pill(text: "Clinical-grade lab", tone: .red)
                        }
                    }
                    Text(rec.triggerSummary).font(.system(size: 12, weight: .medium)).foregroundColor(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(rec.rationale).font(.system(size: 12)).foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if let guardrail = rec.guardrailWarning {
                        Text("⚠️ \(guardrail)").font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.amber)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityIdentifier("labs-reverse-genetics-card")
    }

    private var activePatternsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Active patterns (latest draw)")
            ForEach(model.activePatterns) { match in
                NavigationLink { PatternDetailView(match: match, showDrugNotes: model.showDrugNotes) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(match.name).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                            if !match.matchedPhenotypes.isEmpty {
                                Text(match.matchedPhenotypes.map(\.name).joined(separator: " · "))
                                    .font(.system(size: 12)).foregroundColor(Theme.amber).multilineTextAlignment(.leading)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(Theme.muted)
                    }
                }
                .accessibilityIdentifier("labs-pattern-\(match.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var discordancesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Cross-marker checks (latest values)")
            ForEach(model.discordances) { disc in
                VStack(alignment: .leading, spacing: 2) {
                    Text(disc.title).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.amber)
                    Text(disc.detail).font(.system(size: 12)).foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(model.simplePatterns) { item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.system(size: 13, weight: .semibold))
                        .foregroundColor(item.isUrgentDoctor ? Theme.red : Theme.amber)
                    Text("\(item.contributingSummary) — \(item.detail)")
                        .font(.system(size: 12)).foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// Writes every draw and open item to labs-review-<date>.md for the labs-review skill.
    private func export() {
        do {
            let text = try LabsReviewService(model.services.db, catalogue: model.catalogue)
                .markdown(on: model.today, insights: try model.services.insights.labs(on: model.today))
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("labs-review-\(model.today.string).md")
            try text.write(to: url, atomically: true, encoding: .utf8)
            exportURL = url
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }

    private func doctorBanner(_ item: Insight) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "cross.case.fill").foregroundColor(Theme.red)
                Text(item.title).font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.red)
            }
            Text(item.detail).font(.system(size: 13)).foregroundColor(Theme.text).fixedSize(horizontal: false, vertical: true)
            Button("Dismiss") { model.dismiss(item) }
                .buttonStyle(CompactButtonStyle())
                .accessibilityIdentifier("labs-doctor-dismiss")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(highlighted: true)
        .accessibilityIdentifier("labs-doctor-banner")
    }

    private var actions: some View {
        let testedCount = model.dashboard?.snapshot.testedRows.count ?? 0
        return VStack(spacing: 8) {
            Button("+ Add a draw") { addingDraw = true }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("labs-add-draw")
            NavigationLink {
                BloodworkDashboardView(model: model)
            } label: {
                HStack {
                    Image(systemName: "chart.bar.doc.horizontal")
                    Text(testedCount > 0 ? "Dashboard · \(testedCount) tested markers & interpretations" : "Dashboard · tested markers & interpretations")
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 12))
                }
            }
            .buttonStyle(PrimaryButtonStyle(ghost: true))
            .font(.system(size: 13, weight: .semibold))
            .accessibilityIdentifier("labs-open-dashboard")
            HStack(spacing: 8) {
                NavigationLink("Plan draw") {
                    PlanDrawView(catalogue: model.catalogue, draws: model.draw, sex: model.sex,
                                 genetics: model.services.genetics, showDrugNotes: model.showDrugNotes,
                                 assayContext: model.assayContext, today: model.today)
                }
                .accessibilityIdentifier("labs-plan-draw")
                NavigationLink("Markers") { MarkerLibraryView(model: model) }
                    .accessibilityIdentifier("labs-marker-library")
                NavigationLink("Genetics") {
                    GeneticsView(catalogue: model.catalogue, services: model.services, labsModel: model)
                }
                .accessibilityIdentifier("labs-genetics")
                Button("TRT & Rx") { editingContext = true }
                    .accessibilityIdentifier("labs-open-context-sheet")
            }
            .buttonStyle(PrimaryButtonStyle(ghost: true))
            .font(.system(size: 13))
            Button {
                showingJsonInserter = true
            } label: {
                HStack {
                    Image(systemName: "curlybraces")
                    Text("JSON Lab Tests Inserter (115 markers)")
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 12))
                }
            }
            .buttonStyle(PrimaryButtonStyle(ghost: true))
            .font(.system(size: 13, weight: .semibold))
            .accessibilityIdentifier("labs-open-json-inserter")
        }
    }

    @ViewBuilder
    private func biologicalAgeCard(_ outcome: PhenoAgeOutcome?, from draw: ISODate?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Biological age (PhenoAge)")
            switch outcome {
            case .calculated(let result):
                let gap = result.phenoAge - result.ageYears
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Format.number(result.phenoAge, maxDecimals: 1)).font(.system(size: 34, weight: .bold)).foregroundColor(Theme.text)
                    Text("years").foregroundColor(Theme.muted)
                    Spacer()
                    Pill(text: "\(gap <= 0 ? "" : "+")\(Format.number(gap, maxDecimals: 1)) y", tone: gap <= 0 ? .green : .amber)
                }
                Text("Calendar age at the \(draw.map(Format.longDate) ?? "") draw: \(Format.number(result.ageYears, maxDecimals: 1))")
                    .font(.system(size: 13)).foregroundColor(Theme.muted)
                if result.isEstimate {
                    Text("hs-CRP was below the detection limit, so it was estimated (limit ÷ √2).")
                        .font(.system(size: 12)).foregroundColor(Theme.amber)
                }
            case .missing(let inputs):
                Text("Needs one draw with all ten inputs. Your closest draw (\(draw.map(Format.longDate) ?? "none yet")) is missing:")
                    .font(.system(size: 13)).foregroundColor(Theme.text)
                Text(inputs.map(inputName).joined(separator: ", ")).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.amber)
            case nil:
                Text("Set your date of birth in settings (gear, top right) to work out biological age.")
                    .font(.system(size: 13)).foregroundColor(Theme.muted)
            }
            Text("Research (owner-approved): Levine et al. 2018. The vault names the inputs but gives no formula.")
                .font(.system(size: 11)).foregroundColor(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityIdentifier("labs-biological-age")
    }

    private func inputName(_ input: PhenoAgeInput) -> String {
        guard let id = input.marker?.id else { return "Age" }
        return model.catalogue.marker(id)?.name ?? id
    }

    private func systemsSection(_ tiles: [SystemTile]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("By system")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(tiles, id: \.chapter) { tile in
                    NavigationLink { MarkerLibraryView(model: model, chapter: tile.chapter) } label: { systemTile(tile) }
                }
            }
        }
    }

    private func systemTile(_ tile: SystemTile) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tile.chapter).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                .lineLimit(2).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
            HStack(spacing: 4) {
                countBadge(tile.optimal, Theme.green)
                countBadge(tile.disputed, Theme.amber)
                countBadge(tile.outside, Theme.gold)
                countBadge(tile.doctor, Theme.red)
            }
            if tile.trend.count > 1 { Sparkline(points: tile.trend).frame(height: 28) }
            Text("\(tile.tested) tested\(tile.lastTested.map { " · \(Format.longDate($0))" } ?? "")")
                .font(.system(size: 11)).foregroundColor(Theme.muted)
            if tile.retestsDue > 0 {
                Text("\(tile.retestsDue) retest\(tile.retestsDue == 1 ? "" : "s") due").font(.system(size: 11)).foregroundColor(Theme.amber)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 10)
    }

    @ViewBuilder
    private func countBadge(_ count: Int, _ color: Color) -> some View {
        if count > 0 {
            Text("\(count)").font(.system(size: 11, weight: .bold)).foregroundColor(color)
                .padding(.horizontal, 6).padding(.vertical, 2).background(color.opacity(0.15)).clipShape(Capsule())
        }
    }

    private func heartCard(_ items: [HeartItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Heart risk")
            ForEach(items, id: \.marker.id) { item in
                NavigationLink { MarkerDetailView(model: model, marker: item.marker) } label: {
                    HStack {
                        Text(item.marker.name).font(.system(size: 14)).foregroundColor(Theme.text)
                        Spacer()
                        if let latest = item.latest {
                            Text("\(Format.number(latest.value)) \(latest.unit)").font(.system(size: 13)).foregroundColor(Theme.muted)
                            if let reading = item.reading { LabStatusPill(reading: reading) }
                        } else {
                            Pill(text: "Not tested", tone: .grey)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder
    private func hormonesSection(_ series: [MarkerSeries]) -> some View {
        if !series.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel("Hormones over time")
                ForEach(series, id: \.marker.id) { line in
                    NavigationLink { MarkerDetailView(model: model, marker: line.marker) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(line.marker.name).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                                Spacer()
                                if let last = line.points.last {
                                    Text("\(Format.number(last.value)) \(line.marker.defaultUnit ?? "")")
                                        .font(.system(size: 12)).foregroundColor(Theme.muted)
                                    if line.points.count == 1 { Text(Format.longDate(last.date)).font(.system(size: 11)).foregroundColor(Theme.muted) }
                                }
                            }
                            if line.points.count > 1 { LabTrendChart(points: line.points, bands: LabTrendBands.build(marker: line.marker, sex: model.sex, reading: nil)).frame(height: 110) }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private var drawsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Draws")
            if model.draws.isEmpty {
                Text("No draws yet. Tap + Add a draw to log your lab report.").font(.system(size: 13)).foregroundColor(Theme.muted)
            }
            ForEach(model.draws) { draw in
                NavigationLink { DrawDetailView(model: model, draw: draw) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Format.longDate(draw.draft.date)).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                            if let lab = draw.draft.lab { Text(lab).font(.system(size: 12)).foregroundColor(Theme.muted) }
                        }
                        Spacer()
                        if let vCount = model.validityCounts[draw.id], vCount > 0 {
                            Pill(text: "\(vCount) prep note\(vCount == 1 ? "" : "s")", tone: .amber)
                        }
                        Text("\(model.resultCounts[draw.id] ?? 0) results").font(.system(size: 12)).foregroundColor(Theme.muted)
                        Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(Theme.muted)
                    }
                }
                .accessibilityIdentifier("labs-draw-row")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

struct HowBloodworkWorksCard: View {
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DisclosureGroup(isExpanded: $isExpanded) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(CoreBloodworkGuide.walkthroughSteps) { step in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(step.number).")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(Theme.green)
                                .frame(width: 18, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(step.title).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                                Text(step.detail).font(.system(size: 12)).foregroundColor(Theme.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(.top, 6)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "compass.drawing").foregroundColor(Theme.green)
                    Text("How Bloodwork Works (4-step guide)")
                        .font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                }
            }
            .tint(Theme.green)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityIdentifier("labs-how-it-works-card")
    }
}

struct CoreBloodworkPendingCard: View {
    let summary: CoreBloodworkSummary
    @State private var showAllCompleted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(summary.pendingCount == 0
                     ? "★ All Mandatory Core Tests Up to Date"
                     : "★ \(summary.pendingCount) Mandatory Core Test\(summary.pendingCount == 1 ? "" : "s") Pending")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(summary.pendingCount == 0 ? Theme.green : Theme.gold)
                Spacer()
                Pill(text: "\(summary.upToDateCount)/\(summary.items.count) done",
                     tone: summary.pendingCount == 0 ? .green : .gold)
            }
            Text("Start with these foundational ★ Core tests before worrying about any optional follow-ups.")
                .font(.system(size: 12)).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)

            if !summary.neverTested.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Never tested (\(summary.neverTested.count))")
                        .font(.system(size: 12, weight: .bold)).foregroundColor(Theme.gold)
                    Text(summary.neverTested.map { "★ \($0.title)" }.joined(separator: " · "))
                        .font(.system(size: 13)).foregroundColor(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("labs-core-never-tested")
                }
            }

            if !summary.retestDue.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Retest due now (\(summary.retestDue.count))")
                        .font(.system(size: 12, weight: .bold)).foregroundColor(Theme.amber)
                    Text(summary.retestDue.map { "★ \($0.title)" }.joined(separator: " · "))
                        .font(.system(size: 13)).foregroundColor(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("labs-core-retest-due")
                }
            }

            if summary.upToDateCount > 0 {
                DisclosureGroup("Completed & up to date (\(summary.upToDateCount))", isExpanded: $showAllCompleted) {
                    let done = summary.items.filter { !$0.isPending }
                    Text(done.map(\.title).joined(separator: " · "))
                        .font(.system(size: 12)).foregroundColor(Theme.muted)
                        .padding(.top, 4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 12, weight: .semibold))
                .tint(Theme.green)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityIdentifier("labs-core-pending-card")
    }
}

struct BloodworkGuideSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("You do NOT need to order all 80+ markers at once. Use Bloodwork in four simple steps:")
                        .font(.system(size: 14)).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    ForEach(CoreBloodworkGuide.walkthroughSteps) { step in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Step \(step.number) · \(step.title)")
                                .font(.system(size: 15, weight: .bold)).foregroundColor(Theme.green)
                            Text(step.detail)
                                .font(.system(size: 13)).foregroundColor(Theme.text).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("How Bloodwork Works")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.bold)
                }
            }
        }
    }
}

struct LabStatusPill: View {
    let status: LabStatus
    var markerStatus: MarkerStatus?

    init(reading: LabReading) {
        self.status = reading.status
        self.markerStatus = reading.markerStatus
    }

    var body: some View {
        if let markerStatus {
            Pill(text: markerStatus.title, tone: markerStatus == .optimal ? .green : (markerStatus.isClinical ? .red : .amber))
        } else {
            legacyPill
        }
    }

    @ViewBuilder
    private var legacyPill: some View {
        switch status {
        case .optimal: Pill(text: "Optimal", tone: .green)
        case .disputed: Pill(text: "Disputed zone", tone: .amber)
        case .low, .high: Pill(text: tierText(fallback: status == .low ? "Below optimal" : "Above optimal"), tone: markerStatus?.isClinical == true ? .red : .amber)
        case .noOptimalBand:
            if let markerStatus, markerStatus.isClinical { Pill(text: markerStatus.title, tone: .red) }
            else { Pill(text: "No optimal band", tone: .grey) }
        case .notComparable: Pill(text: "Unit not comparable", tone: .grey)
        }
    }

    private func tierText(fallback: String) -> String { markerStatus?.title ?? fallback }
}

struct Sparkline: View {
    let points: [TrendPoint]

    var body: some View {
        Chart(Array(points.enumerated()), id: \.offset) { index, point in
            LineMark(x: .value("Draw", index), y: .value("Value", point.value)).foregroundStyle(Theme.green)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: .automatic(includesZero: false))
    }
}

struct LabTrendChart: View {
    let points: [TrendPoint]
    /// Zones drawn behind the line: green optimal, amber inside the lab range but not optimal, red outside it.
    var bands: [LabTrendBand] = []
    @State private var selectedIndex: Int?

    /// The line's own range, widened to take in the optimal zone so the bands do not squash the line.
    private var yDomain: ClosedRange<Double> {
        var low = points.map(\.value).min() ?? 0
        var high = points.map(\.value).max() ?? 1
        for band in bands where band.kind == .optimal {
            if let l = band.low { low = min(low, l) }
            if let h = band.high { high = max(high, h) }
        }
        let pad = max((high - low) * 0.15, 0.0001)
        return (low - pad)...(high + pad)
    }

    private func color(_ kind: LabTrendBand.Kind) -> Color {
        switch kind {
        case .optimal: return Theme.green
        case .suboptimal: return Theme.amber
        case .clinical: return Theme.red
        }
    }

    var body: some View {
        let active: TrendPoint? = {
            guard let idx = selectedIndex, idx >= 0 && idx < points.count else { return nil }
            return points[idx]
        }()

        VStack(alignment: .leading, spacing: 4) {
            if let active {
                HStack(spacing: 6) {
                    Text(Format.shortDate(active.date))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.green)
                    Text(Format.number(active.value, maxDecimals: 2))
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(Theme.text)
                    Spacer(minLength: 0)
                    Button { selectedIndex = nil } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundColor(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Theme.card2)
                .clipShape(RoundedRectangle(cornerRadius: 7))
            }

            Chart(Array(points.enumerated()), id: \.offset) { index, point in
                LineMark(x: .value("Date", point.date.string), y: .value("Value", point.value))
                    .foregroundStyle(Theme.green)
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Date", point.date.string), y: .value("Value", point.value))
                    .foregroundStyle(selectedIndex == index ? Theme.gold : Theme.green)
                    .symbolSize(selectedIndex == index ? 60 : 24)
                if selectedIndex == index {
                    RuleMark(x: .value("Selected", point.date.string))
                        .foregroundStyle(Theme.gold.opacity(0.85))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                }
            }
            .chartYScale(domain: yDomain)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Theme.line.opacity(0.75))
                }
            }
            .chartXAxis(.hidden)
            .chartBackground { proxy in
                GeometryReader { geo in
                    let frame = geo[proxy.plotAreaFrame]
                    ForEach(Array(bands.enumerated()), id: \.offset) { _, band in
                        if let top = proxy.position(forY: min(band.high ?? yDomain.upperBound, yDomain.upperBound)),
                           let bottom = proxy.position(forY: max(band.low ?? yDomain.lowerBound, yDomain.lowerBound)), bottom > top {
                            Rectangle().fill(color(band.kind).opacity(0.16))
                                .frame(width: frame.width, height: bottom - top)
                                .offset(x: frame.minX, y: frame.minY + top)
                        }
                    }
                }
            }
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

            if !bands.isEmpty {
                HStack(spacing: 10) {
                    legendDot(Theme.green, "Optimal")
                    legendDot(Theme.amber, "Suboptimal")
                    legendDot(Theme.red, "Outside lab range")
                }
                .accessibilityIdentifier("labs-trend-legend")
            }
            if let first = points.first {
                HStack {
                    Text(Format.shortDate(first.date))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(Theme.muted)
                    Spacer()
                    if let last = points.last, last.date != first.date {
                        Text(Format.shortDate(last.date))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(Theme.muted)
                    }
                }
            }
        }
    }
}

extension LabTrendChart {
    fileprivate func legendDot(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color.opacity(0.7)).frame(width: 8, height: 8)
            Text(text).font(.system(size: 10)).foregroundColor(Theme.muted)
        }
    }
}

enum LabCopy {
    static func origin(_ origin: LabOrigin?) -> String? {
        switch origin {
        case .research: return "Research (owner-approved)"
        case .owner: return "Owner decision"
        case .vault, nil: return nil
        }
    }

    static func range(_ band: LabBand) -> String {
        if let values = band.values, !values.isEmpty { return values.joined(separator: ", ") }
        let unit = band.unit.map { " \($0)" } ?? ""
        switch (band.low, band.high) {
        case let (low?, high?): return "\(Format.number(low))–\(Format.number(high))\(unit)"
        case let (low?, nil): return "\(band.lowInclusive == false ? ">" : "≥") \(Format.number(low))\(unit)"
        case let (nil, high?): return "\(band.highInclusive == false ? "<" : "≤") \(Format.number(high))\(unit)"
        case (nil, nil): return "—"
        }
    }

    static func tagNote(_ tag: String?) -> String? {
        switch tag {
        case "female": return "Women only"
        case "drug": return "Drug / TRT note"
        default: return nil
        }
    }
}

private struct SharedLabJsonFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct LabsSettingsSheet: View {
    let settings: LabSettings
    var db: Database? = nil
    var catalogue: LabCatalogue? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var sex = LabSex.male
    @State private var hasBirthDate = false
    @State private var birthDate = Date()
    @State private var showDrugNotes = false
    @State private var reproductiveStatus: LabReproductiveStatus?
    @State private var isEnduranceAthlete = false
    @State private var isSmoker = false
    @State private var africanAncestry = false
    @State private var onTRTOrHRT = false
    @State private var activeMedications: Set<LabMedicationClass> = []
    @State private var drinksAlcoholRegularly = false
    @State private var reverseGeneticsEnabled = true
    @State private var savedLabs: [String] = []
    @State private var renamingLabOld: String?
    @State private var renamingLabNew = ""
    @State private var sharedFile: SharedLabJsonFile?
    @State private var importingJson = false
    @State private var pendingImportData: Data?
    @State private var availableProfiles: [LabProfile] = []
    @State private var importBanner: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile") {
                    Picker("Sex (picks the bands)", selection: $sex) {
                        Text("Male").tag(LabSex.male)
                        Text("Female").tag(LabSex.female)
                    }
                    Toggle("Date of birth set", isOn: $hasBirthDate)
                    if hasBirthDate { DatePicker("Date of birth", selection: $birthDate, displayedComponents: .date) }
                    if sex == .female {
                        Picker("Cycle / stage", selection: $reproductiveStatus) {
                            Text("Unspecified").tag(LabReproductiveStatus?.none)
                            Text("Premenopausal").tag(LabReproductiveStatus?.some(.premenopausal))
                            Text("Postmenopausal (no HRT)").tag(LabReproductiveStatus?.some(.postmenopausal))
                            Text("Postmenopausal (on HRT)").tag(LabReproductiveStatus?.some(.postmenopausalHRT))
                            Text("Pregnancy · 1st trimester").tag(LabReproductiveStatus?.some(.pregnantTrimester1))
                            Text("Pregnancy · 2nd trimester").tag(LabReproductiveStatus?.some(.pregnantTrimester2))
                            Text("Pregnancy · 3rd trimester").tag(LabReproductiveStatus?.some(.pregnantTrimester3))
                        }
                    }
                }
                Section("Optional reference-band modifiers") {
                    Toggle("Endurance athlete", isOn: $isEnduranceAthlete)
                    Toggle("Active smoker", isOn: $isSmoker)
                    Toggle("African ancestry (WBC/ANC)", isOn: $africanAncestry)
                }
                Section("TRT, prescriptions & alcohol") {
                    Toggle("On TRT or systemic HRT", isOn: $onTRTOrHRT)
                        .accessibilityIdentifier("labs-settings-trt-toggle")
                    ForEach(LabMedicationClass.allCases, id: \.rawValue) { med in
                        Toggle(med.title, isOn: Binding(
                            get: { activeMedications.contains(med) },
                            set: { if $0 { activeMedications.insert(med) } else { activeMedications.remove(med) } }
                        ))
                    }
                    Toggle("Drinks alcohol regularly", isOn: $drinksAlcoholRegularly)
                }
                Section("Notes & genetics") {
                    Toggle("Show drug and TRT notes", isOn: $showDrugNotes)
                        .accessibilityIdentifier("labs-drug-notes-toggle")
                    Toggle("Suggest DNA tests from labs & meds", isOn: $reverseGeneticsEnabled)
                        .accessibilityIdentifier("labs-settings-reverse-genetics-toggle")
                }
                if db != nil && catalogue != nil {
                    Section("AI Lab & Genetics JSON Template") {
                        Button("Export Blank AI JSON Template") {
                            exportJsonTemplate(includeDraws: false)
                        }
                        .accessibilityIdentifier("labs-export-json-template")
                        Button("Export Current Draws + Guide JSON") {
                            exportJsonTemplate(includeDraws: true)
                        }
                        .accessibilityIdentifier("labs-export-json-full")
                        Button("Import AI-Filled Lab / DNA JSON") {
                            importingJson = true
                        }
                        .accessibilityIdentifier("labs-import-json-filled")
                        if let importBanner {
                            Text(importBanner)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(Theme.green)
                        }
                    }
                    if !savedLabs.isEmpty {
                        Section("Saved Lab Names") {
                            ForEach(savedLabs, id: \.self) { lab in
                                HStack {
                                    Text(lab).font(.system(size: 14))
                                    Spacer()
                                    Button("Rename") {
                                        renamingLabOld = lab
                                        renamingLabNew = lab
                                    }
                                    .font(.system(size: 12, weight: .semibold))
                                    Button("Clear", role: .destructive) {
                                        if let db, let catalogue {
                                            try? LabDrawService(db, catalogue: catalogue).clearSavedLab(lab)
                                            savedLabs = (try? LabDrawService(db, catalogue: catalogue).savedLabNames()) ?? []
                                        }
                                    }
                                    .font(.system(size: 12))
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Labs settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .sheet(item: $sharedFile) { item in
                ShareSheet(items: [item.url])
            }
            .fileImporter(isPresented: $importingJson, allowedContentTypes: [.json, .plainText, .data], allowsMultipleSelection: false) { result in
                switch result {
                case .failure(let err):
                    errorMessage = err.localizedDescription
                case .success(let urls):
                    if let first = urls.first {
                        handleJsonImport(.success(first))
                    }
                }
            }
            .confirmationDialog(
                "Which profile should receive this Lab / DNA JSON?",
                isPresented: Binding(get: { pendingImportData != nil }, set: { if !$0 { pendingImportData = nil } }),
                titleVisibility: .visible
            ) {
                ForEach(availableProfiles) { profile in
                    Button("Import into \(profile.name)") {
                        if let data = pendingImportData {
                            completeJsonImport(data, into: profile)
                        }
                        pendingImportData = nil
                    }
                }
                Button("Cancel", role: .cancel) { pendingImportData = nil }
            }
            .alert("Rename saved lab", isPresented: Binding(get: { renamingLabOld != nil }, set: { if !$0 { renamingLabOld = nil } })) {
                TextField("Lab name", text: $renamingLabNew)
                Button("Cancel", role: .cancel) { renamingLabOld = nil }
                Button("Save") {
                    if let old = renamingLabOld, let db, let catalogue {
                        try? LabDrawService(db, catalogue: catalogue).renameSavedLab(from: old, to: renamingLabNew)
                        savedLabs = (try? LabDrawService(db, catalogue: catalogue).savedLabNames()) ?? []
                    }
                    renamingLabOld = nil
                }
            }
            .onAppear(perform: load)
            .errorAlert($errorMessage)
        }
    }

    private func load() {
        guard let prefs = try? settings.load() else { return }
        sex = prefs.sex == .female ? .female : .male
        hasBirthDate = prefs.birthDate != nil
        birthDate = prefs.birthDate.map(BodyDates.date(from:)) ?? birthDate
        showDrugNotes = prefs.showDrugNotes
        reproductiveStatus = prefs.reproductiveStatus
        isEnduranceAthlete = prefs.isEnduranceAthlete
        isSmoker = prefs.isSmoker
        africanAncestry = prefs.africanAncestry
        onTRTOrHRT = prefs.onTRTOrHRT
        activeMedications = prefs.activeMedications
        drinksAlcoholRegularly = prefs.drinksAlcoholRegularly
        reverseGeneticsEnabled = prefs.reverseGeneticsEnabled
        if let db, let catalogue {
            savedLabs = (try? LabDrawService(db, catalogue: catalogue).savedLabNames()) ?? []
            availableProfiles = (try? LabProfileService(db).profiles()) ?? []
        }
    }

    private func exportJsonTemplate(includeDraws: Bool) {
        guard let db, let catalogue else { return }
        do {
            let data = try LabJsonTemplateService(db: db, catalogue: catalogue)
                .exportTemplateJSON(includeExistingDraws: includeDraws)
            let name = includeDraws ? "labs-and-genetics-export.json" : "labs-and-genetics-ai-template.json"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            sharedFile = SharedLabJsonFile(url: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handleJsonImport(_ result: Result<URL, Error>) {
        guard let db else { return }
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            availableProfiles = (try? LabProfileService(db).profiles()) ?? []
            pendingImportData = data
        } catch {
            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }

    private func completeJsonImport(_ data: Data, into profile: LabProfile) {
        guard let db, let catalogue else { return }
        do {
            let summary = try LabJsonTemplateService(db: db, catalogue: catalogue)
                .importFilledJSON(data, intoProfileID: profile.id)
            importBanner = "Imported into \(profile.name): \(summary.drawsCreated) new / \(summary.drawsUpdated) updated draws (\(summary.resultsImported) results, \(summary.genotypesImported) genotypes)."
            savedLabs = (try? LabDrawService(db, catalogue: catalogue).savedLabNames()) ?? []
        } catch {
            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }

    private func save() {
        do {
            try settings.setSex(sex)
            try settings.setBirthDate(hasBirthDate ? BodyDates.day(from: birthDate) : nil)
            try settings.setShowDrugNotes(showDrugNotes)
            if sex == .female { try settings.setReproductiveStatus(reproductiveStatus) }
            try settings.setEnduranceAthlete(isEnduranceAthlete)
            try settings.setSmoker(isSmoker)
            try settings.setAfricanAncestry(africanAncestry)
            try settings.confirmContext(
                onTRTOrHRT: onTRTOrHRT,
                activeMedications: activeMedications,
                drinksAlcoholRegularly: drinksAlcoholRegularly,
                reverseGeneticsEnabled: reverseGeneticsEnabled)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
