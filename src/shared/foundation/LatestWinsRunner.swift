import Foundation

/// Runs `compute` off the main thread and hands the finished result to `onResult` on the main thread.
/// A newer `submit` cancels the one before it, so a slow old result is never shown after a newer one.
@MainActor
public final class LatestWinsRunner<Input, Output> {
    private let compute: @Sendable (Input) -> Output
    private let onResult: (Output) -> Void
    private var task: Task<Void, Never>?

    public init(compute: @escaping @Sendable (Input) -> Output, onResult: @escaping (Output) -> Void) {
        self.compute = compute
        self.onResult = onResult
    }

    public func submit(_ input: Input) {
        task?.cancel()
        let compute = self.compute
        task = Task { [weak self] in
            let output = await Task.detached(priority: .userInitiated) { compute(input) }.value
            guard !Task.isCancelled else { return }
            self?.onResult(output)
        }
    }

    public func cancel() {
        task?.cancel()
        task = nil
    }
}
