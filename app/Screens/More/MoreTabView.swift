import FitnessCore
import SwiftUI
import UniformTypeIdentifiers

struct MoreTabView: View {
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var whoop: WhoopBLEManager
    @StateObject private var model = MoreViewModel()

    @State private var shareItem: MoreShareItem?
    @State private var isImporterPresented = false
    @State private var isWhoopImporterPresented = false
    @State private var isFoodJsonImporterPresented = false
    @State private var isWorkoutJsonImporterPresented = false
    @State private var pendingFoodJsonData: Data?
    @State private var pendingWorkoutJsonData: Data?
    @State private var jsonImportNoticeText: String?
    @State private var importedNotice = false
    @State private var whoopImportedNotice = false
    @State private var fileToRestore: URL?
    @State private var errorMessage: String?
    @State private var showingGlobalSearch = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Drawn here like the other tabs: on iOS 26+ the opaque bar's large title shows as a blank band.
                    Text("More").font(.system(size: 30, weight: .bold)).foregroundColor(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    Button {
                        showingGlobalSearch = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(Theme.green)
                            Text("Search metrics, screens, VO2, stress…")
                                .font(.system(size: 14.5, weight: .medium))
                                .foregroundColor(Theme.muted)
                            Spacer()
                        }
                        .padding(12)
                        .background(Theme.card)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("more-global-search-button")
                    profileAndDefaultsCard
                    backupCard
                    whoopBackupCard
                    BreakModeCard(services: services, onChange: { session.didChange() })
                        .id(ObjectIdentifier(services))
                    deloadCard
                    toolsCard
                    historyCard
                    pastDataCard
                    planCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .screenBackground()
            .navigationTitle("More")
            .toolbar(.hidden, for: .navigationBar)
        }
        .task(id: session.revision) {
            model.bind(services) { session.didChange() }
        }
        .sheet(item: $shareItem) { item in ShareSheet(items: [item.url]) }
        .sheet(isPresented: $showingGlobalSearch) { GlobalSearchSheet() }
        .dataFileImporter(isPresented: $isImporterPresented, errorMessage: $errorMessage) { importedNotice = true }
        .whoopFileImporter(isPresented: $isWhoopImporterPresented, errorMessage: $errorMessage) { whoopImportedNotice = true }
        .fileImporter(isPresented: $isFoodJsonImporterPresented, allowedContentTypes: [.json, .plainText, .data], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                pendingFoodJsonData = try Data(contentsOf: url)
            } catch {
                errorMessage = MoreErrorText.message(for: error)
            }
        }
        .fileImporter(isPresented: $isWorkoutJsonImporterPresented, allowedContentTypes: [.json, .plainText, .data], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                pendingWorkoutJsonData = try Data(contentsOf: url)
            } catch {
                errorMessage = MoreErrorText.message(for: error)
            }
        }
        .confirmationDialog(
            "Import Foods & Diet JSON",
            isPresented: Binding(get: { pendingFoodJsonData != nil }, set: { if !$0 { pendingFoodJsonData = nil } }),
            titleVisibility: .visible
        ) {
            Button("Import Foods, Recipes & Saved Diets Only") {
                if let d = pendingFoodJsonData { importFoodJson(d, applyPlan: false) }
                pendingFoodJsonData = nil
            }
            Button("Import Foods & Apply Active Diet Plan from Today") {
                if let d = pendingFoodJsonData { importFoodJson(d, applyPlan: true) }
                pendingFoodJsonData = nil
            }
            Button("Cancel", role: .cancel) { pendingFoodJsonData = nil }
        }
        .confirmationDialog(
            "Import Workouts & Routines JSON",
            isPresented: Binding(get: { pendingWorkoutJsonData != nil }, set: { if !$0 { pendingWorkoutJsonData = nil } }),
            titleVisibility: .visible
        ) {
            Button("Import Exercises, Routines & Saved Workouts Only") {
                if let d = pendingWorkoutJsonData { importWorkoutJson(d, replaceActive: false) }
                pendingWorkoutJsonData = nil
            }
            Button("Import & Replace Active Workout Plan") {
                if let d = pendingWorkoutJsonData { importWorkoutJson(d, replaceActive: true) }
                pendingWorkoutJsonData = nil
            }
            Button("Cancel", role: .cancel) { pendingWorkoutJsonData = nil }
        }
        .alert("JSON Imported", isPresented: Binding(get: { jsonImportNoticeText != nil }, set: { if !$0 { jsonImportNoticeText = nil } })) {
            Button("OK", role: .cancel) { jsonImportNoticeText = nil }
        } message: {
            Text(jsonImportNoticeText ?? "")
        }
        .errorAlert($errorMessage)
        .errorAlert($model.errorMessage)
        .confirmationDialog("Replace your data with this file?", isPresented: Binding(get: { fileToRestore != nil }, set: { if !$0 { fileToRestore = nil } }),
                            titleVisibility: .visible, presenting: fileToRestore) { url in
            Button("Replace with \(url.lastPathComponent)", role: .destructive) { restore(url) }
            Button("Keep my data", role: .cancel) {}
        } message: { _ in
            Text("A safety copy of your current database is kept.")
        }
        .alert("Database imported", isPresented: $importedNotice) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your data was replaced. A safety copy of the previous database was kept.")
        }
        .alert("WHOOP database imported", isPresented: $whoopImportedNotice) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your OpenStrap / WHOOP telemetry substrate was loaded into whoop.sqlite.")
        }
    }

    // MARK: Backup

    private func restore(_ url: URL) {
        do {
            try session.importDatabase(from: url)
            importedNotice = true
        } catch {
            errorMessage = MoreErrorText.message(for: error)
        }
    }

    private var backupCard: some View {
        let status = MoreBackupStatus.make(lastExport: session.lastExport, today: session.clock.today())
        return VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Backup")
            backupSummary(status)
                .font(.system(size: 15))
                .foregroundColor(Theme.text)
                .accessibilityIdentifier("last-export-text")
            Button("Export database (.sqlite)", action: export)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("export-database-button")
            Button("Import database") { isImporterPresented = true }
                .buttonStyle(PrimaryButtonStyle(ghost: true))
                .accessibilityIdentifier("import-database-more-button")
            foundInFolder
            Text("Export, then save to Google Drive from the share sheet. Weekly.")
                .font(.system(size: 12))
                .foregroundColor(Theme.muted)
        }
        .card()
        .onAppear { session.refreshFoundDatabases() }
    }

    /// Files copied into the app folder, usable without the file picker (which does not work well inside LiveContainer).
    @ViewBuilder
    private var foundInFolder: some View {
        if !session.foundDatabases.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel("Found in the app folder")
                ForEach(session.foundDatabases, id: \.self) { url in
                    Button("Restore from \(url.lastPathComponent)") { fileToRestore = url }
                        .buttonStyle(PrimaryButtonStyle(ghost: true))
                        .accessibilityIdentifier("restore-found-\(url.lastPathComponent)")
                }
            }
        } else {
            Text("No picker? Copy a .sqlite file into this app's Documents folder and it will be listed here.")
                .font(.system(size: 12))
                .foregroundColor(Theme.muted)
        }
    }

    private func backupSummary(_ status: MoreBackupStatus) -> Text {
        guard let dateText = status.dateText, let agoText = status.agoText else {
            return Text("Never exported").foregroundColor(Theme.amber)
        }
        let ago = Text(agoText).foregroundColor(status.isStale ? Theme.amber : Theme.muted)
        return Text("Last export ") + Text(dateText).bold() + Text(" · ") + ago
    }

    private func export() {
        do {
            shareItem = MoreShareItem(url: try session.exportDatabase())
        } catch {
            errorMessage = MoreErrorText.message(for: error)
        }
    }

    private var whoopBackupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("WHOOP Telemetry Database")
            if let s = whoop.substrateSummary, s.oneHzCount > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(Format.grouped(Double(s.oneHzCount))) 1 Hz rows · \(Format.grouped(Double(s.rrCount))) RR beats")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.text)
                    if let latest = s.latestRecTs {
                        Text("Data through \(WhoopBandView.dateTime(latest)) (\(WhoopBandView.relativeAgo(latest)))")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.green)
                    }
                    if s.importedBaselineOneHzCount > 0 {
                        Text("+\(Format.grouped(Double(s.appSyncedOneHzCount))) synced in app · \(Format.grouped(Double(s.importedBaselineOneHzCount))) imported history")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.muted)
                    } else if s.appSyncedOneHzCount > 0 {
                        Text("+\(Format.grouped(Double(s.appSyncedOneHzCount))) rows synced directly in this app")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.muted)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("more-whoop-summary")
            } else {
                Text("Separate whoop.sqlite substrate (keeps fitness.sqlite fast & lightweight).")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.muted)
                    .accessibilityIdentifier("more-whoop-empty")
            }
            if whoop.hasBundledWhoopDatabase && !whoop.hasWhoopDatabase {
                Button("Load bundled OpenStrap data") {
                    do {
                        try whoop.loadBundledWhoopData()
                        whoopImportedNotice = true
                    } catch {
                        errorMessage = MoreErrorText.message(for: error)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("more-load-bundled-whoop-button")
            }
            if whoop.hasWhoopDatabase {
                Button("Export WHOOP database (.sqlite)") {
                    do {
                        shareItem = MoreShareItem(url: try whoop.exportWhoopDatabase())
                    } catch {
                        errorMessage = MoreErrorText.message(for: error)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("more-export-whoop-button")
            }
            Button("Import WHOOP database (.db / .sqlite)") { isWhoopImporterPresented = true }
                .buttonStyle(PrimaryButtonStyle(ghost: true))
                .accessibilityIdentifier("more-import-whoop-button")
        }
        .card()
        .onAppear { whoop.refreshSummaryAndFiles() }
    }

    private var profileAndDefaultsCard: some View {
        NavigationLink { AppDefaultsView() } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.badge.checkmark")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(Theme.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Profile & Defaults")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Theme.text)
                    Text("Birth date, live weight & waist, HR zones, HIIT presets, meal/sleep cutoffs, 70%/90% warm-ups & PR rules")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(Theme.muted)
            }
            .card(highlighted: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("app-defaults-row")
    }

    // MARK: Tools

    private func exportDietReview() {
        do {
            let today = services.clock.today()
            let open = try services.insights.today(on: today) + services.insights.setup(on: today)
            let text = try DietReviewService(services.db, library: services.supplementLibrary).markdown(on: today, insights: open)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("diet-review-\(today.string).md")
            try text.write(to: url, atomically: true, encoding: .utf8)
            shareItem = MoreShareItem(url: url)
        } catch {
            errorMessage = MoreErrorText.message(for: error)
        }
    }

    private func exportFoodsJson() {
        do {
            let today = services.clock.today()
            let data = try FoodDietJsonService(services.db).exportJSON(on: today)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("foods-and-diet-\(today.string).json")
            try data.write(to: url, options: .atomic)
            shareItem = MoreShareItem(url: url)
        } catch {
            errorMessage = MoreErrorText.message(for: error)
        }
    }

    private func importFoodJson(_ data: Data, applyPlan: Bool) {
        do {
            let today = services.clock.today()
            let res = try FoodDietJsonService(services.db).importJSON(data, applyActiveDietPlanFrom: applyPlan ? today : nil)
            session.didChange()
            jsonImportNoticeText = "Foods created: \(res.foodsCreated), updated: \(res.foodsUpdated), recipes: \(res.recipesUpserted), saved diets: \(res.savedDietsUpserted)."
        } catch {
            errorMessage = MoreErrorText.message(for: error)
        }
    }

    private func exportWorkoutsJson() {
        do {
            let today = services.clock.today()
            let data = try WorkoutPlanJsonService(services.db).exportJSON(on: today)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("workouts-and-routines-\(today.string).json")
            try data.write(to: url, options: .atomic)
            shareItem = MoreShareItem(url: url)
        } catch {
            errorMessage = MoreErrorText.message(for: error)
        }
    }

    private func importWorkoutJson(_ data: Data, replaceActive: Bool) {
        do {
            let today = services.clock.today()
            let res = try WorkoutPlanJsonService(services.db).importJSON(data, replaceActivePlan: replaceActive, on: today)
            session.didChange()
            jsonImportNoticeText = "Imported routines: \(res.routinesUpserted), saved workouts: \(res.savedWorkoutsUpserted)\(res.activePlanReplaced ? ", and replaced active plan" : "")."
        } catch {
            errorMessage = MoreErrorText.message(for: error)
        }
    }

    private var toolsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel("Tools")
            Button(action: exportDietReview) {
                MoreRow(title: "Export diet for AI review", subtitle: "Plan, 14-day average, supplements and open items as a file for an agent that knows the vault") {
                    Image(systemName: "square.and.arrow.up").foregroundColor(Theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("diet-review-export")
            NavigationLink {
                AiAnalysisExportView()
            } label: {
                MoreRow(title: "Export for AI analysis (.json)", subtitle: "Diet plans, food eaten, supplements, weight and bloodwork for a date range, with a guide to every section") {
                    Image(systemName: "sparkles").foregroundColor(Theme.gold)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("more-export-ai-analysis")
            Button(action: exportFoodsJson) {
                MoreRow(title: "Export Foods & Diet Plan (.json)", subtitle: "All foods with macros, micros, aminos, GL, cost, recipes & saved diets for AI audit") {
                    Image(systemName: "square.and.arrow.up").foregroundColor(Theme.green)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("more-export-foods-json")
            Button { isFoodJsonImporterPresented = true } label: {
                MoreRow(title: "Import Foods (.json)", subtitle: "Load AI-updated foods, recipes & diet templates while preserving meal ticks") {
                    Image(systemName: "square.and.arrow.down").foregroundColor(Theme.greenSoft)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("more-import-foods-json")
            Button(action: exportWorkoutsJson) {
                MoreRow(title: "Export Workouts & Routines (.json)", subtitle: "Exercises, active workout days, routines & saved workouts as JSON") {
                    Image(systemName: "square.and.arrow.up").foregroundColor(Theme.green)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("more-export-workouts-json")
            Button { isWorkoutJsonImporterPresented = true } label: {
                MoreRow(title: "Import Workouts (.json)", subtitle: "Load exercises, routines & workout templates while preserving logged sets") {
                    Image(systemName: "square.and.arrow.down").foregroundColor(Theme.greenSoft)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("more-import-workouts-json")
            NavigationLink { SupplementsView() } label: {
                MoreRow(title: "Supplements", subtitle: "Your supplements checked, the full library (also what not to buy), multivitamin what if") {
                    Image(systemName: "chevron.right").foregroundColor(Theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("supplements-row")
            NavigationLink { SweatyActivityView() } label: {
                MoreRow(title: "Sweaty activity", subtitle: "What to put in your bottle for a hike or a long, sweaty session") {
                    Image(systemName: "chevron.right").foregroundColor(Theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("sweaty-activity-row")
            NavigationLink { DbProfilerView() } label: {
                MoreRow(title: "DB Call Profiler", subtitle: "Recent and running database reads and writes: who asked, rows, milliseconds") {
                    Image(systemName: "gauge.with.dots.needle.67percent").foregroundColor(Theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("db-profiler-row")
            NavigationLink { WhoopDiagnosticView() } label: {
                MoreRow(title: "WHOOP Diagnostic", subtitle: "Hardware verification console: 0x91 handshake, 0x28 live HR/RR, CRC/BurstStats, 0x17 verdict & SQLite WAL export") {
                    Image(systemName: "waveform.path.ecg.rectangle").foregroundColor(Theme.green)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("whoop-diagnostic-row")
            NavigationLink { WhoopBandView() } label: {
                MoreRow(title: "WHOOP Band", subtitle: "WHOOP 4.0 / 5.0 / MG BLE sync, live heart rate, and whoop.sqlite substrate") {
                    Image(systemName: "chevron.right").foregroundColor(Theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("whoop-band-row")
        }
        .card()
    }

    // MARK: Deload

    private var deloadCard: some View {
        let deload = model.settings?.deload
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel("Deload week")
            MoreRow(title: "Deload on", subtitle: "Only changes workout targets") {
                Toggle("Deload on", isOn: Binding(get: { deload?.enabled ?? false }, set: { model.setDeloadEnabled($0) }))
                    .labelsHidden()
                    .tint(Theme.green)
                    .accessibilityIdentifier("deload-toggle")
            }
            .padding(.top, 4)
            divider
            MoreRow(title: "Weight multiplier") {
                multiplierStepper(title: "Weight multiplier", value: deload?.weightMultiplier ?? 1, step: model.stepWeightMultiplier)
            }
            divider
            MoreRow(title: "Reps multiplier", subtitle: "Scales both ends of the rep range: 8 to 16 at 0.75 becomes 6 to 12.") {
                multiplierStepper(title: "Reps multiplier", value: deload?.repsMultiplier ?? 0.75, step: model.stepRepsMultiplier)
            }
            divider
            MoreRow(title: "Ignore deload sessions",
                    subtitle: "On: sets logged in deload week don't change working weights, trends, last session or volume. Off: they count like any other set.") {
                Toggle("Ignore deload sessions", isOn: Binding(get: { model.settings?.ignoreDeloadSessions ?? true },
                                                               set: { model.setIgnoreDeloadSessions($0) }))
                    .labelsHidden()
                    .tint(Theme.green)
                    .accessibilityIdentifier("ignore-deload-toggle")
            }
        }
        .card()
    }

    private func multiplierStepper(title: String, value: Double, step: @escaping (Int) -> Void) -> some View {
        MoreStepperControl(title: title, value: Format.fixed(value), canDecrement: model.canDecrement(value),
                           onDecrement: { step(-1) }, onIncrement: { step(1) })
    }

    // MARK: Progress history

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel("Progress history")
            MoreRow(title: "Count history from", subtitle: "Applies to everything: working weights, recommendations, trends and charts") {
                DatePicker("Count history from", selection: Binding(get: { model.historyStart }, set: { model.setHistoryStart($0) }),
                           displayedComponents: .date)
                    .labelsHidden()
                    .tint(Theme.green)
            }
            .padding(.top, 4)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("history-start-row")
        }
        .card()
    }

    // MARK: Past data

    private var pastDataCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel("Past data")
            NavigationLink {
                EditPastDataView()
            } label: {
                MoreRow(title: "Edit past data") { chevronValue("Any date") }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("edit-past-data-row")
            Text("Pick a day to fix its sets, weigh-in, calories or measurements.")
                .font(.system(size: 12))
                .foregroundColor(Theme.muted)
        }
        .card()
    }

    // MARK: Plan

    private var planCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel("Plan")
            NavigationLink {
                EditPlanView()
            } label: {
                MoreRow(title: "Edit plan") { chevronValue(model.daysSummary) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("edit-plan-row")
            divider
            MoreRow(title: "Name days by") {
                Picker("Name days by", selection: Binding(get: { model.settings?.dayLabelMode ?? .number }, set: { model.setDayLabelMode($0) })) {
                    Text("Numbers").tag(DayLabelMode.number)
                    Text("Weekdays").tag(DayLabelMode.weekday)
                }
                .pickerStyle(.segmented)
                .frame(width: 190)
                .accessibilityIdentifier("day-label-mode-picker")
            }
            divider
            NavigationLink {
                LibraryView()
            } label: {
                MoreRow(title: "Exercise library") { chevronValue(model.exercisesSummary) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("library-row")
            divider
            NavigationLink {
                CalisthenicsSkillTreeView()
            } label: {
                MoreRow(title: "Calisthenics Skill Tree & Editor", subtitle: "5 pipelines, DAG progression, tendon lock & JSON import/export") {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("more-calisthenics-tree-row")
        }
        .card()
    }

    private func chevronValue(_ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text).font(.system(size: 14)).foregroundColor(Theme.muted)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.muted)
        }
    }

    private var divider: some View { Divider().overlay(Theme.line) }
}

private struct MoreShareItem: Identifiable {
    let id = UUID()
    let url: URL
}
