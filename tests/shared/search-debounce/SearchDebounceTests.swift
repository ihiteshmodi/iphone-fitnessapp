import XCTest
@testable import FitnessCore

/// A scheduler we can move by hand. It must behave like the real one (see the contract test below).
final class FakeDebounceScheduler: DebounceScheduler {
    private var pending: [(id: Int, due: Double, work: () -> Void)] = []
    private var now = 0.0
    private var nextID = 0

    func schedule(after seconds: TimeInterval, _ work: @escaping () -> Void) -> DebounceToken {
        let id = nextID
        nextID += 1
        pending.append((id, now + seconds, work))
        return FakeToken { [weak self] in self?.pending.removeAll { $0.id == id } }
    }

    func advance(by seconds: TimeInterval) {
        now += seconds
        while let next = pending.filter({ $0.due <= now }).min(by: { $0.due < $1.due }) {
            pending.removeAll { $0.id == next.id }
            next.work()
        }
    }

    private struct FakeToken: DebounceToken {
        let onCancel: () -> Void
        func cancel() { onCancel() }
    }
}

final class SearchDebounceTests: XCTestCase {
    private var scheduler: FakeDebounceScheduler!
    private var searched: [String]!
    private var debouncer: Debouncer<String>!

    override func setUp() {
        scheduler = FakeDebounceScheduler()
        searched = []
        debouncer = Debouncer(delay: 0.5, scheduler: scheduler, immediateWhen: { $0.isEmpty }) { [unowned self] in searched.append($0) }
    }

    func testTypingQuicklyRunsOneSearchHalfASecondAfterTheLastKey() {
        debouncer.send("f")
        scheduler.advance(by: 0.3)
        debouncer.send("fe")
        scheduler.advance(by: 0.3)
        debouncer.send("fer")
        scheduler.advance(by: 0.49)
        XCTAssertEqual(searched, [])

        scheduler.advance(by: 0.02)
        XCTAssertEqual(searched, ["fer"])
    }

    func testAPauseRunsASearchForEachBurst() {
        debouncer.send("fe")
        scheduler.advance(by: 1)
        debouncer.send("fer")
        scheduler.advance(by: 1)

        XCTAssertEqual(searched, ["fe", "fer"])
    }

    func testSubmittingRunsAtOnceAndNotAgainWhenTheDelayEnds() {
        debouncer.send("fer")
        debouncer.flush()
        XCTAssertEqual(searched, ["fer"])

        scheduler.advance(by: 1)
        XCTAssertEqual(searched, ["fer"])
    }

    func testTheSameTextIsNotSearchedTwice() {
        debouncer.send("fer")
        scheduler.advance(by: 0.6)
        debouncer.send("fe")
        debouncer.send("fer")
        scheduler.advance(by: 0.6)

        XCTAssertEqual(searched, ["fer"])
    }

    func testClearingTheBoxSettlesStraightAway() {
        debouncer.send("fer")
        scheduler.advance(by: 0.6)
        debouncer.send("")

        XCTAssertEqual(searched, ["fer", ""])
    }

    // MARK: Contract: the fake and the real scheduler must agree

    private func contract(_ scheduler: DebounceScheduler, wait: (TimeInterval) -> Void, file: StaticString = #filePath, line: UInt = #line) {
        var ran: [String] = []
        _ = scheduler.schedule(after: 0.05) { ran.append("kept") }
        let cancelled = scheduler.schedule(after: 0.05) { ran.append("cancelled") }
        cancelled.cancel()
        wait(0.2)
        XCTAssertEqual(ran, ["kept"], file: file, line: line)
    }

    func testTheFakeSchedulerKeepsTheContract() {
        let fake = FakeDebounceScheduler()
        contract(fake) { fake.advance(by: $0) }
    }

    func testTheRealSchedulerKeepsTheContract() {
        let real = DispatchDebounceScheduler()
        contract(real) { RunLoop.main.run(until: Date().addingTimeInterval($0)) }
    }
}

final class LatestWinsRunnerTests: XCTestCase {
    private final class Gate: @unchecked Sendable {
        private let semaphore = DispatchSemaphore(value: 0)
        func wait() { semaphore.wait() }
        func open() { semaphore.signal() }
    }

    @MainActor
    func testOnlyTheNewestSearchIsPublishedAndTheSlowerOldOneIsThrownAway() async {
        let oldFinished = expectation(description: "old search finished its work")
        let published = expectation(description: "newest published")
        let gate = Gate()
        var shown: [String] = []
        let runner = LatestWinsRunner<String, String>(
            compute: { input in
                if input == "vit" { gate.wait(); oldFinished.fulfill() }
                return "result for \(input)"
            },
            onResult: { shown.append($0); published.fulfill() })

        runner.submit("vit")
        runner.submit("vitamin d")
        await fulfillment(of: [published], timeout: 5)
        gate.open()
        await fulfillment(of: [oldFinished], timeout: 5)
        try? await Task.sleep(nanoseconds: 100_000_000)

        XCTAssertEqual(shown, ["result for vitamin d"])
    }

    @MainActor
    func testWorkRunsOffTheMainThreadAndTheResultComesBackOnIt() async {
        let published = expectation(description: "published")
        let ranOnMain = LockedBox<Bool?>(nil)
        var resultOnMain: Bool?
        let runner = LatestWinsRunner<Int, Int>(
            compute: { ranOnMain.set(Thread.isMainThread); return $0 * 2 },
            onResult: { _ in resultOnMain = Thread.isMainThread; published.fulfill() })

        runner.submit(21)
        await fulfillment(of: [published], timeout: 5)

        XCTAssertEqual(ranOnMain.get(), false)
        XCTAssertEqual(resultOnMain, true)
    }
}

private final class LockedBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T
    init(_ value: T) { self.value = value }
    func set(_ new: T) { lock.lock(); value = new; lock.unlock() }
    func get() -> T { lock.lock(); defer { lock.unlock() }; return value }
}
