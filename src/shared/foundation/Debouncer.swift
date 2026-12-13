import Foundation

public protocol DebounceToken {
    func cancel()
}

public protocol DebounceScheduler {
    func schedule(after seconds: TimeInterval, _ work: @escaping () -> Void) -> DebounceToken
}

/// Runs work on the main queue after a delay; cancelling stops it.
public struct DispatchDebounceScheduler: DebounceScheduler {
    public init() {}

    public func schedule(after seconds: TimeInterval, _ work: @escaping () -> Void) -> DebounceToken {
        let item = DispatchWorkItem(block: work)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
        return Token(item: item)
    }

    private struct Token: DebounceToken {
        let item: DispatchWorkItem
        func cancel() { item.cancel() }
    }
}

/// Passes on the latest value only once it has stopped changing for `delay` seconds. A value equal to the last one passed on is not sent again.
public final class Debouncer<Value: Equatable> {
    private let delay: TimeInterval
    private let scheduler: DebounceScheduler
    private let immediateWhen: (Value) -> Bool
    private let onSettled: (Value) -> Void
    private var pending: DebounceToken?
    private var latest: Value?
    private var lastSettled: Value?

    /// `immediateWhen` marks values that settle at once (an emptied search box shows everything without waiting).
    public init(delay: TimeInterval = 0.5, scheduler: DebounceScheduler = DispatchDebounceScheduler(),
                immediateWhen: @escaping (Value) -> Bool = { _ in false }, onSettled: @escaping (Value) -> Void) {
        self.delay = delay
        self.scheduler = scheduler
        self.immediateWhen = immediateWhen
        self.onSettled = onSettled
    }

    public func send(_ value: Value) {
        pending?.cancel()
        latest = value
        if immediateWhen(value) { return flush() }
        pending = scheduler.schedule(after: delay) { [weak self] in self?.settle() }
    }

    /// Settles now (the Search key), and cancels the wait.
    public func flush() {
        pending?.cancel()
        pending = nil
        settle()
    }

    private func settle() {
        pending = nil
        guard let value = latest, value != lastSettled else { return }
        lastSettled = value
        onSettled(value)
    }
}
