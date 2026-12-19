import CoreBluetooth
import FitnessCore
import Foundation

public struct DiscoveredWhoopDevice: Identifiable, Equatable {
    public let id: UUID
    public let name: String
    public let rssi: Int
    public let profile: WhoopBandProfile
}

/// Native iOS CoreBluetooth transport combining `noop`'s `StandingConnect` + state restoration (`com.openwhoop.ble.central`)
/// with `edge`'s framing, `WhoopSessionCoordinator`, and atomic `whoop.sqlite` persistence.
@MainActor
public final class WhoopBLEManager: NSObject, ObservableObject {
    public static let restoreID = "com.openwhoop.ble.central"
    public static let bgProcessingID = "com.hitesh.fitnessapp.whoop.backfill"
    private static let savedUUIDKey = "WhoopSavedPeripheralUUID"
    private static let savedProfileKey = "WhoopSavedBandProfile"

    @Published public private(set) var bluetoothState: CBManagerState = .unknown
    @Published public private(set) var phase: WhoopConnPhase = .idle
    @Published public private(set) var discoveredDevices: [DiscoveredWhoopDevice] = []
    @Published public private(set) var connectedName: String?
    @Published public private(set) var peripheralUUID: String?
    @Published public private(set) var serialNumber: String?
    @Published public private(set) var isMaverick = false
    @Published public private(set) var liveHrBpm: Int?
    @Published public private(set) var liveRrMs: [Int] = []
    @Published public private(set) var liveSessionHrSamples: [(tsSec: Int64, bpm: Int)] = []
    @Published public private(set) var batteryPct: Double?
    @Published public private(set) var charging: Bool?
    @Published public private(set) var wristOn: Bool?
    @Published public private(set) var offloadActive = false
    @Published public private(set) var syncProgress = WhoopSyncProgressState()
    @Published public private(set) var strapClockDriftSec: Double = 0
    @Published public private(set) var lastAlarmStatusText: String?
    @Published public private(set) var batteryHistoryRows: [WhoopBatteryRow] = []
    @Published public private(set) var autoDerivationRevision = 0
    @Published public private(set) var lastSyncNote = "Not synced this session"
    @Published public private(set) var faultWarning: String?
    @Published public private(set) var substrateSummary: WhoopSubstrateSummary?
    @Published public private(set) var handshake = WhoopHandshakeTelemetry()
    @Published public private(set) var burst = WhoopBurstTelemetry()
    @Published public private(set) var sqliteInspection: WhoopSqliteInspectionSnapshot?
    @Published public private(set) var lastWhoopExport: ISODate?
    @Published public private(set) var foundWhoopFiles: [URL] = []
    @Published public var onLiveHeartRateSample: ((Int, Int64) -> Void)?
    @Published public private(set) var restartVerificationMessage: String?

    private final class WorkerState: @unchecked Sendable {
        var coordinator: WhoopSessionCoordinator?
        var store: WhoopStore?
        var cmdChar: CBCharacteristic?
        var dbPath: String?
        var progressThrottle = WhoopProgressThrottle()
        var lastAlarmKey = ""

        func ensureStore() -> WhoopStore? {
            if let store { return store }
            guard let dbPath, !dbPath.isEmpty,
                  let db = try? Database(path: dbPath) else {
                return nil
            }
            _ = try? db.query("PRAGMA journal_mode = WAL")
            try? db.execute("PRAGMA synchronous = NORMAL")
            try? db.execute("PRAGMA busy_timeout = 3000")
            guard let opened = try? WhoopStore(db) else { return nil }
            store = opened
            return opened
        }
    }

    private let bleQueue = DispatchQueue(label: "com.hitesh.fitnessapp.whoop.ble", qos: .userInitiated)
    private let workerQueue = DispatchQueue(label: "com.hitesh.fitnessapp.whoop.worker", qos: .userInitiated)
    private let worker = WorkerState()

    private var central: CBCentralManager?
    private var peripheralsByID: [UUID: CBPeripheral] = [:]
    private var activePeripheral: CBPeripheral?
    private var cmdToStrapChar: CBCharacteristic?
    private var notifyChars: [CBCharacteristic] = []
    private var pendingSubscribeCount = 0
    private var restoreNeedsResubscribe = false
    private var manualDisconnect = false
    private var awaitingRebootDisconnect = false
    private var awaitingRebootReconnect = false
    private var rebootRequestedAt: Date?

    private var coordinator: WhoopSessionCoordinator?
    private var store: WhoopStore?
    private let fileService: WhoopDatabaseFileService?
    private let clock: AppClock
    private var scanRotationIndex = 0
    private var scanRotationTask: Task<Void, Never>?
    private var snapshotCache: [String: WhoopDashboardSnapshot] = [:]

    private var bondGiveUp = WhoopBondRefusalGiveUp()
    private var marginalRadio = WhoopMarginalRadioDetector()
    private var postBondLoop = WhoopPostBondTimeoutLoopDetector()

    private static let lastWhoopExportKey = "lastWhoopExportDate"
    private static let lastMergedBundleStampKey = "lastMergedBundledWhoopStamp"

    public init(location: AppDatabaseLocation?, clock: AppClock) {
        self.fileService = location.map { WhoopDatabaseFileService(location: $0) }
        self.clock = clock
        self.lastWhoopExport = UserDefaults.standard.string(forKey: Self.lastWhoopExportKey).flatMap { ISODate($0) }
        self.peripheralUUID = UserDefaults.standard.string(forKey: Self.savedUUIDKey)
        super.init()
        // Open existing whoop.sqlite if already unlocked & on disk so UI shows counts immediately without touching BLE in UI tests.
        openExistingStoreIfAvailable()
    }

    public var centralStateLabel: String {
        guard central != nil else { return "notStarted (tap Connect)" }
        switch bluetoothState {
        case .unknown: return "unknown"
        case .resetting: return "resetting"
        case .unsupported: return "unsupported"
        case .unauthorized: return "unauthorized"
        case .poweredOff: return "poweredOff"
        case .poweredOn: return "poweredOn"
        @unknown default: return "unknown"
        }
    }

    public static var bundledWhoopDatabaseURL: URL? {
        Bundle.main.url(forResource: "whoop", withExtension: "sqlite")
    }

    public var hasBundledWhoopDatabase: Bool {
        Self.bundledWhoopDatabaseURL != nil
    }

    public var hasWhoopDatabase: Bool {
        fileService?.exists == true
    }

    public var db: Database? {
        store?.db
    }

    public var databasePath: String? {
        fileService?.exists == true ? fileService?.databaseURL.path : nil
    }

    public func invalidateDashboardCache() {
        snapshotCache.removeAll()
    }

    public func cachedDashboardSnapshot(for day: ISODate, fitnessRevision: Int) -> WhoopDashboardSnapshot? {
        let key = "\(day.string)|\(fitnessRevision)|\(autoDerivationRevision)"
        return snapshotCache[key]
    }

    public func loadDashboardSnapshot(for day: ISODate, fitnessDb: Database, fitnessRevision: Int) async -> WhoopDashboardSnapshot? {
        let key = "\(day.string)|\(fitnessRevision)|\(autoDerivationRevision)"
        if let hit = snapshotCache[key] { return hit }

        let fitPath = fitnessDb.path
        let whoopPath = databasePath
        if !fitPath.isEmpty && fitPath != ":memory:" {
            let built: WhoopDashboardSnapshot? = await Task.detached(priority: .userInitiated) {
                guard let fDb = try? Database(path: fitPath, readOnly: true) else { return nil }
                let wDb = whoopPath.flatMap { try? Database(path: $0, readOnly: true) }
                return try? WhoopDashboardPresenter.build(whoopDb: wDb, fitnessDb: fDb, on: day)
            }.value
            if let built {
                snapshotCache[key] = built
                return built
            }
        }
        let fallback = try? WhoopDashboardPresenter.build(whoopDb: db, fitnessDb: fitnessDb, on: day)
        if let fallback { snapshotCache[key] = fallback }
        return fallback
    }

    // MARK: Database Management (Independent of fitness.sqlite)

    private static func bundleStamp(for url: URL) -> String? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return nil }
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        return "\(size)-\(Int64(mtime))"
    }

    public func openExistingStoreIfAvailable() {
        guard let fileService else { return }
        foundWhoopFiles = fileService.filesInDocuments()
        let isUITesting = ProcessInfo.processInfo.arguments.contains("--uitesting")
        if !fileService.exists, !isUITesting, let bundled = Self.bundledWhoopDatabaseURL {
            try? fileService.importDatabase(from: bundled, today: clock.today())
            if let stamp = Self.bundleStamp(for: bundled) {
                UserDefaults.standard.set(stamp, forKey: Self.lastMergedBundleStampKey)
            }
        }
        guard fileService.exists else {
            store = nil
            substrateSummary = nil
            return
        }
        do {
            let opened = try fileService.openLiveStore()
            if !isUITesting, let opened, let bundled = Self.bundledWhoopDatabaseURL,
               let stamp = Self.bundleStamp(for: bundled),
               UserDefaults.standard.string(forKey: Self.lastMergedBundleStampKey) != stamp {
                _ = try? fileService.mergeDatabase(from: bundled, into: opened, nowSec: Int64(Date().timeIntervalSince1970))
                UserDefaults.standard.set(stamp, forKey: Self.lastMergedBundleStampKey)
            }
            store = opened
            invalidateDashboardCache()

            let dbPath = fileService.databaseURL.path
            workerQueue.async { [weak self] in
                guard let self else { return }
                self.worker.dbPath = dbPath
                self.worker.store = nil
                guard let bgStore = self.worker.ensureStore() else { return }
                if !isUITesting {
                    try? bgStore.runAutomaticWakeDerivation()
                }
                let sum = try? bgStore.summary()
                let insp = try? bgStore.inspect(limit: 5)
                let batt = (try? bgStore.batteryHistory(limit: 40)) ?? []
                if let latest = sum?.latestRecTs {
                    self.worker.coordinator?.seedFrontier(latestRecTs: latest)
                }
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.substrateSummary = sum
                    self.sqliteInspection = insp
                    self.batteryHistoryRows = batt
                    if let latest = sum?.latestRecTs {
                        self.syncProgress.frontierTs = Int64(latest)
                    }
                    if let pct = sum?.latestBatteryPct { self.batteryPct = pct }
                    if let chg = sum?.latestCharging { self.charging = chg }
                    self.invalidateDashboardCache()
                    self.autoDerivationRevision += 1
                }
            }
        } catch {
            faultWarning = "Could not open whoop.sqlite: \(error.localizedDescription)"
        }
    }

    public func refreshSummaryAndFiles() {
        guard let fileService else { return }
        foundWhoopFiles = fileService.filesInDocuments()
        if store == nil, fileService.exists {
            openExistingStoreIfAvailable()
        } else if store != nil {
            // Counting and sorting millions of 1 Hz rows must not hold the screen: read on the worker queue, publish on main.
            worker.dbPath = fileService.databaseURL.path
            workerQueue.async { [weak self] in
                guard let self, let bg = self.worker.ensureStore() else { return }
                let summary = try? bg.summary()
                let inspection = try? bg.inspect(limit: 5)
                let battery = (try? bg.batteryHistory(limit: 40)) ?? []
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.substrateSummary = summary
                    self.sqliteInspection = inspection
                    self.batteryHistoryRows = battery
                    if let latest = summary?.latestRecTs {
                        self.syncProgress.frontierTs = max(self.syncProgress.frontierTs ?? 0, Int64(latest))
                    }
                }
            }
        }
    }

    /// Initializes `Documents/whoop.sqlite` if not created yet and refreshes the 5-row SQLite diagnostic inspector.
    public func refreshDiagnosticInspection(createIfMissing: Bool = true) {
        guard let fileService else { return }
        if store == nil {
            if fileService.exists || createIfMissing {
                store = try? fileService.openOrCreateLiveStore()
            }
        }
        if let store {
            substrateSummary = try? store.summary()
            sqliteInspection = try? store.inspect(limit: 5)
        }
    }

    /// Runs `PRAGMA wal_checkpoint(TRUNCATE)` on `whoop.sqlite` and exports the checkpointed SQLite file for Mac inspection.
    public func exportCheckpointedDiagnosticDatabase() throws -> URL {
        guard let fileService else { throw ValidationError("App data folder unavailable") }
        if store == nil {
            store = try fileService.openOrCreateLiveStore()
        }
        guard let store else { throw ValidationError("Could not open whoop.sqlite") }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("whoop-diag-export-\(UUID().uuidString)")
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let tag = formatter.string(from: Date())
        let out = try fileService.exportCheckpointedSnapshot(from: store, timestampTag: tag, to: directory)
        let today = clock.today()
        lastWhoopExport = today
        UserDefaults.standard.set(today.string, forKey: Self.lastWhoopExportKey)
        refreshDiagnosticInspection(createIfMissing: false)
        return out
    }

    public func loadBundledWhoopData() throws {
        guard let url = Self.bundledWhoopDatabaseURL else {
            throw ValidationError("No bundled WHOOP database in this build")
        }
        try importWhoopDatabase(from: url)
    }

    public func importWhoopDatabase(from url: URL) throws {
        guard let fileService else { throw ValidationError("App data folder unavailable") }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        // Close open handles before atomic swap
        store = nil
        workerQueue.sync {
            worker.store = nil
        }
        try fileService.importDatabase(from: url, today: clock.today())
        openExistingStoreIfAvailable()
    }

    public func mergeWhoopDatabase(from url: URL) throws -> WhoopMergeResult {
        guard let fileService else { throw ValidationError("App data folder unavailable") }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        if store == nil {
            store = try fileService.openOrCreateLiveStore()
        }
        guard let store else { throw ValidationError("Could not open whoop.sqlite") }
        let nowSec = Int64(Date().timeIntervalSince1970)
        let res = try fileService.mergeDatabase(from: url, into: store, nowSec: nowSec)
        substrateSummary = try? store.summary()
        sqliteInspection = try? store.inspect(limit: 5)
        return res
    }

    public func exportWhoopDatabase() throws -> URL {
        guard let fileService else { throw ValidationError("App data folder unavailable") }
        if store == nil { openExistingStoreIfAvailable() }
        guard let store else { throw ValidationError("No WHOOP database to export yet") }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("whoop-export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let today = clock.today()
        let out = try fileService.export(from: store.db, today: today, to: directory)
        lastWhoopExport = today
        UserDefaults.standard.set(today.string, forKey: Self.lastWhoopExportKey)
        return out
    }

    // MARK: BLE Lifecycle

    public func ensureCentralStarted() {
        guard central == nil else { return }
        central = CBCentralManager(
            delegate: self,
            queue: bleQueue,
            options: [
                CBCentralManagerOptionRestoreIdentifierKey: Self.restoreID,
                CBCentralManagerOptionShowPowerAlertKey: true,
            ])
    }

    public func startScan() {
        ensureCentralStarted()
        guard let central, central.state == .poweredOn else {
            lastSyncNote = "Waiting for Bluetooth power on…"
            phase = .scanning
            return
        }
        discoveredDevices.removeAll()
        phase = .scanning
        lastSyncNote = "Scanning for WHOOP 4.0 / 5.0 / MG…"
        scanWithCurrentFamilyWindow()
    }

    public func stopScan() {
        scanRotationTask?.cancel()
        scanRotationTask = nil
        central?.stopScan()
        if phase == .scanning { phase = .idle }
    }

    public func connect(to device: DiscoveredWhoopDevice) {
        manualDisconnect = false
        stopScan()
        guard let peripheral = peripheralsByID[device.id] else { return }
        saveTarget(uuid: device.id, profile: device.profile)
        engageStandingConnect(peripheral: peripheral, profile: device.profile)
    }

    public func connectButtonTapped() {
        manualDisconnect = false
        faultWarning = nil
        bondGiveUp.reset()
        ensureCentralStarted()
        guard let central, central.state == .poweredOn else {
            phase = .scanning
            lastSyncNote = "Starting CoreBluetooth central…"
            return
        }
        connectCore(central: central)
    }

    public func disconnectButtonTapped() {
        manualDisconnect = true
        scanRotationTask?.cancel()
        scanRotationTask = nil
        central?.stopScan()
        if let p = activePeripheral {
            central?.cancelPeripheralConnection(p)
        }
        cmdToStrapChar = nil
        notifyChars.removeAll()
        pendingSubscribeCount = 0
        phase = .idle
        liveHrBpm = nil
        offloadActive = false
        lastSyncNote = "Disconnected (manual)"
    }

    public func reconnectSavedBand() {
        manualDisconnect = false
        ensureCentralStarted()
        guard let central, central.state == .poweredOn else { return }
        connectCore(central: central)
    }

    public func disconnectAndForget() {
        manualDisconnect = true
        scanRotationTask?.cancel()
        scanRotationTask = nil
        central?.stopScan()
        if let p = activePeripheral {
            central?.cancelPeripheralConnection(p)
        }
        activePeripheral = nil
        cmdToStrapChar = nil
        notifyChars.removeAll()
        pendingSubscribeCount = 0
        UserDefaults.standard.removeObject(forKey: Self.savedUUIDKey)
        peripheralUUID = nil
        phase = .idle
        connectedName = nil
        liveHrBpm = nil
        offloadActive = false
        lastSyncNote = "Disconnected & forgot saved strap"
    }

    public func forceHistoryDrain() {
        guard let char = cmdToStrapChar, let p = activePeripheral, coordinator != nil else {
            lastSyncNote = "Not connected yet — connecting first…"
            connectButtonTapped()
            return
        }
        let latest = substrateSummary?.latestRecTs
        workerQueue.async { [weak self] in
            guard let self, var coord = self.worker.coordinator else { return }
            coord.seedFrontier(latestRecTs: latest)
            let frame = coord.buildManualBackfillRequest()
            self.worker.coordinator = coord
            let snap = coord
            self.bleQueue.async {
                let wt: CBCharacteristicWriteType = char.properties.contains(.write) ? .withResponse : .withoutResponse
                p.writeValue(Data(frame), for: char, type: wt)
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.coordinator = snap
                self.syncProgress = snap.syncProgress
                self.lastSyncNote = snap.syncProgress.statusText()
            }
        }
    }

    public func triggerManualSync() {
        forceHistoryDrain()
    }

    @discardableResult
    public func triggerVibrationTest(loops: UInt8 = 1) -> Bool {
        triggerStrapBuzz(pattern: 2, loops: loops)
    }

    /// Sends a wrist-only haptic buzz frame to the connected WHOOP strap (never vibrates the iPhone).
    @discardableResult
    public func triggerStrapBuzz(pattern: UInt8 = 2, loops: UInt8 = 1) -> Bool {
        if let char = cmdToStrapChar, let p = activePeripheral, coordinator != nil {
            workerQueue.async { [weak self] in
                guard let self, var coord = self.worker.coordinator else { return }
                let frame = coord.buildBuzzRequest(pattern: pattern, loops: loops)
                self.worker.coordinator = coord
                self.bleQueue.async {
                    let wt: CBCharacteristicWriteType = char.properties.contains(.write) ? .withResponse : .withoutResponse
                    p.writeValue(Data(frame), for: char, type: wt)
                }
            }
            lastSyncNote = "Sent WHOOP wrist buzz (\(activeBandProfile.isGen5 ? "0x13" : "0x4F"))"
            return true
        }
        let fallback = WhoopCommands.cmdBuzz(seq: 1, pattern: pattern, overallLoop: loops, profile: activeBandProfile)
        return sendRawCommandFrame(fallback)
    }

    @discardableResult
    public func restartStrapConfirmed() -> Bool {
        guard let char = cmdToStrapChar, let p = activePeripheral, var coord = coordinator,
              let frame = try? coord.buildRestartStrapRequest(userConfirmed: true) else {
            lastSyncNote = "Connect WHOOP band first to send 0x1D restart"
            restartVerificationMessage = "Connect WHOOP band first before restarting."
            return false
        }
        coordinator = coord
        workerQueue.async { [weak self] in self?.worker.coordinator = coord }
        manualDisconnect = false
        awaitingRebootDisconnect = true
        awaitingRebootReconnect = false
        rebootRequestedAt = Date()
        restartVerificationMessage = "Sent 0x1D reboot command — waiting for band hardware reset…"
        writeFrame(frame, to: char, on: p)
        lastSyncNote = "Sent 0x1D Restart Band — verifying hardware disconnect & reboot…"
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 14_000_000_000)
            guard let self, self.awaitingRebootDisconnect, !self.awaitingRebootReconnect else { return }
            self.awaitingRebootDisconnect = false
            self.restartVerificationMessage = "Band stayed connected (no hardware reset observed within 14s). Try Restart Band again."
        }
        return true
    }

    @discardableResult
    public func readStrapAlarm() -> Bool {
        if let char = cmdToStrapChar, let p = activePeripheral, var coord = coordinator {
            let frame = coord.buildGetAlarmRequest(slot: 1)
            coordinator = coord
            workerQueue.async { [weak self] in self?.worker.coordinator = coord }
            writeFrame(frame, to: char, on: p)
            lastAlarmStatusText = "Requested 0x43 GET_ALARM_TIME from strap…"
            return true
        }
        lastAlarmStatusText = "Band offline — connect strap to read armed 0x43 alarm"
        return false
    }

    // MARK: Alarm reconciler

    /// The owner's weekly alarm schedule, read when a reconcile runs. Set by the session that owns the database.
    public var alarmScheduleProvider: (() -> [WhoopAlarmDaySchedule])?
    private var alarmReconcileInFlight = false
    private var alarmFollowUpWork: DispatchWorkItem?

    /// `0x42` stores one absolute time in the strap's clock, so after a reconnect, reboot, clock reset or the alarm ringing it can point at the
    /// wrong day. Reads `0x43`, compares it with the next scheduled occurrence in the strap's clock, and re-arms `0x42` when they differ.
    public func reconcileStrapAlarm(reason: String) {
        guard alarmScheduleProvider != nil, !alarmReconcileInFlight, cmdToStrapChar != nil, activePeripheral != nil else { return }
        alarmReconcileInFlight = true
        _ = readStrapAlarm()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.finishAlarmReconcile(reason: reason) }
    }

    private func finishAlarmReconcile(reason: String) {
        defer { alarmReconcileInFlight = false }
        guard let provider = alarmScheduleProvider, let coord = coordinator else { return }
        let now = Int64(Date().timeIntervalSince1970)
        let schedules = provider()
        let decision = WhoopAlarmReconciler.decide(
            schedules: schedules, nowWallSec: now, calendar: .current, strapClockDriftSec: strapClockDriftSec,
            strapArmedEpochSec: coord.lastAlarmActive == true ? coord.lastAlarmEpoch.map(Int64.init) : nil,
            strapAlarmActive: coord.lastAlarmActive)
        switch decision {
        case .needsRead, .nothingScheduled:
            break
        case .alreadyCorrect:
            lastAlarmStatusText = "Alarm checked (\(reason)): strap already holds the next occurrence"
        case .disarm:
            _ = disableStrapAlarm()
        case .rearm(let wall, let schedule):
            guard let frame = try? WhoopSilentAlarmCommands.buildSetAlarmFrame(
                wallAlarmEpochSec: wall, strapClockDriftSec: strapClockDriftSec, profile: activeBandProfile) else { break }
            _ = sendRawCommandFrame(frame)
            if schedule.mode == .smart,
               let poll = try? WhoopSilentAlarmCommands.buildSmartWakePollFrame(smartWindowMinutes: schedule.smartWindowMinutes, profile: activeBandProfile) {
                _ = sendRawCommandFrame(poll)
            }
            lastAlarmStatusText = "Alarm re-armed (\(reason)) for \(WhoopSyncProgressState.formatLocalTime(wall)) — reading back 0x43…"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in _ = self?.readStrapAlarm() }
        }
        scheduleAlarmFollowUp(after: schedules, now: now)
    }

    /// Checks again just after the next alarm should have rung, so a one-shot alarm that fired is re-armed for the following day.
    private func scheduleAlarmFollowUp(after schedules: [WhoopAlarmDaySchedule], now: Int64) {
        alarmFollowUpWork?.cancel()
        guard let next = WhoopAlarmReconciler.nextOccurrence(schedules: schedules, afterWallSec: now, calendar: .current) else { return }
        let work = DispatchWorkItem { [weak self] in self?.reconcileStrapAlarm(reason: "after alarm") }
        alarmFollowUpWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(Int(next.wallEpochSec - now) + 120), execute: work)
    }

    @discardableResult
    public func disableStrapAlarm() -> Bool {
        let frame = WhoopSilentAlarmCommands.buildDisableAlarmFrame(profile: activeBandProfile)
        let sent = sendRawCommandFrame(frame)
        lastAlarmStatusText = sent ? "Disarmed strap alarm (0x45 DISABLE_ALARM)" : "Saved disarmed state locally (connect strap to send 0x45)"
        return sent
    }

    public func toggleLiveHeartRate(_ enabled: Bool) {
        guard let char = cmdToStrapChar, let p = activePeripheral, var coord = coordinator else { return }
        let frame = coord.buildRealtimeHrToggle(on: enabled)
        coordinator = coord
        workerQueue.async { [weak self] in self?.worker.coordinator = coord }
        writeFrame(frame, to: char, on: p)
        if !enabled { liveHrBpm = nil }
    }

    public var activeBandProfile: WhoopBandProfile {
        UserDefaults.standard.string(forKey: Self.savedProfileKey) == "gen4" ? .gen4 : .gen5
    }

    @discardableResult
    public func sendRawCommandFrame(_ frame: [UInt8]) -> Bool {
        guard let char = cmdToStrapChar, let p = activePeripheral else { return false }
        writeFrame(frame, to: char, on: p)
        return true
    }

    public func sendBackgroundHighFreqPrompt() {
        guard let char = cmdToStrapChar, let p = activePeripheral, var coord = coordinator else { return }
        if let frame = coord.buildHighFreqSyncPrompt() {
            coordinator = coord
            writeFrame(frame, to: char, on: p)
        }
    }

    // MARK: 5-Step connectCore & StandingConnect

    private func connectCore(central: CBCentralManager) {
        guard !bondGiveUp.stillPaused(now: Date()) else {
            faultWarning = "Bond refusal pause active. Forget WHOOP in iOS Settings → Bluetooth and re-pair."
            phase = .error
            return
        }

        let savedProfileRaw = UserDefaults.standard.string(forKey: Self.savedProfileKey)
        let preferredProfile: WhoopBandProfile = savedProfileRaw == "gen4" ? .gen4 : .gen5

        // Step 1: Already restored active peripheral
        if let p = activePeripheral, p.state == .connected {
            engageStandingConnect(peripheral: p, profile: preferredProfile)
            return
        }

        // Step 2: Saved peripheral UUID via retrievePeripherals(withIdentifiers:)
        if let uuidStr = UserDefaults.standard.string(forKey: Self.savedUUIDKey),
           let uuid = UUID(uuidString: uuidStr),
           let known = central.retrievePeripherals(withIdentifiers: [uuid]).first {
            peripheralsByID[known.identifier] = known
            engageStandingConnect(peripheral: known, profile: preferredProfile)
            return
        }

        // Step 3 & 4: System-connected GATT peripherals matching Gen5, Maverick, Gen4, or FD4B
        let allServiceCBUUIDs = Self.allWhoopServiceCBUUIDs
        let sysConnected = central.retrieveConnectedPeripherals(withServices: allServiceCBUUIDs)
        if let sys = sysConnected.first {
            let prof = Self.inferProfile(name: sys.name, serviceUUIDs: nil) ?? preferredProfile
            peripheralsByID[sys.identifier] = sys
            saveTarget(uuid: sys.identifier, profile: prof)
            engageStandingConnect(peripheral: sys, profile: prof)
            return
        }

        // Step 5: Background-safe service-UUID scan with 8s family rotation (including 16-bit FD4B)
        startScan()
    }

    private func engageStandingConnect(peripheral: CBPeripheral, profile: WhoopBandProfile) {
        activePeripheral = peripheral
        peripheralUUID = peripheral.identifier.uuidString
        peripheral.delegate = self
        connectedName = peripheral.name ?? "WHOOP Strap"
        if coordinator == nil || coordinator?.profile != profile {
            let fresh = WhoopSessionCoordinator(profile: profile, deviceID: "")
            coordinator = fresh
            let dbPath = fileService?.databaseURL.path
            workerQueue.async { [weak self] in
                self?.worker.coordinator = fresh
                if let dbPath { self?.worker.dbPath = dbPath }
            }
        }
        if store == nil, let fileService {
            store = try? fileService.openOrCreateLiveStore()
            if let store {
                substrateSummary = try? store.summary()
                sqliteInspection = try? store.inspect(limit: 5)
            }
        }
        if peripheral.state == .connected {
            phase = .discovering
            peripheral.discoverServices(Self.allWhoopServiceCBUUIDs)
        } else {
            phase = .connecting
            central?.connect(peripheral, options: [
                CBConnectPeripheralOptionNotifyOnConnectionKey: true,
                CBConnectPeripheralOptionNotifyOnDisconnectionKey: true,
            ])
        }
    }

    private func scanWithCurrentFamilyWindow() {
        guard let central, central.state == .poweredOn else { return }
        let groups: [[CBUUID]] = [
            [CBUUID(string: WhoopGattProfile.gen5.service), CBUUID(string: WhoopGattProfile.maverick.service), CBUUID(string: WhoopGattProfile.whoopAdvService16Bit)],
            [CBUUID(string: WhoopGattProfile.gen4.service), CBUUID(string: WhoopGattProfile.whoopAdvService16Bit)],
        ]
        let targetServices = groups[scanRotationIndex % groups.count]
        scanRotationIndex += 1
        central.scanForPeripherals(withServices: targetServices, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])

        scanRotationTask?.cancel()
        scanRotationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard let self, !Task.isCancelled, self.phase == .scanning else { return }
            self.scanWithCurrentFamilyWindow()
        }
    }

    private func saveTarget(uuid: UUID, profile: WhoopBandProfile) {
        peripheralUUID = uuid.uuidString
        UserDefaults.standard.set(uuid.uuidString, forKey: Self.savedUUIDKey)
        UserDefaults.standard.set(profile.isGen5 ? "gen5" : "gen4", forKey: Self.savedProfileKey)
    }

    private static func channelForCharacteristic(_ uuidString: String) -> WhoopBleChannel {
        let u = uuidString.uppercased()
        if u == WhoopGattProfile.gen5.cmdFrom.uppercased()
            || u == WhoopGattProfile.maverick.cmdFrom.uppercased()
            || u == WhoopGattProfile.gen4.cmdFrom.uppercased() {
            return .cmd
        }
        if u == WhoopGattProfile.gen5.events.uppercased()
            || u == WhoopGattProfile.maverick.events.uppercased()
            || u == WhoopGattProfile.gen4.events.uppercased() {
            return .events
        }
        return .data
    }

    private func writeFrame(_ bytes: [UInt8], to characteristic: CBCharacteristic, on peripheral: CBPeripheral) {
        let writeType: CBCharacteristicWriteType = characteristic.properties.contains(.write) ? .withResponse : .withoutResponse
        peripheral.writeValue(Data(bytes), for: characteristic, type: writeType)
    }

    private static var allWhoopServiceCBUUIDs: [CBUUID] {
        [
            CBUUID(string: WhoopGattProfile.gen5.service),
            CBUUID(string: WhoopGattProfile.maverick.service),
            CBUUID(string: WhoopGattProfile.gen4.service),
            CBUUID(string: WhoopGattProfile.whoopAdvService16Bit),
        ]
    }

    private static func inferProfile(name: String?, serviceUUIDs: [CBUUID]?) -> WhoopBandProfile? {
        if let uuids = serviceUUIDs {
            let strs = Set(uuids.map { $0.uuidString.uppercased() })
            if strs.contains(WhoopGattProfile.gen5.service.uppercased()) || strs.contains(WhoopGattProfile.maverick.service.uppercased()) {
                return .gen5
            }
            if strs.contains(WhoopGattProfile.gen4.service.uppercased()) {
                return .gen4
            }
        }
        if let n = name?.uppercased() {
            if n.contains("WHOOP 5") || n.contains("MAVERICK") || n.contains("MG") { return .gen5 }
            if n.contains("WHOOP") { return .gen5 }
        }
        return nil
    }
}

extension WhoopBLEManager: CBCentralManagerDelegate {
    nonisolated public func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restored = (dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral]) ?? []
        Task { @MainActor in
            for p in restored {
                self.peripheralsByID[p.identifier] = p
                self.activePeripheral = p
                self.peripheralUUID = p.identifier.uuidString
                p.delegate = self
                self.restoreNeedsResubscribe = true
            }
        }
    }

    nonisolated public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let st = central.state
        Task { @MainActor in
            self.bluetoothState = st
            guard st == .poweredOn else {
                if st == .unauthorized {
                    self.faultWarning = "Bluetooth permission denied. Enable Bluetooth in Settings."
                }
                // Preserve active/saved reconnect intent across transient OS/LiveContainer permission blips
                return
            }
            if self.store == nil {
                self.openExistingStoreIfAvailable()
            }
            guard !self.manualDisconnect else { return }
            if self.phase == .scanning {
                self.scanWithCurrentFamilyWindow()
            } else if self.activePeripheral != nil || UserDefaults.standard.string(forKey: Self.savedUUIDKey) != nil {
                self.connectCore(central: central)
            }
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                           advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let advUUIDs = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]
        let advName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        Task { @MainActor in
            self.peripheralsByID[peripheral.identifier] = peripheral
            let profile = Self.inferProfile(name: advName, serviceUUIDs: advUUIDs) ?? .gen5
            let item = DiscoveredWhoopDevice(
                id: peripheral.identifier,
                name: advName ?? "WHOOP (\(peripheral.identifier.uuidString.prefix(6)))",
                rssi: RSSI.intValue,
                profile: profile)
            if let idx = self.discoveredDevices.firstIndex(where: { $0.id == item.id }) {
                self.discoveredDevices[idx] = item
            } else {
                self.discoveredDevices.append(item)
            }

            if !self.manualDisconnect,
               let saved = UserDefaults.standard.string(forKey: Self.savedUUIDKey),
               saved == peripheral.identifier.uuidString {
                self.stopScan()
                self.engageStandingConnect(peripheral: peripheral, profile: profile)
            }
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            self.faultWarning = nil
            self.peripheralUUID = peripheral.identifier.uuidString
            self.connectedName = peripheral.name ?? "WHOOP Strap"
            self.pendingSubscribeCount = 0
            self.notifyChars.removeAll()
            self.phase = .discovering
            peripheral.delegate = self
            peripheral.discoverServices(Self.allWhoopServiceCBUUIDs)
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription ?? "Connection failed"
        Task { @MainActor in
            if msg.localizedCaseInsensitiveContains("peer removed pairing") || msg.localizedCaseInsensitiveContains("encryption") {
                _ = self.bondGiveUp.recordRefusal(authRefusal: true, now: Date())
                self.faultWarning = "Stale iOS Bluetooth bond detected. Forget WHOOP in iOS Settings → Bluetooth, then reconnect."
                self.phase = .error
                return
            }
            guard !self.manualDisconnect else {
                self.phase = .idle
                return
            }
            // StandingConnect: re-issue connect() so CoreBluetooth auto-completes when strap returns in range
            self.phase = .reconnecting
            central.connect(peripheral, options: [
                CBConnectPeripheralOptionNotifyOnConnectionKey: true,
                CBConnectPeripheralOptionNotifyOnDisconnectionKey: true,
            ])
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in
            self.coordinator?.discardActiveBurstOnDisconnect()
            self.workerQueue.async { [weak self] in
                self?.worker.coordinator?.discardActiveBurstOnDisconnect()
                self?.worker.cmdChar = nil
            }
            if let coord = self.coordinator {
                self.burst = coord.burstTelemetry
            }
            self.offloadActive = false
            self.liveHrBpm = nil
            self.cmdToStrapChar = nil
            self.notifyChars.removeAll()
            self.pendingSubscribeCount = 0

            if self.awaitingRebootDisconnect {
                self.awaitingRebootDisconnect = false
                self.awaitingRebootReconnect = true
                self.restartVerificationMessage = "Band powered down for reboot — waiting for fresh reconnect & handshake…"
            }

            // StandingConnect: immediately post zero-radio-duty pending connect unless user explicitly disconnected/forgot
            let matchesSaved = UserDefaults.standard.string(forKey: Self.savedUUIDKey) == peripheral.identifier.uuidString
                || self.activePeripheral?.identifier == peripheral.identifier
            if !self.manualDisconnect, matchesSaved, !self.bondGiveUp.stillPaused(now: Date()) {
                self.phase = .reconnecting
                self.lastSyncNote = "Waiting for WHOOP in range (StandingConnect)…"
                central.connect(peripheral, options: [
                    CBConnectPeripheralOptionNotifyOnConnectionKey: true,
                    CBConnectPeripheralOptionNotifyOnDisconnectionKey: true,
                ])
            } else {
                self.phase = .idle
            }
        }
    }
}

extension WhoopBLEManager: CBPeripheralDelegate {
    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        Task { @MainActor in
            guard let services = peripheral.services else { return }
            for svc in services {
                let idUpper = svc.uuid.uuidString.uppercased()
                if idUpper == WhoopGattProfile.gen5.service.uppercased() || idUpper == WhoopGattProfile.maverick.service.uppercased() {
                    if self.coordinator?.profile != .gen5 {
                        let fresh = WhoopSessionCoordinator(profile: .gen5, deviceID: "")
                        self.coordinator = fresh
                        self.workerQueue.async { [weak self] in self?.worker.coordinator = fresh }
                    }
                    self.saveTarget(uuid: peripheral.identifier, profile: .gen5)
                } else if idUpper == WhoopGattProfile.gen4.service.uppercased() {
                    if self.coordinator?.profile != .gen4 {
                        let fresh = WhoopSessionCoordinator(profile: .gen4, deviceID: "")
                        self.coordinator = fresh
                        self.workerQueue.async { [weak self] in self?.worker.coordinator = fresh }
                    }
                    self.saveTarget(uuid: peripheral.identifier, profile: .gen4)
                }
                peripheral.discoverCharacteristics(nil, for: svc)
            }
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        Task { @MainActor in
            guard let chars = service.characteristics else { return }
            let gatt = (self.coordinator?.profile.isGen5 == false) ? WhoopGattProfile.gen4 : WhoopGattProfile.gen5
            let notifySet: Set<String> = [
                gatt.cmdFrom.uppercased(),
                gatt.events.uppercased(),
                gatt.data.uppercased(),
                WhoopGattProfile.maverick.cmdFrom.uppercased(),
                WhoopGattProfile.maverick.events.uppercased(),
                WhoopGattProfile.maverick.data.uppercased(),
            ]
            let cmdToSet: Set<String> = [
                gatt.cmdTo.uppercased(),
                WhoopGattProfile.maverick.cmdTo.uppercased(),
            ]

            self.phase = .subscribing
            for c in chars {
                let u = c.uuid.uuidString.uppercased()
                if cmdToSet.contains(u) {
                    self.cmdToStrapChar = c
                    self.workerQueue.async { [weak self] in self?.worker.cmdChar = c }
                } else if notifySet.contains(u) {
                    self.notifyChars.append(c)
                    if self.restoreNeedsResubscribe && c.isNotifying {
                        // Force fresh CCCD write after state restoration (`setNotifyValue(false)` -> `true`)
                        peripheral.setNotifyValue(false, for: c)
                    }
                    self.pendingSubscribeCount += 1
                    peripheral.setNotifyValue(true, for: c)
                }
            }
            self.restoreNeedsResubscribe = false
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        let errText = error?.localizedDescription
        Task { @MainActor in
            if let errText {
                if errText.localizedCaseInsensitiveContains("insufficient") || errText.localizedCaseInsensitiveContains("encryption") {
                    _ = self.bondGiveUp.recordRefusal(authRefusal: true, now: Date())
                    self.faultWarning = "CCCD subscription refused (encryption/bond error). Forget WHOOP in iOS Settings → Bluetooth."
                    self.phase = .error
                    return
                }
            }
            if self.pendingSubscribeCount > 0 { self.pendingSubscribeCount -= 1 }
            if self.pendingSubscribeCount == 0, let cmdChar = self.cmdToStrapChar, var coord = self.coordinator {
                self.phase = .settingUp
                coord.seedFrontier(latestRecTs: self.substrateSummary?.latestRecTs)
                let bootFrames = coord.onLinkReady()
                self.coordinator = coord
                let seeded = coord
                let dbPath = self.fileService?.databaseURL.path
                self.workerQueue.async { [weak self] in
                    self?.worker.coordinator = seeded
                    self?.worker.cmdChar = cmdChar
                    if let dbPath { self?.worker.dbPath = dbPath }
                }
                self.handshake = coord.handshakeTelemetry
                self.burst = coord.burstTelemetry
                self.syncProgress = coord.syncProgress
                for f in bootFrames {
                    self.writeFrame(f, to: cmdChar, on: peripheral)
                }
                self.phase = .listening
                self.lastSyncNote = "Connected · sent handshake"
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.reconcileStrapAlarm(reason: "connect") }
            }
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value, !data.isEmpty else { return }
        let bytes = [UInt8](data)
        let charUUID = characteristic.uuid.uuidString
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)

        workerQueue.async { [weak self] in
            guard let self else { return }
            if self.worker.dbPath == nil, let loc = self.fileService?.databaseURL.path {
                self.worker.dbPath = loc
            }
            guard var localCoord = self.worker.coordinator,
                  let bgStore = self.worker.ensureStore() else { return }
            // Only one holder of the coordinator while it changes, so the pending batch is never copied per packet.
            self.worker.coordinator = nil
            let cmdChar = self.worker.cmdChar
            let channel = Self.channelForCharacteristic(charUUID)
            do {
                let out: WhoopCoordinatorOutput
                do {
                    out = try localCoord.receiveRawDataFromStrap(bytes, channel: channel, store: bgStore, nowMs: nowMs)
                } catch {
                    self.worker.coordinator = localCoord
                    throw error
                }
                self.worker.coordinator = localCoord
                if let cmdChar, !out.txFrames.isEmpty {
                    self.bleQueue.async {
                        let writeType: CBCharacteristicWriteType = cmdChar.properties.contains(.write) ? .withResponse : .withoutResponse
                        for tx in out.txFrames {
                            peripheral.writeValue(Data(tx), for: cmdChar, type: writeType)
                        }
                    }
                }

                var refreshedSummary: WhoopSubstrateSummary?
                var refreshedInspection: WhoopSqliteInspectionSnapshot?
                var refreshedBattery: [WhoopBatteryRow]?
                if out.historyCompleted {
                    try? bgStore.runAutomaticWakeDerivation()
                    refreshedSummary = try? bgStore.summary()
                    refreshedInspection = try? bgStore.inspect(limit: 5)
                    refreshedBattery = (try? bgStore.batteryHistory(limit: 40)) ?? []
                    if let latest = refreshedSummary?.latestRecTs {
                        localCoord.seedFrontier(latestRecTs: latest)
                        self.worker.coordinator = localCoord
                    }
                }

                let alarmKey = "\(localCoord.lastAlarmActive.map { String($0) } ?? "-")/\(localCoord.lastAlarmEpoch ?? 0)"
                let alarmChanged = alarmKey != self.worker.lastAlarmKey
                self.worker.lastAlarmKey = alarmKey
                let shouldPushProgress = self.worker.progressThrottle.shouldPublish(
                    nowMs: nowMs,
                    force: out.historyCompleted || !localCoord.offloadActive || alarmChanged)
                let needsMainHop = shouldPushProgress || out.liveHr != nil || localCoord.corruptionTripped
                guard needsMainHop else { return }

                let updatedCoord = localCoord
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.coordinator = updatedCoord
                    if self.awaitingRebootReconnect, updatedCoord.firmwareVersion != nil {
                        self.awaitingRebootReconnect = false
                        let secs = self.rebootRequestedAt.map { max(1, Int(Date().timeIntervalSince($0).rounded())) } ?? 0
                        self.restartVerificationMessage = "✓ WHOOP Band Reboot Confirmed (reconnected & shook hands in \(secs)s)."
                    }

                    if updatedCoord.corruptionTripped {
                        self.faultWarning = "High BLE frame corruption (>20%). Reconnecting cleanly…"
                        self.central?.cancelPeripheralConnection(peripheral)
                        return
                    }

                    if let hr = out.liveHr {
                        self.liveHrBpm = hr.hrBpm
                        if !hr.rrMs.isEmpty {
                            self.liveRrMs.append(contentsOf: hr.rrMs)
                            if self.liveRrMs.count > 240 {
                                self.liveRrMs.removeFirst(self.liveRrMs.count - 240)
                            }
                        }
                        let ts = hr.tsEpoch > 0 ? Int64(hr.tsEpoch) : Int64(nowMs / 1000)
                        self.liveSessionHrSamples.append((tsSec: ts, bpm: hr.hrBpm))
                        if self.liveSessionHrSamples.count > 10_800 {
                            self.liveSessionHrSamples.removeFirst(self.liveSessionHrSamples.count - 10_800)
                        }
                        self.onLiveHeartRateSample?(hr.hrBpm, ts)
                    }

                    if shouldPushProgress {
                        self.handshake = updatedCoord.handshakeTelemetry
                        self.burst = updatedCoord.burstTelemetry
                        self.isMaverick = updatedCoord.isMaverick
                        if let s = updatedCoord.serialNumber { self.serialNumber = s }
                        if let pct = updatedCoord.batteryPct { self.batteryPct = pct }
                        if let chg = updatedCoord.charging { self.charging = chg }
                        if let w = updatedCoord.wristOn { self.wristOn = w }
                        self.strapClockDriftSec = updatedCoord.strapClockDriftSec
                        self.offloadActive = updatedCoord.offloadActive
                        self.syncProgress = updatedCoord.syncProgress
                        if let alAct = updatedCoord.lastAlarmActive {
                            if alAct, let alEp = updatedCoord.lastAlarmEpoch {
                                self.lastAlarmStatusText = "✓ Confirmed on WHOOP Strap: Alarm armed for \(WhoopSyncProgressState.formatLocalTime(Int64(alEp)))"
                            } else {
                                self.lastAlarmStatusText = "✓ Confirmed on WHOOP Strap: Alarm disarmed"
                            }
                        }
                        if updatedCoord.burstTelemetry.lastAckWasNack == true {
                            self.lastSyncNote = "Burst rejected · NACK 0x17 (\(updatedCoord.burstTelemetry.lastAckVerdict))"
                        } else {
                            self.lastSyncNote = updatedCoord.syncProgress.statusText()
                        }
                    }

                    if out.historyCompleted {
                        self.reconcileStrapAlarm(reason: "sync")
                        if let refreshedSummary { self.substrateSummary = refreshedSummary }
                        if let refreshedInspection { self.sqliteInspection = refreshedInspection }
                        if let refreshedBattery { self.batteryHistoryRows = refreshedBattery }
                        self.invalidateDashboardCache()
                        self.autoDerivationRevision += 1
                    }
                }
            } catch {
                let msg = error.localizedDescription
                Task { @MainActor [weak self] in
                    self?.faultWarning = msg
                }
            }
        }
    }
}
