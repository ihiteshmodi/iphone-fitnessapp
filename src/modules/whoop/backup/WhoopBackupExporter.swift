import Foundation

public enum WhoopBackupVariant: Equatable, Sendable {
    /// Lossless copy of every table.
    case full
    /// Same, but the raw debug frames (`raw_archive_frames`, `samples`, `events`) are emptied.
    case slim

    /// Tables a slim backup empties (the same rule as `WhoopDatabaseFileService.createSlimBundledCopy`).
    public static let slimEmptiedTables = ["raw_archive_frames", "samples", "events"]
}

public enum WhoopBackupProgress: Equatable, Sendable {
    /// Making a consistent copy of the live database (cannot report a percentage).
    case preparing
    case compressing(percent: Int)
    case checking
}

extension WhoopBackupProgress {
    /// The line shown under the export buttons. Only the first phase counts seconds, because copying cannot report a percentage.
    public func statusText(elapsedSeconds: Int = 0) -> String {
        switch self {
        case .preparing: return "Preparing a safe copy… \(max(0, elapsedSeconds)) s"
        case .compressing(let percent): return "Compressing \(min(100, max(0, percent)))%"
        case .checking: return "Checking the file…"
        }
    }
}

/// Writes the WHOOP database as a `.sqlite.gz`, and only hands the file back once it has been unpacked again and proven
/// to hold the same data. Any doubt throws and removes every file it made.
public struct WhoopBackupExporter {
    /// Test seam: runs on the finished `.gz` just before the self-check.
    var beforeSelfCheck: ((URL) throws -> Void)?

    public init() {}

    /// Reads `sourcePath` through its own read-only connection, so the live connection is never touched.
    public func export(
        sourcePath: String,
        variant: WhoopBackupVariant,
        today: ISODate,
        to directory: URL,
        progress: @escaping (WhoopBackupProgress) -> Void
    ) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let copy = directory.appendingPathComponent(".whoop-copy-\(id).sqlite")
        let unpacked = directory.appendingPathComponent(".whoop-check-\(id).sqlite")
        let target = Self.freeName(in: directory, today: today, variant: variant)
        var succeeded = false
        defer {
            for url in [copy, unpacked] { Self.removeWithSidecars(url) }
            if !succeeded { try? fm.removeItem(at: target) }
        }

        progress(.preparing)
        let expected = try Self.makeCopy(of: sourcePath, variant: variant, at: copy)

        var lastPercent = -1
        try GzipFile.compress(from: copy, to: target) { fraction in
            let percent = Int((fraction * 100).rounded(.down))
            guard percent > lastPercent else { return }
            lastPercent = percent
            progress(.compressing(percent: percent))
        }
        Self.removeWithSidecars(copy)

        progress(.checking)
        try beforeSelfCheck?(target)
        try Self.selfCheck(gz: target, unpackedAt: unpacked, expected: expected)
        succeeded = true
        return target
    }

    // MARK: Steps

    /// A compact, self-contained copy (no WAL file) plus the row count of every table in it.
    private static func makeCopy(of sourcePath: String, variant: WhoopBackupVariant, at copy: URL) throws -> [String: Int] {
        guard FileManager.default.fileExists(atPath: sourcePath) else { throw ValidationError("No WHOOP database to export yet") }
        do {
            // Opened normally rather than read-only (nothing is written): a write-ahead database cannot always be opened read-only.
            let live = try Database(path: sourcePath)
            try live.execute("VACUUM INTO ?", [.text(copy.path)])
        }
        let db = try Database(path: copy.path)
        _ = try db.query("PRAGMA journal_mode = DELETE")
        if variant == .slim {
            let existing = Set(try tableNames(db))
            try db.transaction {
                for table in WhoopBackupVariant.slimEmptiedTables where existing.contains(table) {
                    try db.execute("DELETE FROM \"\(table)\"")
                }
            }
            try db.execute("VACUUM")
        }
        return try rowCounts(db)
    }

    private static func selfCheck(gz: URL, unpackedAt unpacked: URL, expected: [String: Int]) throws {
        do {
            try GzipFile.decompress(from: gz, to: unpacked)
            let db = try Database(path: unpacked.path)
            let integrity = try db.query("PRAGMA integrity_check").map { $0.text("integrity_check") }
            guard integrity == ["ok"] else { throw ValidationError(failedCheck("the database inside did not pass its integrity check")) }
            let actual = try rowCounts(db)
            for table in Set(expected.keys).union(actual.keys).sorted() where expected[table] != actual[table] {
                throw ValidationError(failedCheck("table \(table) has \(actual[table] ?? 0) rows but should have \(expected[table] ?? 0)"))
            }
        } catch let error as ValidationError where error.message.hasPrefix(failedCheckPrefix) {
            throw error
        } catch {
            throw ValidationError(failedCheck("the file could not be unpacked again (\((error as? ValidationError)?.message ?? error.localizedDescription))"))
        }
    }

    private static let failedCheckPrefix = "The WHOOP backup failed its check"

    private static func failedCheck(_ reason: String) -> String {
        "\(failedCheckPrefix) and was not shared: \(reason). Nothing was changed; please try again."
    }

    private static func tableNames(_ db: Database) throws -> [String] {
        try db.query("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name").map { $0.text("name") }
    }

    private static func rowCounts(_ db: Database) throws -> [String: Int] {
        var counts: [String: Int] = [:]
        for table in try tableNames(db) {
            counts[table] = try db.query("SELECT COUNT(*) AS c FROM \"\(table)\"").first?.int("c") ?? 0
        }
        return counts
    }

    private static func freeName(in directory: URL, today: ISODate, variant: WhoopBackupVariant) -> URL {
        let base = "whoop-\(today)" + (variant == .slim ? "-slim" : "")
        var target = directory.appendingPathComponent("\(base).sqlite.gz")
        var suffix = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = directory.appendingPathComponent("\(base)-\(suffix).sqlite.gz")
            suffix += 1
        }
        return target
    }

    private static func removeWithSidecars(_ url: URL) {
        for suffix in ["", "-wal", "-shm", "-journal"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }
    }
}
