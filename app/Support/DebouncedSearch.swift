import FitnessCore
import SwiftUI

/// The text of a search box plus the text a search should actually run on: `committed` follows `text` half a second after the last keystroke
/// (at once when the box is emptied or Search is pressed), so typing a word never re-runs the search per key.
@MainActor
final class DebouncedSearch: ObservableObject {
    @Published var text = "" {
        didSet { if text != oldValue { debouncer.send(text) } }
    }
    @Published private(set) var committed = ""

    private lazy var debouncer = Debouncer<String>(delay: 0.5, immediateWhen: { $0.isEmpty }) { [weak self] value in
        self?.committed = value
    }

    func submit() { debouncer.flush() }

    func reset() { text = "" }
}
