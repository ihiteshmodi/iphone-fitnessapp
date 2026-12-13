import FitnessCore
import SwiftUI

/// What the strap recorded between two times, plus the live samples of the running session.
enum WorkoutHrSamples {
    @MainActor
    static func load(whoop: WhoopBLEManager, from startTs: Int64, to endTs: Int64) -> [(tsSec: Int64, bpm: Int)] {
        var samples: [(tsSec: Int64, bpm: Int)] = []
        if let db = whoop.db {
            let rows = (try? db.query("SELECT rec_ts, hr FROM decoded_onehz WHERE rec_ts BETWEEN ? AND ? AND hr IS NOT NULL ORDER BY rec_ts ASC",
                                      [.int(startTs), .int(endTs)])) ?? []
            samples = rows.compactMap { row in
                guard let ts = row.optionalInt64("rec_ts") else { return nil }
                let bpm = WhoopSubstrateGates.plausibleHrOrZero(row.optionalInt("hr"))
                return bpm > 0 ? (ts, bpm) : nil
            }
        }
        samples += whoop.liveSessionHrSamples.filter { $0.tsSec >= startTs && $0.tsSec <= endTs }
        return samples.sorted { $0.tsSec < $1.tsSec }
    }
}

/// Two workouts that were probably one: the banner offers to merge `second` into `first`.
struct MergeOffer: Identifiable {
    let first: WorkoutSessionRecord
    let second: WorkoutSessionRecord
    var id: String { second.id }

    var message: String {
        let gapMin = max(0, (second.startTs - (first.endTs ?? first.startTs)) / 60)
        return "This workout started \(gapMin) min after \(first.sport) ended. Merge them into one workout? Heart rate, zone minutes and Strain are recalculated."
    }
}

/// Runs a merge with the strap's heart rate over the whole span.
@MainActor
enum WorkoutMergeActions {
    static func merge(_ offer: MergeOffer, services: Services, whoop: WhoopBLEManager, zones: WhoopTrainingZones) throws -> WorkoutSessionRecord {
        let start = min(offer.first.startTs, offer.second.startTs)
        let end = max(offer.first.endTs ?? offer.first.startTs, offer.second.endTs ?? offer.second.startTs)
        let samples = WorkoutHrSamples.load(whoop: whoop, from: start, to: end)
        return try services.workoutSessions.mergeSessions(firstId: offer.first.id, secondId: offer.second.id, hrSamples: samples,
                                                          zones: zones, rhr: 52.0, isFemale: false)
    }
}
