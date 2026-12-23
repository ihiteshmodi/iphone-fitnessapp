import CryptoKit
import Foundation

public struct WhoopBatteryRow: Equatable, Sendable {
    public let deviceID: String
    public let ts: Int
    public let batteryPct: Double?
    public let charging: Bool?
    public let wristOn: Bool?
    public let millivolts: Int?
    public let chargeUnits: Int?
    public let source: String

    public init(deviceID: String = "", ts: Int, batteryPct: Double?, charging: Bool?, wristOn: Bool?,
                millivolts: Int?, chargeUnits: Int?, source: String) {
        self.deviceID = deviceID
        self.ts = ts
        self.batteryPct = batteryPct
        self.charging = charging
        self.wristOn = wristOn
        self.millivolts = millivolts
        self.chargeUnits = chargeUnits
        self.source = source
    }
}

public struct WhoopBacklogRow: Equatable, Sendable {
    public let deviceID: String
    public let ts: Int
    public let written: Int
    public let used: Int
    public let capacity: Int
    public let trimPage: Int
    public let wrapCount: Int
    public let freeRecords: Int
    public let deviceFamily: String

    public init(deviceID: String = "", ts: Int, written: Int, used: Int, capacity: Int,
                trimPage: Int, wrapCount: Int, freeRecords: Int, deviceFamily: String) {
        self.deviceID = deviceID
        self.ts = ts
        self.written = written
        self.used = used
        self.capacity = capacity
        self.trimPage = trimPage
        self.wrapCount = wrapCount
        self.freeRecords = freeRecords
        self.deviceFamily = deviceFamily
    }
}

public struct WhoopRawArchiveRow: Equatable, Sendable {
    public let deviceID: String
    public let counter: Int?
    public let packetType: Int
    public let recTs: Int?
    public let capturedAtMs: Int64
    public let reason: String
    public let frame: Data

    public init(deviceID: String = "", counter: Int?, packetType: Int, recTs: Int?,
                capturedAtMs: Int64, reason: String, frame: Data) {
        self.deviceID = deviceID
        self.counter = counter
        self.packetType = packetType
        self.recTs = recTs
        self.capturedAtMs = capturedAtMs
        self.reason = reason
        self.frame = frame
    }
}

public struct WhoopLiveCoverageRow: Equatable, Sendable {
    public let startTs: Int
    public let endTs: Int
    public let steps: Int
    public let day: String
    public let source: String
    public let deviceID: String

    public init(startTs: Int, endTs: Int, steps: Int, day: String, source: String = "band", deviceID: String = "") {
        self.startTs = startTs
        self.endTs = endTs
        self.steps = steps
        self.day = day
        self.source = source
        self.deviceID = deviceID
    }
}

public struct WhoopEventRow: Equatable, Sendable {
    public let deviceID: String
    public let rawInnerHex: String
    public let info: WhoopEventInfo
    public let capturedAtMs: Int64

    public init(deviceID: String = "", rawInnerHex: String, info: WhoopEventInfo, capturedAtMs: Int64) {
        self.deviceID = deviceID
        self.rawInnerHex = rawInnerHex
        self.info = info
        self.capturedAtMs = capturedAtMs
    }
}

public struct WhoopSyncBatch: Equatable, Sendable {
    public var deviceID: String
    public var gen4Records: [WhoopR24Record]
    public var gen4R10Records: [WhoopR10Lite]
    public var gen5Samples: [WhoopGen5HistorySample]
    public var ecgRawPackets: [WhoopLabradorR16Raw]
    public var archives: [WhoopRawArchiveRow]
    public var events: [WhoopEventRow]
    public var batteryRows: [WhoopBatteryRow]
    public var backlogRows: [WhoopBacklogRow]
    public var liveCoverageSpans: [WhoopLiveCoverageRow]
    public var trimTokenHex: String?
    public var capturedAtMs: Int64

    public init(deviceID: String = "", gen4Records: [WhoopR24Record] = [], gen4R10Records: [WhoopR10Lite] = [],
                gen5Samples: [WhoopGen5HistorySample] = [], ecgRawPackets: [WhoopLabradorR16Raw] = [],
                archives: [WhoopRawArchiveRow] = [], events: [WhoopEventRow] = [],
                batteryRows: [WhoopBatteryRow] = [], backlogRows: [WhoopBacklogRow] = [],
                liveCoverageSpans: [WhoopLiveCoverageRow] = [], trimTokenHex: String? = nil, capturedAtMs: Int64) {
        self.deviceID = deviceID
        self.gen4Records = gen4Records
        self.gen4R10Records = gen4R10Records
        self.gen5Samples = gen5Samples
        self.ecgRawPackets = ecgRawPackets
        self.archives = archives
        self.events = events
        self.batteryRows = batteryRows
        self.backlogRows = backlogRows
        self.liveCoverageSpans = liveCoverageSpans
        self.trimTokenHex = trimTokenHex
        self.capturedAtMs = capturedAtMs
    }

    public var recordRowCount: Int {
        gen4Records.count + gen4R10Records.count + gen5Samples.count + ecgRawPackets.count + archives.count
    }

    public var hadDurableRows: Bool {
        !gen4Records.isEmpty || !gen4R10Records.isEmpty || !gen5Samples.isEmpty || !ecgRawPackets.isEmpty
            || archives.contains { $0.reason != "gate_dropped" }
    }
}

public struct WhoopSubstrateSummary: Equatable, Sendable {
    public let oneHzCount: Int
    public let rrCount: Int
    public let rawArchiveCount: Int
    public let liveCoverageCount: Int
    public let oldestRecTs: Int?
    public let latestRecTs: Int?
    public let latestCounter: Int?
    public let strapTrimHex: String?
    public let latestBatteryPct: Double?
    public let latestCharging: Bool?
    public var importedBaselineOneHzCount: Int
    public var importedBaselineMaxRecTs: Int?
    public var appSyncedOneHzCount: Int
    public var lastAppSyncAtSec: Int?

    public init(oneHzCount: Int, rrCount: Int, rawArchiveCount: Int, liveCoverageCount: Int,
                oldestRecTs: Int?, latestRecTs: Int?, latestCounter: Int?,
                strapTrimHex: String?, latestBatteryPct: Double?, latestCharging: Bool?,
                importedBaselineOneHzCount: Int = 0, importedBaselineMaxRecTs: Int? = nil,
                appSyncedOneHzCount: Int = 0, lastAppSyncAtSec: Int? = nil) {
        self.oneHzCount = oneHzCount
        self.rrCount = rrCount
        self.rawArchiveCount = rawArchiveCount
        self.liveCoverageCount = liveCoverageCount
        self.oldestRecTs = oldestRecTs
        self.latestRecTs = latestRecTs
        self.latestCounter = latestCounter
        self.strapTrimHex = strapTrimHex
        self.latestBatteryPct = latestBatteryPct
        self.latestCharging = latestCharging
        self.importedBaselineOneHzCount = importedBaselineOneHzCount
        self.importedBaselineMaxRecTs = importedBaselineMaxRecTs
        self.appSyncedOneHzCount = appSyncedOneHzCount
        self.lastAppSyncAtSec = lastAppSyncAtSec
    }
}

public struct WhoopMergeResult: Equatable, Sendable {
    public let addedOneHzRows: Int
    public let addedRrRows: Int
    public let addedArchiveRows: Int

    public init(addedOneHzRows: Int = 0, addedRrRows: Int = 0, addedArchiveRows: Int = 0) {
        self.addedOneHzRows = addedOneHzRows
        self.addedRrRows = addedRrRows
        self.addedArchiveRows = addedArchiveRows
    }
}

public enum WhoopLivePedometer {
    /// Minimal 100 Hz stride-periodicity pedometer for `live_coverage` windows while live IMU `0x33`/`0x2B` is active.
    public static func countSteps(frames: [WhoopImuFrame]) -> Int {
        let mags = frames.flatMap(\.mags)
        guard mags.count >= 25 else { return 0 }
        let mean = mags.reduce(0, +) / Double(mags.count)
        let dyn = mags.map { max(0.0, $0 - max(0.85, mean)) }
        var steps = 0
        var lastPeakIdx = -30
        for i in 1..<(dyn.count - 1) {
            if dyn[i] > 0.18 && dyn[i] >= dyn[i - 1] && dyn[i] > dyn[i + 1] && (i - lastPeakIdx) >= 28 {
                steps += 1
                lastPeakIdx = i
            }
        }
        return steps
    }
}

/// One strap second, with the wear rules sleep detection uses.
struct WhoopSleepSample {
    let tsSec: Int64
    /// Plausible heart rate, or 0.
    let hr: Int
    let onWrist: Int?
    let bandState: Int?

    /// Strict anti-false-sleep rule: off-wrist, or an unknown wrist without the asleep flag, never counts.
    var isWorn: Bool { onWrist == 1 || (onWrist == nil && bandState == 2 && hr > 0) }
    var isAsleep: Bool { isWorn && bandState == 2 }
    /// The strap never records `on_wrist`, so "not marked removed, with a heartbeat" is worn while awake (gaps, naps).
    var hasPulseOnWrist: Bool { onWrist != 0 && hr > 0 }
}

extension WhoopSleepSample {
    init(_ row: Row) {
        self.init(tsSec: Int64(row.int("rec_ts")),
                  hr: WhoopSubstrateGates.plausibleHrOrZero(row.optionalInt("hr")),
                  onWrist: row.optionalInt("on_wrist"),
                  bandState: row.optionalInt("band_sleep_state"))
    }
}

public final class WhoopStore {
    private static let countableTables: Set<String> = [
        "decoded_onehz", "decoded_rr", "live_coverage", "raw_archive_frames",
        "band_battery", "band_backlog", "band_events", "events", "sync_cursor",
        "samples", "ecg_reading", "ecg_reading_packet", "ecg_raw_packet",
    ]

    public let db: Database

    public init(_ db: Database) throws {
        self.db = db
        try WhoopSubstrateSchema.apply(to: db)
    }

    public static func inMemory() throws -> WhoopStore {
        try WhoopStore(try Database(path: ":memory:"))
    }

    /// Commits a sync batch inside a single `BEGIN IMMEDIATE ... COMMIT` with `PRAGMA synchronous = FULL`
    /// BEFORE `0x17` flash-trim ACK may be transmitted.
    public func commitSyncBatch(_ batch: WhoopSyncBatch) throws {
        if db.path != ":memory:" {
            try db.execute("PRAGMA synchronous = FULL")
        }
        let updatedSec = Int64(batch.capturedAtMs / 1000)

        let beforeOneHz = try count("decoded_onehz")

        try db.transaction {
            var maxCounter: Int64?
            var maxRecTs: Int64?

            func trackHighWater(counter: Int, recTs: Int) {
                let c = Int64(counter)
                let t = Int64(recTs)
                if maxCounter == nil || c > maxCounter! { maxCounter = c }
                if maxRecTs == nil || t > maxRecTs! { maxRecTs = t }
            }

            func replaceRR(deviceID: String, tsMs: Int64, recTs: Int, subsec: Int?, rrMs: [Int], family: String) throws {
                try db.execute("DELETE FROM decoded_rr WHERE device_id = ? AND ts_ms = ?", [
                    .text(deviceID), .int(tsMs),
                ])
                guard !rrMs.isEmpty else { return }
                let beatTimes = WhoopBeatTiming.beatTimesMs(recTs: recTs, tsSubsec: subsec, rrMs: rrMs)
                for (idx, rr) in rrMs.enumerated() {
                    let beatTs = idx < beatTimes.count ? beatTimes[idx] : nil
                    let rrTsMs = beatTs ?? tsMs
                    try db.execute("""
                        INSERT INTO decoded_rr (
                            device_id, ts_ms, rec_ts, beat_index, rr_ts_ms, rr_ms, device_family, source, beat_ts_ms
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, 'band', ?)
                        """, [
                        .text(deviceID), .int(tsMs), .int(Int64(recTs)),
                        .int(Int64(idx)), .int(rrTsMs), .int(Int64(rr)),
                        .text(family), .optional(beatTs),
                    ])
                }
            }

            for rec in batch.gen4Records {
                let tsMs = Int64(rec.tsEpoch) * 1000
                let hrVal: Int? = rec.hr > 0 ? rec.hr : nil
                let ax: Double? = rec.accelG.count > 0 ? rec.accelG[0] : nil
                let ay: Double? = rec.accelG.count > 1 ? rec.accelG[1] : nil
                let az: Double? = rec.accelG.count > 2 ? rec.accelG[2] : nil
                let spo2Red: Int? = rec.spo2RedRaw > 0 ? rec.spo2RedRaw : nil
                let spo2Ir: Int? = rec.spo2IrRaw > 0 ? rec.spo2IrRaw : nil
                try db.execute("""
                    INSERT OR REPLACE INTO decoded_onehz (
                        device_id, ts_ms, rec_ts, counter, hr, ax, ay, az,
                        spo2_red_raw, spo2_ir_raw, skin_temp_raw, ambient_raw,
                        hr_valid, device_family, source, ts_subsec
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'gen4', 'band', ?)
                    """, [
                    .text(batch.deviceID), .int(tsMs), .int(Int64(rec.tsEpoch)),
                    .int(Int64(rec.counter)), .optional(hrVal),
                    .optional(ax), .optional(ay), .optional(az),
                    .optional(spo2Red), .optional(spo2Ir),
                    .int(Int64(rec.skinTempRaw)), .int(Int64(rec.ambientRaw)),
                    .int(hrVal != nil ? 1 : 0), .int(Int64(rec.tsSubsec)),
                ])
                try replaceRR(deviceID: batch.deviceID, tsMs: tsMs, recTs: rec.tsEpoch, subsec: rec.tsSubsec, rrMs: rec.rrIntervalsMs, family: "gen4")
                trackHighWater(counter: rec.counter, recTs: rec.tsEpoch)
            }

            for r10 in batch.gen4R10Records {
                let tsMs = Int64(r10.tsEpoch) * 1000
                let hrVal: Int? = r10.hr > 0 ? r10.hr : nil
                try db.execute("""
                    INSERT OR REPLACE INTO decoded_onehz (
                        device_id, ts_ms, rec_ts, counter, hr, hr_valid, device_family, source, ts_subsec
                    ) VALUES (?, ?, ?, ?, ?, ?, 'gen4', 'band', 0)
                    """, [
                    .text(batch.deviceID), .int(tsMs), .int(Int64(r10.tsEpoch)),
                    .int(Int64(r10.counter)), .optional(hrVal), .int(hrVal != nil ? 1 : 0),
                ])
                try replaceRR(deviceID: batch.deviceID, tsMs: tsMs, recTs: r10.tsEpoch, subsec: nil, rrMs: r10.rrIntervalsMs, family: "gen4")
                trackHighWater(counter: r10.counter, recTs: r10.tsEpoch)
            }

            for s in batch.gen5Samples {
                let tsMs = Int64(s.unix) * 1000
                let hrVal: Int? = s.heartRate > 0 ? s.heartRate : nil
                let hrAltVal: Int? = s.heartRateAlt > 0 ? s.heartRateAlt : nil
                let ax: Double? = s.gravityG.count > 0 ? s.gravityG[0] : nil
                let ay: Double? = s.gravityG.count > 1 ? s.gravityG[1] : nil
                let az: Double? = s.gravityG.count > 2 ? s.gravityG[2] : nil
                try db.execute("""
                    INSERT OR REPLACE INTO decoded_onehz (
                        device_id, ts_ms, rec_ts, counter, hr, ax, ay, az,
                        spo2_red_raw, skin_temp_raw, step_count, step_cadence, activity_class,
                        skin_temp_c, hr_valid, hr_alt, device_family, source,
                        temp_ch2_c, temp_ch3_c, signal_quality_logvar, dyn_accel_g, ts_subsec, band_sleep_state
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'gen5', 'band', ?, ?, ?, ?, ?, ?)
                    """, [
                    .text(batch.deviceID), .int(tsMs), .int(Int64(s.unix)),
                    .int(Int64(s.recordIndex)), .optional(hrVal),
                    .optional(ax), .optional(ay), .optional(az),
                    .int(Int64(s.spo2CandidateRaw)), .int(Int64(s.skinTempRawCenti)),
                    .int(Int64(s.stepMotionCounter)), .int(Int64(s.stepCadence)),
                    .optional(s.activityClassKnown), .optional(s.skinTempCOrNull),
                    .int(hrVal != nil ? 1 : 0), .optional(hrAltVal),
                    .optional(s.tempAux1C), .optional(s.tempAux2C),
                    .optional(s.signalQualityLogVariance), .optional(s.dynamicAccelerationG),
                    .int(Int64(s.tsSubsec)), .int(Int64(s.sleepStateRawNibble)),
                ])
                try replaceRR(deviceID: batch.deviceID, tsMs: tsMs, recTs: s.unix, subsec: s.tsSubsec, rrMs: s.rrIntervalsMs, family: "gen5")
                trackHighWater(counter: s.recordIndex, recTs: s.unix)
            }

            for ecg in batch.ecgRawPackets {
                try db.execute("""
                    INSERT OR REPLACE INTO ecg_raw_packet (
                        hex, device_id, sequence, strap_seconds, strap_subsec, captured_at
                    ) VALUES (?, ?, ?, ?, ?, ?)
                    """, [
                    .text(ecg.innerHex), .text(batch.deviceID),
                    .int(Int64(ecg.sequence)), .int(Int64(ecg.strapSeconds)),
                    .int(Int64(ecg.subseconds)), .int(batch.capturedAtMs),
                ])
                trackHighWater(counter: ecg.sequence, recTs: ecg.strapSeconds)
            }

            for arch in batch.archives {
                let devID = arch.deviceID.isEmpty ? batch.deviceID : arch.deviceID
                let digest = Insecure.SHA1.hash(data: arch.frame)
                let hashData = Data(digest)
                try db.execute("""
                    INSERT OR IGNORE INTO raw_archive_frames (
                        device_id, hash, counter, packet_type, rec_ts, captured_at, reason, frame
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    """, [
                    .text(devID), .blob(hashData), .optional(arch.counter),
                    .int(Int64(arch.packetType)), .optional(arch.recTs),
                    .int(arch.capturedAtMs), .text(arch.reason), .blob(arch.frame),
                ])
            }

            for ev in batch.events {
                let devID = ev.deviceID.isEmpty ? batch.deviceID : ev.deviceID
                try db.execute("""
                    INSERT OR REPLACE INTO band_events (
                        device_id, hex, event_id, name, ts, payload_json, captured_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?)
                    """, [
                    .text(devID), .text(ev.rawInnerHex),
                    .int(Int64(ev.info.eventID)), .text(ev.info.name),
                    .int(Int64(ev.info.tsEpoch)), .text(ev.info.payloadJSON),
                    .int(ev.capturedAtMs),
                ])
                try db.execute("""
                    INSERT OR REPLACE INTO events (device_id, hex, event_id, ts, captured_at)
                    VALUES (?, ?, ?, ?, ?)
                    """, [
                    .text(devID), .text(ev.rawInnerHex),
                    .int(Int64(ev.info.eventID)), .int(Int64(ev.info.tsEpoch)),
                    .int(ev.capturedAtMs),
                ])
            }

            for b in batch.batteryRows {
                let devID = b.deviceID.isEmpty ? batch.deviceID : b.deviceID
                try db.execute("""
                    INSERT OR REPLACE INTO band_battery (
                        device_id, ts, battery_pct, charging, wrist_on, millivolts, charge_units, source
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    """, [
                    .text(devID), .int(Int64(b.ts)), .optional(b.batteryPct),
                    .optional(b.charging.map { $0 ? 1 : 0 }),
                    .optional(b.wristOn.map { $0 ? 1 : 0 }),
                    .optional(b.millivolts), .optional(b.chargeUnits), .text(b.source),
                ])
            }

            for bl in batch.backlogRows {
                let devID = bl.deviceID.isEmpty ? batch.deviceID : bl.deviceID
                try db.execute("""
                    INSERT OR REPLACE INTO band_backlog (
                        device_id, ts, written, used, capacity, trim_page, wrap_count, free_records, device_family
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, [
                    .text(devID), .int(Int64(bl.ts)), .int(Int64(bl.written)), .int(Int64(bl.used)),
                    .int(Int64(bl.capacity)), .int(Int64(bl.trimPage)),
                    .int(Int64(bl.wrapCount)), .int(Int64(bl.freeRecords)), .text(bl.deviceFamily),
                ])
            }

            for span in batch.liveCoverageSpans {
                let devID = span.deviceID.isEmpty ? batch.deviceID : span.deviceID
                try db.execute("""
                    INSERT INTO live_coverage (start_ts, end_ts, steps, day, source, device_id)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """, [
                    .int(Int64(span.startTs)), .int(Int64(span.endTs)), .int(Int64(span.steps)),
                    .text(span.day), .text(span.source), .text(devID),
                ])
            }

            if let maxC = maxCounter {
                let prev = Int64(try cursorValue("counter_hw") ?? "") ?? 0
                if maxC > prev {
                    try upsertCursor(name: "counter_hw", value: String(maxC), updatedAt: updatedSec)
                }
            }
            if let maxT = maxRecTs {
                let prev = Int64(try cursorValue("rec_ts_hw") ?? "") ?? 0
                if maxT > prev {
                    try upsertCursor(name: "rec_ts_hw", value: String(maxT), updatedAt: updatedSec)
                }
            }
            if let trimHex = batch.trimTokenHex {
                try upsertCursor(name: "strap_trim", value: trimHex, updatedAt: updatedSec)
            }

            let afterOneHz = try count("decoded_onehz")
            let netAdded = max(0, afterOneHz - beforeOneHz)
            if netAdded > 0 || !batch.gen4Records.isEmpty || !batch.gen4R10Records.isEmpty || !batch.gen5Samples.isEmpty {
                let prevAppSynced = Int(try cursorValue("fitnessapp_synced_onehz") ?? "") ?? 0
                try upsertCursor(name: "fitnessapp_synced_onehz", value: String(prevAppSynced + netAdded), updatedAt: updatedSec)
                try upsertCursor(name: "fitnessapp_last_sync_at", value: String(updatedSec), updatedAt: updatedSec)
            }
        }
    }

    public func upsertCursor(name: String, value: String, updatedAt: Int64) throws {
        try db.execute("""
            INSERT INTO sync_cursor (name, value, updated_at) VALUES (?, ?, ?)
            ON CONFLICT(name) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at
            """, [.text(name), .text(value), .int(updatedAt)])
    }

    public func cursorValue(_ name: String) throws -> String? {
        try db.query("SELECT value FROM sync_cursor WHERE name = ?", [.text(name)]).first?.optionalText("value")
    }

    public func count(_ table: String) throws -> Int {
        guard Self.countableTables.contains(table) else { throw ValidationError("Unknown WHOOP table \(table)") }
        return try db.query("SELECT COUNT(*) AS c FROM \(table)").first?.int("c") ?? 0
    }

    public func summary() throws -> WhoopSubstrateSummary {
        let oneHzRow = try db.query("""
            SELECT COUNT(*) AS c, MIN(rec_ts) AS min_ts, MAX(rec_ts) AS max_ts, MAX(counter) AS max_c
            FROM decoded_onehz
            """).first
        let oneHzCount = oneHzRow?.int("c") ?? 0
        let rrCount = try count("decoded_rr")
        let rawArchiveCount = try count("raw_archive_frames")
        let liveCoverageCount = try count("live_coverage")
        let strapTrim = try cursorValue("strap_trim")
        let importedBase = Int(try cursorValue("imported_baseline_onehz") ?? "") ?? 0
        let importedMaxTs = (try cursorValue("imported_baseline_max_ts")).flatMap(Int.init)
        let explicitAppSynced = (try cursorValue("fitnessapp_synced_onehz")).flatMap(Int.init)
        let appSynced = explicitAppSynced ?? max(0, oneHzCount - importedBase)
        let lastAppSync = (try cursorValue("fitnessapp_last_sync_at")).flatMap(Int.init)
        let battRow = try db.query("""
            SELECT battery_pct, charging FROM band_battery
            WHERE battery_pct IS NOT NULL
            ORDER BY ts DESC LIMIT 1
            """).first
        return WhoopSubstrateSummary(
            oneHzCount: oneHzCount,
            rrCount: rrCount,
            rawArchiveCount: rawArchiveCount,
            liveCoverageCount: liveCoverageCount,
            oldestRecTs: oneHzCount > 0 ? oneHzRow?.optionalInt("min_ts") : nil,
            latestRecTs: oneHzCount > 0 ? oneHzRow?.optionalInt("max_ts") : nil,
            latestCounter: oneHzCount > 0 ? oneHzRow?.optionalInt("max_c") : nil,
            strapTrimHex: strapTrim,
            latestBatteryPct: battRow?.optionalDouble("battery_pct"),
            latestCharging: battRow?.optionalInt("charging").map { $0 != 0 },
            importedBaselineOneHzCount: importedBase,
            importedBaselineMaxRecTs: importedMaxTs,
            appSyncedOneHzCount: appSynced,
            lastAppSyncAtSec: lastAppSync)
    }

    public func batteryHistory(limit: Int = 40) throws -> [WhoopBatteryRow] {
        let rows = try db.query("""
            SELECT device_id, ts, battery_pct, charging, wrist_on, millivolts, charge_units, source
            FROM band_battery
            WHERE battery_pct IS NOT NULL
            ORDER BY ts DESC
            LIMIT ?
            """, [.int(Int64(max(1, limit)))])
        return rows.reversed().map { r in
            WhoopBatteryRow(
                deviceID: r.optionalText("device_id") ?? "",
                ts: r.int("ts"),
                batteryPct: r.optionalDouble("battery_pct"),
                charging: r.optionalInt("charging").map { $0 != 0 },
                wristOn: r.optionalInt("wrist_on").map { $0 != 0 },
                millivolts: r.optionalInt("millivolts"),
                chargeUnits: r.optionalInt("charge_units"),
                source: r.optionalText("source") ?? "band"
            )
        }
    }

    /// Stages `[onsetSec, offsetSec]` directly from `decoded_onehz` + `decoded_rr` using the 4-class cardiorespiratory stager.
    public func stageSleepFromSubstrate(onsetSec: Int64, offsetSec: Int64, sleepSource: String = "override") throws -> WhoopSleepSegmentation? {
        let inBed = Int(offsetSec - onsetSec)
        guard inBed >= 1800 && inBed <= 64_800 else { return nil }
        // Includes the closing second, so a last run of exactly 10 min is still seen when finding awake gaps.
        let oneHzRows = try db.query("""
            SELECT rec_ts, hr, ax, ay, az, on_wrist, band_sleep_state
            FROM decoded_onehz
            WHERE rec_ts >= ? AND rec_ts <= ?
            ORDER BY rec_ts ASC
            """, [.int(onsetSec), .int(offsetSec)])
        guard !oneHzRows.isEmpty else { return nil }

        var ax = [Double?](repeating: nil, count: inBed)
        var ay = [Double?](repeating: nil, count: inBed)
        var az = [Double?](repeating: nil, count: inBed)
        var hr = [Int](repeating: 0, count: inBed)
        var sleepState = [Int?](repeating: nil, count: inBed)

        for r in oneHzRows {
            let idx = Int(Int64(r.int("rec_ts")) - onsetSec)
            guard idx >= 0 && idx < inBed else { continue }
            ax[idx] = r.optionalDouble("ax")
            ay[idx] = r.optionalDouble("ay")
            az[idx] = r.optionalDouble("az")
            hr[idx] = r.optionalInt("hr") ?? 0
            sleepState[idx] = r.optionalInt("band_sleep_state")
        }

        let rrRows = try db.query("""
            SELECT COALESCE(beat_ts_ms, rr_ts_ms) AS b_ms, rr_ms
            FROM decoded_rr
            WHERE rec_ts >= ? AND rec_ts < ?
            ORDER BY rec_ts ASC, beat_index ASC
            """, [.int(onsetSec), .int(offsetSec)])
        var rrMs: [Double] = []
        var rrTsMs: [Int64] = []
        for r in rrRows {
            if let v = r.optionalInt("rr_ms"), let b = r.optionalInt64("b_ms") {
                rrMs.append(Double(v))
                rrTsMs.append(b)
            }
        }

        var trimSec: Int? = nil
        var effOffset = offsetSec
        var awakeGaps: [Range<Int64>] = []
        if sleepSource == "auto" {
            let trimmed = WhoopSleepAndNapEngine.bandTrimmedOffsetSec(startSec: onsetSec, endSec: offsetSec, bandStates: sleepState)
            if trimmed.trimmedEndSec < offsetSec {
                trimSec = trimmed.trimmedSec ?? Int(offsetSec - trimmed.trimmedEndSec)
                effOffset = trimmed.trimmedEndSec
            }
            awakeGaps = Self.joinedAwakeGaps(oneHzRows.map(WhoopSleepSample.init).filter { $0.tsSec <= effOffset })
        }
        let effLen = Int(effOffset - onsetSec)
        return WhoopSleepAndNapEngine.stageSleepWindow(
            onsetSec: onsetSec,
            offsetSec: effOffset,
            bandOffsetTrimSec: trimSec,
            sleepSource: sleepSource,
            ax: Array(ax.prefix(effLen)),
            ay: Array(ay.prefix(effLen)),
            az: Array(az.prefix(effLen)),
            hr: Array(hr.prefix(effLen)),
            rrMs: rrMs,
            rrTsMs: rrTsMs,
            awakeGaps: awakeGaps
        )
    }

    /// Runs automatic model derivations (`HRV`, `RHR`, `Sleep`, `Strain`, `Readiness`, `Auto-Workouts`, `Naps`) across recent unscored days up to `latestRecTs`.
    public func runAutomaticWakeDerivation(
        ageYears: Double = 30.0,
        isFemale: Bool = false,
        stepTicksPerStep: Double = 1.0,
        lookbackDays: Int = 7,
        calendar: Calendar = .current
    ) throws {
        guard let latestSec = try summary().latestRecTs else { return }
        let latestDate = Date(timeIntervalSince1970: TimeInterval(latestSec))
        let comps = calendar.dateComponents([.year, .month, .day], from: latestDate)
        let latestDayStr = String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
        guard let latestIso = ISODate(latestDayStr) else { return }

        let analyticsStore = WhoopAnalyticsStore(db)
        let span = max(1, min(14, lookbackDays))
        let candidateDays: [ISODate] = (0..<span).reversed().map { latestIso.adding(days: -$0) }

        for dayIso in candidateDays {
            try deriveOvernightSleepAndReadinessIfNeeded(
                for: dayIso,
                isLatestDay: dayIso == latestIso,
                nowSec: Int64(latestSec),
                calendar: calendar
            )
            try deriveWakingStrainStepsAndProposalsIfNeeded(
                for: dayIso,
                isLatestDay: dayIso == latestIso,
                ageYears: ageYears,
                isFemale: isFemale,
                stepTicksPerStep: stepTicksPerStep,
                analyticsStore: analyticsStore,
                nowSec: Int64(latestSec),
                calendar: calendar
            )
        }
    }

    /// Once after the update: every automatic night with strap data is worked out again, oldest first, because nights
    /// stored before could be cut at a wake-up or at a sync.
    public func recalculateAutomaticNightsOnce(calendar: Calendar = .current) throws {
        let done = "sleep_nights_rejoined"
        guard try cursorValue(done) == nil,
              let data = try db.query("SELECT MIN(rec_ts) AS first, MAX(rec_ts) AS last FROM decoded_onehz").first,
              let first = data.optionalInt64("first"), let last = data.optionalInt64("last") else { return }

        func day(_ sec: Int64) -> ISODate {
            ISODate(date: Date(timeIntervalSince1970: TimeInterval(sec)), timeZone: calendar.timeZone)
        }
        let analyticsStore = WhoopAnalyticsStore(db)
        var dayIso = day(first)
        while dayIso <= day(last) {
            // A night that began before the oldest strap data would come back cut short.
            let coveredByData = try storedNight(dayIso.string).map { $0.onsetSec >= first } ?? true
            if try coveredByData && analyticsStore.sleepOverride(for: dayIso.string) == nil {
                try deriveOvernightSleepAndReadinessIfNeeded(
                    for: dayIso, isLatestDay: dayIso == day(last), nowSec: last, calendar: calendar, evenIfScored: true
                )
            }
            dayIso = dayIso.adding(days: 1)
        }
        try upsertCursor(name: done, value: "1", updatedAt: last)
    }

    private func storedNight(_ dayId: String) throws -> (onsetSec: Int64, offsetSec: Int64)? {
        guard let row = try db.query("""
            SELECT json_extract(window_json, '$.onset_ms') AS onset_ms, json_extract(window_json, '$.offset_ms') AS offset_ms
            FROM day_result WHERE day_id = ? ORDER BY algo_version DESC LIMIT 1
            """, [.text(dayId)]).first,
              let onset = row.optionalInt64("onset_ms"), let offset = row.optionalInt64("offset_ms") else { return nil }
        return (onset / 1000, offset / 1000)
    }

    /// A night last worked out before 13:00 on its wake day may have been cut off by that sync.
    private func mayBeCutShort(_ dayId: String, wakeCutoffSec: Int64, latestSec: Int64) throws -> Bool {
        guard try WhoopAnalyticsStore(db).sleepOverride(for: dayId) == nil,
              let computedAt = try db.query(
                "SELECT computed_at FROM day_result WHERE day_id = ? AND source = 'auto_wake' ORDER BY algo_version DESC LIMIT 1",
                [.text(dayId)]
              ).first?.optionalInt64("computed_at") else { return false }
        return computedAt < min(wakeCutoffSec, latestSec)
    }

    private func deriveOvernightSleepAndReadinessIfNeeded(
        for dayIso: ISODate,
        isLatestDay: Bool,
        nowSec: Int64,
        calendar: Calendar,
        evenIfScored: Bool = false
    ) throws {
        let dayStr = dayIso.string
        guard let bounds = WhoopSubstrateGates.calendarDayBounds(for: dayIso, calendar: calendar) else { return }
        let searchStart = bounds.dayStartSec - 6 * 3600   // prior evening 18:00 local
        let searchEnd = bounds.dayStartSec + 13 * 3600    // wake day 13:00 local

        let existingKeys = Set(try db.query(
            "SELECT key FROM metric_series WHERE date = ? AND value IS NOT NULL",
            [.text(dayStr)]
        ).map { $0.text("key") })
        let scored = existingKeys.contains("tst_min") && (existingKeys.contains("readiness") || existingKeys.contains("rmssd"))
        if scored && !evenIfScored {
            guard try mayBeCutShort(dayStr, wakeCutoffSec: searchEnd, latestSec: nowSec) else { return }
        }

        let nightRows = try db.query("""
            SELECT rec_ts, hr, ax, ay, az, skin_temp_c, skin_temp_raw, on_wrist, band_sleep_state
            FROM decoded_onehz
            WHERE rec_ts >= ? AND rec_ts < ?
            ORDER BY rec_ts ASC
            """, [.int(searchStart), .int(searchEnd)])
        guard nightRows.count >= 5400 else { return } // require at least 1.5h of samples in nocturnal window

        let samples = nightRows.map(WhoopSleepSample.init)
        let tsArr = samples.map(\.tsSec)
        let hrArr = samples.map { $0.isWorn ? $0.hr : 0 }
        let wristMask = samples.map(\.isWorn)
        var tempsBySec: [Int64: Double] = [:]

        for (r, sample) in zip(nightRows, samples) where sample.isWorn {
            if let tc = r.optionalDouble("skin_temp_c"), tc >= 25.0 && tc <= 42.5 {
                tempsBySec[sample.tsSec] = tc
            } else if let raw = r.optionalDouble("skin_temp_raw"), raw > 1000.0 && raw < 4500.0 {
                tempsBySec[sample.tsSec] = raw / 100.0
            }
        }

        // Primary window detector: contiguous / bridged Gen5 firmware SLEEP (`band_sleep_state == 2`) while worn
        var detectedWindow = Self.detectFirmwareSleepWindow(samples)
        if detectedWindow == nil {
            var wornTs: [Int64] = []
            var wornHr: [Int] = []
            for i in 0..<tsArr.count where wristMask[i] && hrArr[i] > 0 {
                wornTs.append(tsArr[i])
                wornHr.append(hrArr[i])
            }
            let recentRhr = try db.query(
                "SELECT value FROM metric_series WHERE key = 'rhr' AND date < ? ORDER BY date DESC LIMIT 1",
                [.text(dayStr)]
            ).first?.optionalDouble("value")
            let dayBaseHr = recentRhr.map { $0 + 18.0 }
            detectedWindow = WhoopSleepAndNapEngine.hrLedSleepWindow(
                tsSec: wornTs, hr: wornHr, daytimeBaselineHr: dayBaseHr, calendar: calendar
            )
        }

        guard let win = detectedWindow, (win.offsetSec - win.onsetSec) >= 5400 else { return }
        guard let seg = try stageSleepFromSubstrate(onsetSec: win.onsetSec, offsetSec: win.offsetSec, sleepSource: "auto"),
              seg.tstSec >= 3600 else {
            return
        }

        // Extract sleep-window HR & RR for nocturnal RHR, HRV rMSSD, RSA respiratory rate, and settled skin temp
        var sleepTs: [Int64] = []
        var sleepHr: [Int] = []
        var sleepTemps: [Double] = []
        let trimStart = seg.onsetSec + Int64(Double(seg.offsetSec - seg.onsetSec) * 0.20)
        let trimEnd = seg.onsetSec + Int64(Double(seg.offsetSec - seg.onsetSec) * 0.85)
        for i in 0..<tsArr.count {
            let t = tsArr[i]
            guard t >= seg.onsetSec && t < seg.offsetSec, !seg.awakeGaps.contains(where: { $0.contains(t) }) else { continue }
            if hrArr[i] > 0 {
                sleepTs.append(t)
                sleepHr.append(hrArr[i])
            }
            if t >= trimStart && t <= trimEnd, let tc = tempsBySec[t] {
                sleepTemps.append(tc)
            }
        }

        let rhrVal: Double? = {
            if let nr = WhoopHrvAndRhrEngine.nocturnalRhr(sleepTsSec: sleepTs, sleepHr: sleepHr, tstSec: seg.tstSec) {
                return nr.low30Mean
            }
            let hrs = sleepHr.map(Double.init)
            return WhoopMath.percentile(hrs, p: 20.0)
        }()

        let rrRows = try db.query("""
            SELECT rec_ts, COALESCE(beat_ts_ms, rr_ts_ms) AS b_ms, rr_ms
            FROM decoded_rr
            WHERE rec_ts >= ? AND rec_ts < ?
            ORDER BY rec_ts ASC, beat_index ASC
            """, [.int(seg.onsetSec), .int(seg.offsetSec)])
        var rrMs: [Double] = []
        var rrTsMs: [Int64] = []
        rrMs.reserveCapacity(rrRows.count)
        rrTsMs.reserveCapacity(rrRows.count)
        for r in rrRows {
            let recTs = Int64(r.int("rec_ts"))
            guard !seg.awakeGaps.contains(where: { $0.contains(recTs) }) else { continue }
            if let v = r.optionalInt("rr_ms"), let b = r.optionalInt64("b_ms") {
                rrMs.append(Double(v))
                rrTsMs.append(b)
            }
        }

        let hrvDet = WhoopHrvAndRhrEngine.sleepSessionRmssdDetail(
            rrMs: rrMs, rrTsMs: rrTsMs, startSec: seg.onsetSec, endSec: seg.offsetSec
        )
        let corrected = WhoopHrvAndRhrEngine.correctRr(rrMs: rrMs, rrTsMs: rrTsMs)
        let respVal = WhoopHrvAndRhrEngine.rsaRespRate(nnMs: corrected.nnMs, nnTsMs: corrected.nnTsMs)
        let sdnnVal = WhoopMath.sampleStdDev(corrected.nnMs)
        let skinTempAdcVal = WhoopMath.median(sleepTemps).map { $0 * 100.0 }

        // Load prior history to compute Readiness composite
        let histRows = try db.query(
            "SELECT date, key, value FROM metric_series WHERE date < ? AND value IS NOT NULL ORDER BY date ASC",
            [.text(dayStr)]
        )
        let history: [WhoopDatedMetric] = histRows.compactMap { r in
            guard let v = r.optionalDouble("value"), v.isFinite else { return nil }
            return WhoopDatedMetric(date: r.text("date"), key: r.text("key"), value: v)
        }
        let comp = WhoopReadinessAndStrainEngine.readinessComposite(
            dayId: dayStr,
            sleepSessionRmssd: hrvDet.rmssd,
            nocturnalRhr: rhrVal,
            respRateBrpm: respVal,
            settledGen4TempAdc: skinTempAdcVal,
            history: history
        )

        let tstMin = Double(seg.tstSec) / 60.0
        let deepMin = Double(seg.deepSec) / 60.0
        let remMin = Double(seg.remSec) / 60.0
        let lightMin = Double(seg.lightSec) / 60.0
        let onsetRelSec = Double(seg.onsetSec - bounds.dayStartSec)
        let midsleepRelSec = Double((seg.onsetSec + seg.offsetSec) / 2 - bounds.dayStartSec)

        try db.transaction {
            func putMetric(_ key: String, _ val: Double?) throws {
                guard let val, val.isFinite else { return }
                try db.execute(
                    "INSERT OR REPLACE INTO metric_series (date, key, value) VALUES (?, ?, ?)",
                    [.text(dayStr), .text(key), .double(val)]
                )
            }
            try putMetric("tst_min", tstMin.rounded())
            try putMetric("deep_min", deepMin.rounded())
            try putMetric("rem_min", remMin.rounded())
            try putMetric("light_min", lightMin.rounded())
            try putMetric("efficiency", seg.efficiencyPct)
            try putMetric("awakenings", Double(seg.sustainedAwakenings))
            try putMetric("sleep_onset_sec", onsetRelSec)
            try putMetric("midsleep_sec", midsleepRelSec)
            try putMetric("rhr", rhrVal)
            try putMetric("rmssd", hrvDet.rmssd)
            try putMetric("ln_rmssd", hrvDet.lnRmssd)
            try putMetric("sdnn", sdnnVal)
            try putMetric("resp_rate", respVal)
            try putMetric("skin_temp_adc", skinTempAdcVal)
            if let score = comp.headlineScore {
                try putMetric("readiness", Double(score))
            }
            if let rz = comp.compositeZ {
                try putMetric("readiness_z", rz)
            }

            let trimField = seg.bandOffsetTrimSec.map { ",\"band_offset_trim_sec\":\($0)" } ?? ""
            let gaps = seg.awakeGaps.map { "[\($0.lowerBound * 1000),\($0.upperBound * 1000)]" }.joined(separator: ",")
            let gapField = gaps.isEmpty ? "" : ",\"awake_gaps_ms\":[\(gaps)]"
            let winJson = "{\"onset_ms\":\(seg.onsetSec * 1000),\"offset_ms\":\(seg.offsetSec * 1000),\"spt_sec\":\(seg.offsetSec - seg.onsetSec)\(trimField)\(gapField)}"
            let finalizedFlag = isLatestDay ? 0 : 1
            try db.execute("""
                INSERT OR REPLACE INTO day_result (
                    day_id, algo_version, payload_json, window_json, computed_at, finalized, rhr, rmssd, readiness, source, device_family
                ) VALUES (?, 133, '{}', ?, ?, ?, ?, ?, ?, 'auto_wake', 'gen5')
                """, [
                    .text(dayStr),
                    .text(winJson),
                    .int(nowSec),
                    .int(Int64(finalizedFlag)),
                    .optional(rhrVal),
                    .optional(hrvDet.rmssd),
                    .optional(comp.headlineScore.map(Double.init)),
                ])
        }
    }

    /// Asleep runs of 10 min or more (as sample index ranges), grouped into nights.
    private static func firmwareSleepNights(_ samples: [WhoopSleepSample]) -> [[ClosedRange<Int>]] {
        let n = samples.count
        var nights: [[ClosedRange<Int>]] = []
        var i = 0
        while i < n {
            guard samples[i].isAsleep else { i += 1; continue }
            var j = i + 1
            while j < n && samples[j].isAsleep && (samples[j].tsSec - samples[j - 1].tsSec) <= 300 {
                j += 1
            }
            if (samples[j - 1].tsSec - samples[i].tsSec) >= 600 {
                let run = i...(j - 1)
                if let previous = nights.last?.last, isSameNight(samples, previous, run) {
                    nights[nights.count - 1].append(run)
                } else {
                    nights.append([run])
                }
            }
            i = j
        }
        return nights
    }

    /// Two runs are one night when at most 4 h awake lies between them and the strap stayed on for 70% of it.
    private static func isSameNight(_ samples: [WhoopSleepSample], _ previous: ClosedRange<Int>, _ next: ClosedRange<Int>) -> Bool {
        let gapSec = samples[next.lowerBound].tsSec - samples[previous.upperBound].tsSec
        // Measured from the last asleep to the first asleep sample, so a full 4 h awake is slightly more than 4 h here.
        guard gapSec <= 4 * 3600 + 60 else { return false }
        // Compared with seconds, not samples: time the strap recorded nothing (off, charging) is not worn.
        let wornSec = samples[previous.upperBound..<next.lowerBound].filter(\.hasPulseOnWrist).count
        return Double(wornSec) / Double(max(1, gapSec)) >= 0.70
    }

    static func detectFirmwareSleepWindow(_ samples: [WhoopSleepSample]) -> (onsetSec: Int64, offsetSec: Int64)? {
        let spans = firmwareSleepNights(samples).map { ($0[0].lowerBound, $0[$0.count - 1].upperBound) }
        guard let best = spans.max(by: {
            (samples[$0.1].tsSec - samples[$0.0].tsSec) < (samples[$1.1].tsSec - samples[$1.0].tsSec)
        }) else { return nil }
        let onset = samples[best.0].tsSec
        var offset = samples[best.1].tsSec
        // Include trailing continuous light-sleep/stillness tail on wrist if firmware transitioned 2 -> 1 just before wake,
        // bounded to <= 45m so `bandTrimmedOffsetSec` can trim pure lie-in cleanly while keeping real morning REM/light sleep.
        var tailIdx = best.1 + 1
        while tailIdx < samples.count,
              samples[tailIdx].isWorn,
              (samples[tailIdx].bandState == 1 || samples[tailIdx].bandState == 2),
              (samples[tailIdx].tsSec - samples[tailIdx - 1].tsSec) <= 60,
              (samples[tailIdx].tsSec - samples[best.1].tsSec) <= 2700 {
            offset = samples[tailIdx].tsSec
            tailIdx += 1
        }
        guard (offset - onset) >= 5400 else { return nil }
        return (onset, offset)
    }

    /// The seconds between joined runs that the strap did not flag asleep.
    private static func joinedAwakeGaps(_ samples: [WhoopSleepSample]) -> [Range<Int64>] {
        var gaps: [Range<Int64>] = []
        for night in firmwareSleepNights(samples) {
            for (previous, next) in zip(night, night.dropFirst()) {
                var from = samples[previous.upperBound].tsSec + 1
                for k in (previous.upperBound + 1)...next.lowerBound where samples[k].bandState == 2 || k == next.lowerBound {
                    if samples[k].tsSec > from { gaps.append(from..<samples[k].tsSec) }
                    from = samples[k].tsSec + 1
                }
            }
        }
        return gaps
    }

    private func deriveWakingStrainStepsAndProposalsIfNeeded(
        for dayIso: ISODate,
        isLatestDay: Bool,
        ageYears: Double,
        isFemale: Bool,
        stepTicksPerStep: Double,
        analyticsStore: WhoopAnalyticsStore,
        nowSec: Int64,
        calendar: Calendar
    ) throws {
        let dayStr = dayIso.string
        if !isLatestDay {
            let hasStrain = try db.query(
                "SELECT 1 AS ok FROM metric_series WHERE date = ? AND key = 'strain' AND value IS NOT NULL",
                [.text(dayStr)]
            ).first != nil
            if hasStrain { return }
        }

        guard let bounds = WhoopSubstrateGates.calendarDayBounds(for: dayIso, calendar: calendar) else { return }
        let stepRes = try WhoopStepsEngine.countStepsFromDatabase(
            whoopDb: db, startSec: bounds.dayStartSec, endSec: bounds.dayEndSec, stepTicksPerStep: stepTicksPerStep
        )
        if stepRes.steps > 0 {
            try db.execute("INSERT OR REPLACE INTO metric_series (date, key, value) VALUES (?, 'steps', ?)",
                           [.text(dayStr), .double(Double(stepRes.steps))])
        }

        let dayRows = try db.query("""
            SELECT rec_ts, hr, ax, ay, az, dyn_accel_g, on_wrist, band_sleep_state
            FROM decoded_onehz
            WHERE rec_ts >= ? AND rec_ts < ?
            ORDER BY rec_ts ASC
            """, [.int(bounds.dayStartSec), .int(bounds.dayEndSec)])
        guard !dayRows.isEmpty else { return }

        var tsArr: [Int64] = []
        var hrArr: [Int] = []
        var axArr: [Double?] = []
        var ayArr: [Double?] = []
        var azArr: [Double?] = []
        var motArr: [Double?] = []
        var byMin: [Int64: [Int]] = [:]

        for r in dayRows {
            let ts = Int64(r.int("rec_ts"))
            let h = r.optionalInt("hr") ?? 0
            let bst = r.optionalInt("band_sleep_state")
            tsArr.append(ts)
            hrArr.append(h)
            axArr.append(r.optionalDouble("ax"))
            ayArr.append(r.optionalDouble("ay"))
            azArr.append(r.optionalDouble("az"))
            motArr.append(r.optionalDouble("dyn_accel_g"))
            let pHr = WhoopSubstrateGates.plausibleHrOrZero(h)
            // Exclude asleep seconds (`band_sleep_state == 2`) from waking strain accumulation
            if pHr > 0 && bst != 2 {
                byMin[ts / 60, default: []].append(pHr)
            }
        }

        let rhrRecent = try db.query("SELECT value FROM metric_series WHERE key = 'rhr' AND date <= ? ORDER BY date DESC LIMIT 1", [.text(dayStr)])
            .first?.optionalDouble("value") ?? 54.0
        let maxHr = WhoopReadinessAndStrainEngine.estimatedTanakaMaxHr(ageYears: ageYears)

        if !byMin.isEmpty {
            let wakeMins = byMin.values.map { Double($0.reduce(0, +)) / Double($0.count) }
            if let strainRes = WhoopReadinessAndStrainEngine.computeDailyStrain(
                wakeMinuteHr: wakeMins, rhr: rhrRecent, maxHr: maxHr, isFemale: isFemale,
                priorQuietHrr: [0.12, 0.12, 0.12], sessionMaxStrain: nil
            ) {
                try db.execute("INSERT OR REPLACE INTO metric_series (date, key, value) VALUES (?, 'strain', ?)",
                               [.text(dayStr), .double(strainRes.strain)])
                try db.execute("INSERT OR REPLACE INTO metric_series (date, key, value) VALUES (?, 'trimp', ?)",
                               [.text(dayStr), .double(strainRes.grossTrimp)])
            }
        }

        if isLatestDay {
            let detectedWorkouts = WhoopAutoWorkoutDetector.detect(
                dayId: dayStr, tsSec: tsArr, hr: hrArr, motionIntensityG: motArr,
                rhr: Int(rhrRecent.rounded()), maxHr: Int(maxHr.rounded())
            )
            if !detectedWorkouts.isEmpty {
                try WhoopAutoWorkoutDetector.queueProposals(detectedWorkouts, into: analyticsStore, nowSec: nowSec)
            }

            let onWrist = dayRows.map { WhoopSleepSample($0).hasPulseOnWrist }
            let chg = [Bool](repeating: false, count: tsArr.count)
            // The night is passed in so that sleep after a wake-up is not offered as a nap.
            let night = try analyticsStore.sleepOverride(for: dayStr).map { (onsetSec: $0.startTs, offsetSec: $0.endTs) }
                ?? storedNight(dayStr)
            let detectedNaps = WhoopSleepAndNapEngine.detectNaps(
                tsSec: tsArr, ax: axArr, ay: ayArr, az: azArr, hr: hrArr,
                onWrist: onWrist, charging: chg,
                dayStartSec: bounds.dayStartSec, dayEndSec: bounds.dayEndSec,
                mainSleepUntrimmed: night, tonightSleepOnsetSec: nil
            )
            // A nap already offered keeps the owner's answer.
            let known = Set(try analyticsStore.activityProposals().map(\.id))
            for nap in detectedNaps {
                let pid = "nap:\(nap.startSec)"
                guard !known.contains(pid) else { continue }
                let durMin = max(1, Int((nap.endSec - nap.startSec) / 60))
                let json = "{\"start\":\(nap.startSec),\"end\":\(nap.endSec),\"duration_min\":\(durMin),\"confidence\":\(String(format: "%.2f", nap.confidence))}"
                try analyticsStore.upsertProposal(WhoopActivityProposal(
                    id: pid, kind: "nap", dayId: dayStr, startTs: nap.startSec, endTs: nap.endSec,
                    detectionStart: nap.startSec, detectionEnd: nap.endSec,
                    detailsJson: json, status: "pending", revision: 0
                ), nowSec: nowSec)
            }
        }
    }

    private static func hexToData(_ hex: String) -> Data {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(hex.count / 2)
        var idx = hex.startIndex
        while idx < hex.endIndex, let next = hex.index(idx, offsetBy: 2, limitedBy: hex.endIndex) {
            if let b = UInt8(hex[idx..<next], radix: 16) { bytes.append(b) }
            idx = next
        }
        return Data(bytes)
    }
}

public struct WhoopDatabaseFileService {
    public static let notWhoopDatabase = "This is not a WHOOP / OpenStrap database"
    public static let failedIntegrity = "This WHOOP database failed its integrity check, so nothing was changed"
    private static let sqliteHeader = Array("SQLite format 3\0".utf8)
    private static let requiredTables: Set<String> = ["decoded_onehz", "decoded_rr", "sync_cursor"]

    public let location: AppDatabaseLocation

    public init(location: AppDatabaseLocation) {
        self.location = location
    }

    public var databaseURL: URL { location.directory.appendingPathComponent("whoop.sqlite") }
    public var exists: Bool { FileManager.default.fileExists(atPath: databaseURL.path) }

    public func openLiveStore() throws -> WhoopStore? {
        guard exists else { return nil }
        return try WhoopStore(try Database(path: databaseURL.path))
    }

    public func openOrCreateLiveStore() throws -> WhoopStore {
        try FileManager.default.createDirectory(at: location.directory, withIntermediateDirectories: true)
        return try WhoopStore(try Database(path: databaseURL.path))
    }

    /// `writableCopy` is for our own staging files: a database left in write-ahead mode cannot be opened read-only when its
    /// side files are missing, but a private copy can be opened normally (and is tidied up when closed).
    public func validate(fileAt url: URL, writableCopy: Bool = false) throws {
        try requireSqliteHeader(url)
        let probe = try Database(path: url.path, readOnly: !writableCopy)
        let tables = Set(try probe.query("SELECT name FROM sqlite_master WHERE type = 'table'").map { $0.text("name") })
        guard Self.requiredTables.isSubset(of: tables) else { throw ValidationError(Self.notWhoopDatabase) }
    }

    private func requireSqliteHeader(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { throw ValidationError(Self.notWhoopDatabase) }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let header = (try? handle.read(upToCount: Self.sqliteHeader.count)) ?? Data()
        guard Array(header) == Self.sqliteHeader else { throw ValidationError(Self.notWhoopDatabase) }
    }

    /// Puts a plain copy of `source` at `staged` and proves it is a WHOOP database. A gzip file (found by its first bytes,
    /// never its name) is unpacked and its checksum verified. The file at `source` is never changed.
    private func stage(_ source: URL, at staged: URL) throws {
        if GzipFile.hasGzipHeader(source) {
            try GzipFile.decompress(from: source, to: staged)
        } else {
            try requireSqliteHeader(source)
            try FileManager.default.copyItem(at: source, to: staged)
        }
        try validate(fileAt: staged, writableCopy: true)
    }

    private func requireIntegrity(of staged: URL) throws {
        let probe = try Database(path: staged.path)
        let result = try probe.query("PRAGMA integrity_check").map { $0.text("integrity_check") }
        guard result == ["ok"] else { throw ValidationError(Self.failedIntegrity) }
    }

    /// Everything is proven on a staging file first (unpack, integrity check, WHOOP tables, upgrade); the live database is
    /// only backed up and swapped once the staged file is good.
    public func importDatabase(from source: URL, today: ISODate? = nil) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: location.directory, withIntermediateDirectories: true)
        let staged = location.directory.appendingPathComponent(".whoop-import-\(UUID().uuidString).tmp")
        defer {
            for suffix in ["-wal", "-shm", "-journal"] { try? fm.removeItem(atPath: staged.path + suffix) }
        }
        do {
            try stage(source, at: staged)
            try requireIntegrity(of: staged)
            // Upgrades the staged file; its connection is closed before the swap so no write-ahead data is left behind.
            do {
                let stagedStore = try WhoopStore(try Database(path: staged.path))
                if (try stagedStore.cursorValue("fitnessapp_synced_onehz")) == nil,
                   (try stagedStore.cursorValue("imported_baseline_onehz")) == nil {
                    let totalRows = try stagedStore.count("decoded_onehz")
                    let maxRecTs = try stagedStore.db.query("SELECT MAX(rec_ts) AS m FROM decoded_onehz").first?.optionalInt("m")
                    let stamp = Int64(Date().timeIntervalSince1970)
                    try stagedStore.upsertCursor(name: "imported_baseline_onehz", value: String(totalRows), updatedAt: stamp)
                    if let maxRecTs {
                        try stagedStore.upsertCursor(name: "imported_baseline_max_ts", value: String(maxRecTs), updatedAt: stamp)
                    }
                }
            }
            if exists {
                if let today {
                    try fm.createDirectory(at: location.backupsDirectory, withIntermediateDirectories: true)
                    var n = 1
                    var backup: URL
                    repeat {
                        backup = location.backupsDirectory.appendingPathComponent("whoop-before-import-\(today)-\(n).sqlite")
                        n += 1
                    } while fm.fileExists(atPath: backup.path)
                    try fm.moveItem(at: databaseURL, to: backup)
                } else {
                    try fm.removeItem(at: databaseURL)
                }
                for suffix in ["-wal", "-shm", "-journal"] {
                    try? fm.removeItem(atPath: databaseURL.path + suffix)
                }
            }
            try fm.moveItem(at: staged, to: databaseURL)
        } catch {
            try? fm.removeItem(at: staged)
            throw error
        }
    }

    /// Creates a compact `VACUUM INTO` copy for `.ipa` bundling by clearing raw packet debug archives and duplicate OpenStrap
    /// legacy tables while keeping 100% of `decoded_onehz`, `decoded_rr`, `metric_series`, `day_result`, overrides, and cursors.
    public func createSlimBundledCopy(from source: URL, to destination: URL) throws {
        try validate(fileAt: source)
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let staged = destination.deletingLastPathComponent().appendingPathComponent(".whoop-slim-\(UUID().uuidString).tmp")
        defer {
            try? fm.removeItem(at: staged)
            for suffix in ["-wal", "-shm", "-journal"] {
                try? fm.removeItem(atPath: staged.path + suffix)
            }
        }
        try fm.copyItem(at: source, to: staged)
        do {
            let stagedStore = try WhoopStore(try Database(path: staged.path))
            let existingTables = Set(try stagedStore.db.query(
                "SELECT name FROM sqlite_master WHERE type = 'table'"
            ).map { $0.text("name") })

            try stagedStore.db.transaction {
                for clearTable in ["raw_archive_frames", "samples", "events"] where existingTables.contains(clearTable) {
                    try stagedStore.db.execute("DELETE FROM \(clearTable)")
                }
                for extraBloat in ["substrate_archive", "sync_ledger", "sleep_session_candidates", "day_checkpoint"] where existingTables.contains(extraBloat) {
                    try stagedStore.db.execute("DROP TABLE IF EXISTS \(extraBloat)")
                }
            }
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try stagedStore.db.execute("VACUUM INTO ?", [.text(destination.path)])
        }
        try validate(fileAt: destination)
    }

    public func filesInDocuments() -> [URL] {
        let fm = FileManager.default
        var candidates: [URL] = []
        for dir in [location.directory, location.inboxDirectory] {
            guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
            for item in items {
                let ext = item.pathExtension.lowercased()
                let name = item.lastPathComponent.lowercased()
                guard ext == "sqlite" || ext == "db" || name.hasSuffix(".sqlite.gz") else { continue }
                guard name != "fitness.sqlite" && name != "whoop.sqlite" && !name.hasPrefix("fitness-") else { continue }
                if GzipFile.hasGzipHeader(item) || (try? validate(fileAt: item)) != nil {
                    candidates.append(item)
                }
            }
        }
        return candidates.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Non-destructively merges historical OpenStrap / WHOOP records from `source` into `liveStore` using `INSERT OR IGNORE`
    /// so live BLE rows and `strap_trim` cursor in `liveStore` always win on overlap.
    public func mergeDatabase(from source: URL, into liveStore: WhoopStore, nowSec: Int64) throws -> WhoopMergeResult {
        let fm = FileManager.default
        try fm.createDirectory(at: location.directory, withIntermediateDirectories: true)
        let staged = location.directory.appendingPathComponent(".whoop-merge-\(UUID().uuidString).tmp")
        defer {
            try? fm.removeItem(at: staged)
            for suffix in ["-wal", "-shm", "-journal"] {
                try? fm.removeItem(atPath: staged.path + suffix)
            }
        }
        try stage(source, at: staged)
        do {
            let upgraded = try WhoopStore(try Database(path: staged.path))
            _ = upgraded
        }

        let beforeOneHz = try liveStore.count("decoded_onehz")
        let beforeRr = try liveStore.count("decoded_rr")
        let beforeArchive = try liveStore.count("raw_archive_frames")

        try liveStore.db.execute("ATTACH DATABASE ? AS ext_hist", [.text(staged.path)])
        var detached = false
        defer {
            if !detached { try? liveStore.db.execute("DETACH DATABASE ext_hist") }
        }

        let extMaxTs = try liveStore.db.query("SELECT MAX(rec_ts) AS m FROM ext_hist.decoded_onehz").first?.optionalInt("m")
        let extTables = Set(try liveStore.db.query("SELECT name FROM ext_hist.sqlite_master WHERE type = 'table'").map { $0.text("name") })

        try liveStore.db.transaction {
            try liveStore.db.execute("""
                INSERT OR IGNORE INTO decoded_onehz (
                    device_id, ts_ms, rec_ts, counter, hr, ax, ay, az,
                    spo2_red_raw, spo2_ir_raw, skin_temp_raw, step_count, step_cadence, activity_class,
                    skin_temp_c, on_wrist, hr_valid, hr_alt, ambient_raw, device_family, source,
                    temp_ch2_c, temp_ch3_c, signal_quality_logvar, dyn_accel_g, ts_subsec, band_sleep_state
                )
                SELECT
                    device_id, ts_ms, rec_ts, counter, hr, ax, ay, az,
                    spo2_red_raw, spo2_ir_raw, skin_temp_raw, step_count, step_cadence, activity_class,
                    skin_temp_c, on_wrist, hr_valid, hr_alt, ambient_raw, device_family, source,
                    temp_ch2_c, temp_ch3_c, signal_quality_logvar, dyn_accel_g, ts_subsec, band_sleep_state
                FROM ext_hist.decoded_onehz
                """)

            try liveStore.db.execute("""
                INSERT OR IGNORE INTO decoded_rr (
                    device_id, ts_ms, rec_ts, beat_index, rr_ts_ms, rr_ms, device_family, source, beat_ts_ms
                )
                SELECT r.device_id, r.ts_ms, r.rec_ts, r.beat_index, r.rr_ts_ms, r.rr_ms, r.device_family, r.source, r.beat_ts_ms
                FROM ext_hist.decoded_rr r
                WHERE NOT EXISTS (
                    SELECT 1 FROM decoded_rr existing
                    WHERE existing.device_id = r.device_id AND existing.ts_ms = r.ts_ms
                )
                """)

            try liveStore.db.execute("""
                INSERT OR IGNORE INTO raw_archive_frames (
                    device_id, hash, counter, packet_type, rec_ts, captured_at, reason, hex, frame
                )
                SELECT device_id, hash, counter, packet_type, rec_ts, captured_at, reason, hex, frame
                FROM ext_hist.raw_archive_frames
                """)

            try liveStore.db.execute("""
                INSERT OR IGNORE INTO band_battery (
                    device_id, ts, battery_pct, charging, wrist_on, millivolts, charge_units, source
                )
                SELECT device_id, ts, battery_pct, charging, wrist_on, millivolts, charge_units, source
                FROM ext_hist.band_battery
                """)

            try liveStore.db.execute("""
                INSERT OR IGNORE INTO band_backlog (
                    device_id, ts, written, used, capacity, trim_page, wrap_count, free_records, device_family
                )
                SELECT device_id, ts, written, used, capacity, trim_page, wrap_count, free_records, device_family
                FROM ext_hist.band_backlog
                """)

            try liveStore.db.execute("""
                INSERT OR IGNORE INTO band_events (
                    device_id, hex, event_id, name, ts, payload_json, captured_at
                )
                SELECT device_id, hex, event_id, name, ts, payload_json, captured_at
                FROM ext_hist.band_events
                """)

            try liveStore.db.execute("""
                INSERT OR IGNORE INTO live_coverage (start_ts, end_ts, steps, day, source, device_id)
                SELECT c.start_ts, c.end_ts, c.steps, c.day, c.source, c.device_id
                FROM ext_hist.live_coverage c
                WHERE NOT EXISTS (
                    SELECT 1 FROM live_coverage existing
                    WHERE existing.device_id = c.device_id AND existing.start_ts = c.start_ts
                )
                """)

            if extTables.contains("metric_series") {
                try liveStore.db.execute("""
                    INSERT OR IGNORE INTO metric_series (date, key, value)
                    SELECT date, key, value FROM ext_hist.metric_series WHERE value IS NOT NULL
                    """)
            }
            if extTables.contains("day_result") {
                try liveStore.db.execute("""
                    INSERT OR IGNORE INTO day_result (
                        day_id, algo_version, payload_json, window_json, computed_at, finalized,
                        rhr, rmssd, readiness, skipped, partial, imported, source, device_family
                    )
                    SELECT
                        day_id, algo_version, payload_json, window_json, computed_at, finalized,
                        rhr, rmssd, readiness, skipped, partial, imported, source, device_family
                    FROM ext_hist.day_result
                    """)
            }
            if extTables.contains("sleep_override") {
                try liveStore.db.execute("""
                    INSERT OR IGNORE INTO sleep_override (day_id, onset_ts, offset_ts, source, created_at, note, stages_json)
                    SELECT day_id, onset_ts, offset_ts, source, created_at, note, stages_json FROM ext_hist.sleep_override
                    """)
            }
            if extTables.contains("sleep_nap") {
                try liveStore.db.execute("""
                    INSERT OR IGNORE INTO sleep_nap (day_id, start_ts, end_ts, source, created_at, payload_json)
                    SELECT day_id, start_ts, end_ts, source, created_at, payload_json FROM ext_hist.sleep_nap
                    """)
            }
            if extTables.contains("breathing_session") {
                try liveStore.db.execute("""
                    INSERT OR IGNORE INTO breathing_session (started_at, ended_at, pattern, seconds, coherence, confidence, pre_rmssd, post_rmssd)
                    SELECT started_at, ended_at, pattern, seconds, coherence, confidence, pre_rmssd, post_rmssd FROM ext_hist.breathing_session
                    """)
            }
        }

        try liveStore.db.execute("DETACH DATABASE ext_hist")
        detached = true

        let addedOneHz = max(0, (try liveStore.count("decoded_onehz")) - beforeOneHz)
        let addedRr = max(0, (try liveStore.count("decoded_rr")) - beforeRr)
        let addedArchive = max(0, (try liveStore.count("raw_archive_frames")) - beforeArchive)

        let prevImported = Int(try liveStore.cursorValue("imported_baseline_onehz") ?? "") ?? 0
        try liveStore.upsertCursor(name: "imported_baseline_onehz", value: String(prevImported + addedOneHz), updatedAt: nowSec)
        if let extMaxTs {
            let prevMax = Int(try liveStore.cursorValue("imported_baseline_max_ts") ?? "") ?? 0
            if extMaxTs > prevMax {
                try liveStore.upsertCursor(name: "imported_baseline_max_ts", value: String(extMaxTs), updatedAt: nowSec)
            }
        }

        return WhoopMergeResult(addedOneHzRows: addedOneHz, addedRrRows: addedRr, addedArchiveRows: addedArchive)
    }
}
