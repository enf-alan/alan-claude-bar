import Foundation

/// How much of a usage window's time has passed.
public struct WindowProgress: Equatable, Sendable {
    /// 0 when the window has just started, 1 when it is about to reset.
    public let fraction: Double
    /// "1h 19m of 5h" or "day 3 of 7".
    public let text: String

    /// The rolling windows the usage endpoint reports.
    public enum Length: Sendable {
        case fiveHours, sevenDays

        var seconds: TimeInterval {
            switch self {
            case .fiveHours: return 5 * 3600
            case .sevenDays: return 7 * 86400
            }
        }
    }

    /// Nil when the reset time has passed: the data is about a window that is over.
    public init?(resetsAt: Date, now: Date, length: Length) {
        let remaining = resetsAt.timeIntervalSince(now)
        guard remaining > 0 else { return nil }
        let elapsed = max(0, length.seconds - remaining)
        fraction = elapsed / length.seconds
        switch length {
        case .fiveHours:
            text = "\(elapsed < 60 ? "0m" : formatRemaining(elapsed)) of 5h"
        case .sevenDays:
            text = "day \(min(7, Int(elapsed / 86400) + 1)) of 7"
        }
    }
}
