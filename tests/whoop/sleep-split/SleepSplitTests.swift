import XCTest
@testable import FitnessCore

final class SleepSplitTests: XCTestCase {
    /// One sample a second from 21:00 (t = 0) to 05:00 (t = 28800): sleep, an awake gap, then sleep again.
    private func night(awakeMinutes: Int, wornDuringGap: Bool = true) -> [WhoopSleepSample] {
        let start: Int64 = 1_796_000_000
        let firstBoutEnd = 4 * 3600
        let gapEnd = firstBoutEnd + awakeMinutes * 60
        let total = gapEnd + 3 * 3600 + 15 * 60
        return (0..<total).map { second in
            let ts = start + Int64(second)
            guard second >= firstBoutEnd && second < gapEnd else { return WhoopSleepSample(tsSec: ts, hr: 56, onWrist: 1, bandState: 2) }
            return wornDuringGap
                ? WhoopSleepSample(tsSec: ts, hr: 78, onWrist: 1, bandState: 0)
                : WhoopSleepSample(tsSec: ts, hr: 0, onWrist: 0, bandState: nil)
        }
    }

    func testTwoBoutsWithA30Or45MinuteAwakeGapBecomeOneNight() throws {
        for gap in [30, 45] {
            let n = night(awakeMinutes: gap)
            let found = try XCTUnwrap(WhoopStore.detectFirmwareSleepWindow(n), "gap \(gap)")

            XCTAssertEqual(found.onsetSec, n.first?.tsSec, "gap \(gap)")
            XCTAssertEqual(found.offsetSec, n.last?.tsSec, "gap \(gap)")
        }
    }

    func testTakingTheStrapOffIsNotAnAwakening() throws {
        let n = night(awakeMinutes: 40, wornDuringGap: false)
        let found = try XCTUnwrap(WhoopStore.detectFirmwareSleepWindow(n))

        XCTAssertLessThan(found.offsetSec, n[0].tsSec + 4 * 3600 + 40 * 60, "the bouts are not joined")
    }
}
