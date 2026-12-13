import XCTest
@testable import FitnessCore

final class SleepSplitTests: XCTestCase {
    /// One sample a second from 21:00 (t = 0) to 05:00 (t = 28800): sleep, an awake gap, then sleep again.
    private func night(awakeMinutes: Int, wornDuringGap: Bool = true) -> (ts: [Int64], worn: [Bool], states: [Int?], hr: [Int]) {
        let start: Int64 = 1_796_000_000
        let firstBoutEnd = 4 * 3600
        let gapEnd = firstBoutEnd + awakeMinutes * 60
        let total = gapEnd + 3 * 3600 + 15 * 60
        var ts: [Int64] = [], worn: [Bool] = [], states: [Int?] = [], hr: [Int] = []
        for second in 0..<total {
            let inGap = second >= firstBoutEnd && second < gapEnd
            ts.append(start + Int64(second))
            worn.append(!inGap || wornDuringGap)
            states.append(inGap ? (wornDuringGap ? 0 : nil) : 2)
            hr.append(inGap ? (wornDuringGap ? 78 : 0) : 56)
        }
        return (ts, worn, states, hr)
    }

    private func window(_ n: (ts: [Int64], worn: [Bool], states: [Int?], hr: [Int])) -> (onsetSec: Int64, offsetSec: Int64)? {
        WhoopStore.detectFirmwareSleepWindow(tsSec: n.ts, worn: n.worn, bandStates: n.states, hr: n.hr)
    }

    func testTwoBoutsWithA30Or45MinuteAwakeGapBecomeOneNight() throws {
        for gap in [30, 45] {
            let n = night(awakeMinutes: gap)
            let found = try XCTUnwrap(window(n), "gap \(gap)")

            XCTAssertEqual(found.onsetSec, n.ts.first, "gap \(gap)")
            XCTAssertEqual(found.offsetSec, n.ts.last, "gap \(gap)")
        }
    }

    func testALongerWakeIsASeparateSleepAndTheLongerBoutIsTheNight() throws {
        let n = night(awakeMinutes: 50)
        let found = try XCTUnwrap(window(n))

        XCTAssertEqual(found.onsetSec, n.ts.first)
        XCTAssertLessThan(found.offsetSec, n.ts.first! + 4 * 3600 + 50 * 60, "the second bout is left out")
    }

    func testTakingTheStrapOffIsNotAnAwakening() throws {
        let n = night(awakeMinutes: 40, wornDuringGap: false)
        let found = try XCTUnwrap(window(n))

        XCTAssertLessThan(found.offsetSec, n.ts.first! + 4 * 3600 + 40 * 60, "the bouts are not joined")
    }
}
