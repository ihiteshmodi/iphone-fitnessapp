import Foundation

/// One database call, as the profiler lists it.
public struct DbCall: Identifiable, Equatable {
    public enum Kind: Equatable { case read, write }

    public let id: Int
    public let startedAt: Date
    public let database: String
    public let sql: String
    public let caller: String
    public var kind: Kind
    public var rowCount: Int
    public var milliseconds: Double
    public var failed: Bool
}

/// Records recent and in-flight database calls so a slow screen can be spotted. Off by default; when off it costs one flag check per call.
public final class DbCallProfiler: @unchecked Sendable {
    public static let shared = DbCallProfiler(capacity: 300)

    public var isEnabled: Bool {
        get { lock.lock(); defer { lock.unlock() }; return enabled }
        set { lock.lock(); enabled = newValue; lock.unlock() }
    }

    private let capacity: Int
    private let lock = NSLock()
    private var enabled = false
    private var nextID = 0
    private var finished: [DbCall] = []
    private var inFlight: [Int: DbCall] = [:]

    public init(capacity: Int = 300) { self.capacity = max(1, capacity) }

    public func begin(sql: String, database: String, caller: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        nextID += 1
        inFlight[nextID] = DbCall(id: nextID, startedAt: Date(), database: database, sql: Self.tidy(sql), caller: caller,
                                  kind: .read, rowCount: 0, milliseconds: 0, failed: false)
        return nextID
    }

    public func end(_ token: Int, kind: DbCall.Kind, rowCount: Int, failed: Bool) {
        lock.lock(); defer { lock.unlock() }
        guard var call = inFlight.removeValue(forKey: token) else { return }
        call.kind = kind
        call.rowCount = rowCount
        call.failed = failed
        call.milliseconds = Date().timeIntervalSince(call.startedAt) * 1000
        finished.append(call)
        if finished.count > capacity { finished.removeFirst(finished.count - capacity) }
    }

    /// Newest first.
    public func recent(limit: Int = 300) -> [DbCall] {
        lock.lock(); defer { lock.unlock() }
        return Array(finished.reversed().prefix(limit))
    }

    public func active() -> [DbCall] {
        lock.lock(); defer { lock.unlock() }
        return inFlight.values.sorted { $0.startedAt < $1.startedAt }
    }

    public func clear() {
        lock.lock(); defer { lock.unlock() }
        finished.removeAll()
        inFlight.removeAll()
    }

    private static func tidy(_ sql: String) -> String {
        let flat = sql.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return flat.count > 200 ? String(flat.prefix(200)) + "…" : flat
    }
}
