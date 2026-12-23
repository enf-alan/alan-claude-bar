import Foundation

/// How much of the 7-day quota has been used since midnight.
///
/// The usage endpoint only gives the running 7-day total, so this keeps the reading
/// each day starts from: the last one before midnight, or the first one ever.
public struct DayUsage: Codable, Equatable, Sendable {
    /// Whose usage this is. Totals of different accounts can't be compared.
    public let account: String
    /// When the reading that today is counted from was taken.
    public private(set) var since: Date
    /// The 7-day total to subtract: that reading, or 0 once the quota has reset today.
    private var base: Double
    /// Used today before the quota reset, when it has reset today.
    private var carried: Double = 0

    private var lastUsed: Double
    private var lastResetsAt: Date?
    private var lastAt: Date

    /// Starts counting at this reading.
    public init(used: Double, resetsAt: Date?, at: Date, account: String) {
        self.account = account
        since = at
        base = used
        lastUsed = used
        lastResetsAt = resetsAt
        lastAt = at
    }

    /// The state after one more reading. Starts over when `account` is another one.
    public func adding(used: Double, resetsAt: Date?, at: Date, account: String,
                       calendar: Calendar = .current) -> DayUsage {
        guard account == self.account else {
            return DayUsage(used: used, resetsAt: resetsAt, at: at, account: account)
        }
        var next = rolled(to: at, calendar: calendar)
        if hasReset(used: used, resetsAt: resetsAt) {
            next.carried += lastUsed - next.base
            next.base = 0
        }
        next.lastUsed = used
        next.lastResetsAt = resetsAt
        next.lastAt = at
        return next
    }

    /// Percent of the 7-day quota used today. 0 on a new day until its first reading.
    public func percent(now: Date, calendar: Calendar = .current) -> Double {
        let today = rolled(to: now, calendar: calendar)
        return max(0, today.carried + today.lastUsed - today.base)
    }

    /// On a later day than the last reading, that reading becomes the day's start.
    public func rolled(to now: Date, calendar: Calendar = .current) -> DayUsage {
        guard calendar.startOfDay(for: now) > calendar.startOfDay(for: lastAt) else { return self }
        return DayUsage(used: lastUsed, resetsAt: lastResetsAt, at: lastAt, account: account)
    }

    /// The reset time jitters by seconds, and claude.ai and Claude Code's login may round
    /// differently, so small changes are not a reset. A clear drop is: the quota can also
    /// be reset early.
    private func hasReset(used: Double, resetsAt: Date?) -> Bool {
        if let resetsAt, let lastResetsAt, resetsAt.timeIntervalSince(lastResetsAt) > 3600 { return true }
        return used < lastUsed - 1
    }
}
