import Foundation

/// How a held − or + button repeats: a short wait, then one change at a time that speeds up the longer the button stays down.
public enum HoldRepeat {
    public static let delayBeforeFirstRepeat: TimeInterval = 0.4

    /// Seconds to wait before repeat number `repeats + 1`; never slower than the one before it, never faster than 0.04 s.
    public static func interval(afterRepeats repeats: Int) -> TimeInterval {
        max(0.04, 0.18 - 0.007 * Double(max(0, repeats)))
    }
}
