import FitnessCore
import Foundation
import SwiftUI

/// Owns the open database and tells screens when data changed. Screens reload with `.task(id: session.revision)`.
@MainActor
final class AppSession: ObservableObject {
    enum Phase: Equatable {
        case loading
        case needsImport
        case ready
        case failed(String)
    }

    @Published private(set) var phase: Phase = .loading
    @Published private(set) var revision = 0
    @Published private(set) var lastExport: ISODate?
    /// The selected tab. Simulator tests can start on another tab (launch argument -UITestInitialTab); ignored in normal use.
    @Published var selectedTab = UserDefaults.standard.integer(forKey: "UITestInitialTab")
    /// Set by other screens to open the Diet tab on a day; the Diet screen takes it and clears it.
    @Published var dietDayToOpen: ISODate?
    /// What the first screen shows when there is no database yet: any database file already in the app folder,
    /// the folder itself, and the names of the files in it, so a file copied in by hand is never invisible.
    @Published private(set) var foundDatabases: [URL] = []
    @Published private(set) var folderListing: [String] = []
    private(set) var folderPath = ""
    private(set) var services: Services?
    let whoop: WhoopBLEManager

    let clock: AppClock = SystemClock()
    private var fileService: DatabaseFileService?
    private var cachedInsightBadge: (revision: Int, day: ISODate, count: Int)?

    private static let lastExportKey = "lastExportDate"

    init() {
        lastExport = UserDefaults.standard.string(forKey: Self.lastExportKey).flatMap { ISODate($0) }
        var resolvedLocation: AppDatabaseLocation?
        do {
            let location = try AppDatabaseLocation.documents()
            resolvedLocation = location
            folderPath = location.directory.path
            fileService = DatabaseFileService(location: location)
        } catch {
            phase = .failed("Cannot create the app data folder: \(error.localizedDescription)")
        }
        whoop = WhoopBLEManager(location: resolvedLocation, clock: clock)
        whoop.alarmScheduleProvider = { [weak self] in (try? self?.services?.appDefaults.alarmSchedules()) ?? [] }
    }

    func start() {
        guard let fileService, phase == .loading else { return }
        // Simulator tests pass a database path on the command line; ignored in normal use.
        if let path = UserDefaults.standard.string(forKey: "UITestImportPath") {
            try? fileService.importDatabase(from: URL(fileURLWithPath: path), clock: clock)
        }
        if let whoopPath = UserDefaults.standard.string(forKey: "UITestWhoopImportPath") {
            try? whoop.importWhoopDatabase(from: URL(fileURLWithPath: whoopPath))
        }
        open()
    }

    /// Looks at the app folder again, for a file that was copied in while the app was open.
    func recheck() { open() }

    /// Refreshes the list of database files lying in the app folder (for restoring from More) without reopening anything.
    func refreshFoundDatabases() {
        guard let fileService else { return }
        foundDatabases = fileService.foundDatabases()
        folderListing = fileService.folderListing()
    }

    static let dietTab = 2

    func openDiet(on day: ISODate) {
        dietDayToOpen = day
        selectedTab = Self.dietTab
    }

    /// Call after any write so screens refresh.
    func didChange() { revision += 1 }

    func importDatabase(from url: URL) throws {
        guard let fileService else { throw ValidationError("The app data folder is not available") }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        // The old connection must be closed before the file is replaced.
        services = nil
        defer { open() }
        try fileService.importDatabase(from: url, clock: clock)
    }

    /// The seeded database shipped inside the app, so first launch works without any file picker.
    private static var bundledDatabaseURL: URL? { Bundle.main.url(forResource: "fitness", withExtension: "sqlite") }

    var hasBundledData: Bool { Self.bundledDatabaseURL != nil }

    func loadBundledData() throws {
        guard let url = Self.bundledDatabaseURL else { throw ValidationError("This app does not include any data") }
        try importDatabase(from: url)
        if WhoopBLEManager.bundledWhoopDatabaseURL != nil {
            try? whoop.loadBundledWhoopData()
        }
    }

    func insightBadgeCount(services: Services) -> Int {
        let today = services.clock.today()
        if let cached = cachedInsightBadge, cached.revision == revision, cached.day == today {
            return cached.count
        }
        let count = (try? services.insights.badgeCount(on: today)) ?? 0
        cachedInsightBadge = (revision, today, count)
        return count
    }

    /// Starts with an empty database; nothing is imported.
    func startEmpty() throws {
        guard let fileService else { throw ValidationError("The app data folder is not available") }
        services = nil
        defer { open() }
        try fileService.createEmptyDatabase()
    }

    /// Writes a dated copy into a temporary folder and returns it for the share sheet.
    func exportDatabase() throws -> URL {
        guard let fileService, let services else { throw ValidationError("There is no database to export") }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = try fileService.export(from: services.db, clock: clock, to: directory)
        let today = clock.today()
        lastExport = today
        UserDefaults.standard.set(today.string, forKey: Self.lastExportKey)
        return file
    }

    /// Sessions confirmed before heart rate was saved get it from the strap, once.
    private func fillMissingSessionHeartRate() {
        guard let services, let whoopDb = whoop.db,
              let zones = try? WhoopDashboardPresenter.currentZones(fitnessDb: services.db, whoopDb: whoopDb, on: clock.today())
        else { return }
        try? services.workoutSessions.fillMissingHeartRateOnce(whoopDb: whoopDb, zones: zones)
    }

    private func open() {
        guard let fileService else { return }
        do {
            if let db = try fileService.openLiveDatabase() {
                let presetsData = Bundle.main.url(forResource: "meridian-presets", withExtension: "json")
                    .flatMap { try? Data(contentsOf: $0) }
                let nutrientsCSV = Bundle.main.url(forResource: "nutrient-values", withExtension: "csv")
                    .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
                let calisthenicsData = Bundle.main.url(forResource: "calisthenics_pipelines", withExtension: "json")
                    .flatMap { try? Data(contentsOf: $0) }
                try? BundledReferenceSync.sync(
                    db: db,
                    presetsData: presetsData,
                    nutrientsCSV: nutrientsCSV,
                    calisthenicsData: calisthenicsData
                )
                services = Services(db: db, clock: clock)
                fillMissingSessionHeartRate()
                phase = .ready
            } else {
                services = nil
                foundDatabases = fileService.foundDatabases()
                folderListing = fileService.folderListing()
                phase = .needsImport
            }
            revision += 1
        } catch {
            services = nil
            phase = .failed(error.localizedDescription)
        }
    }
}
