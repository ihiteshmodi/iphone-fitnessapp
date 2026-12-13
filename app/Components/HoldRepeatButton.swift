import FitnessCore
import SwiftUI

/// A button that acts once when pressed and, if held, keeps acting: slowly at first, then faster (see `HoldRepeat`).
struct HoldRepeatButton<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var repeatTask: Task<Void, Never>?

    var body: some View {
        label()
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in begin() }
                    .onEnded { _ in end() }
            )
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }

    private func begin() {
        guard repeatTask == nil else { return }
        action()
        repeatTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(HoldRepeat.delayBeforeFirstRepeat * 1_000_000_000))
            var repeats = 0
            while !Task.isCancelled {
                action()
                try? await Task.sleep(nanoseconds: UInt64(HoldRepeat.interval(afterRepeats: repeats) * 1_000_000_000))
                repeats += 1
            }
        }
    }

    private func end() {
        repeatTask?.cancel()
        repeatTask = nil
    }
}
