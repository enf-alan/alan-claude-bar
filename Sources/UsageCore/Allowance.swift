import Foundation

/// How much of the 7-day quota should be used by today, if the quota is spread
/// evenly over the picked use days. Unused budget carries over to later days,
/// and on a rest day you may already use the next use day's share.
public struct Allowance: Equatable, Sendable {
    /// Allowed usage so far, 0...100.
    public let percent: Double
    /// Use days counted so far in the current window (capped at `totalDays`):
    /// those that have started, plus the next one when today is a rest day.
    public let daysStarted: Int
    /// Number of use days picked (N).
    public let totalDays: Int

    /// - Parameters:
    ///   - resetsAt: when the current 7-day window ends.
    ///   - now: the current time.
    ///   - useWeekdays: `Calendar` weekday numbers (1 = Sunday … 7 = Saturday).
    ///   - calendar: the calendar and time zone that decide where days begin.
    public init(resetsAt: Date, now: Date, useWeekdays: Set<Int>, calendar: Calendar = .current) {
        let n = useWeekdays.count
        guard n > 0 else {
            self.init(percent: 100, daysStarted: 0, totalDays: 0)
            return
        }

        let week: TimeInterval = 7 * 24 * 3600
        // If the data is older than the reset, the window has already rolled over.
        var end = resetsAt
        while end <= now { end += week }
        let start = end - week

        var day = calendar.startOfDay(for: start)
        let today = calendar.startOfDay(for: now)
        var started = 0
        while day <= today {
            if useWeekdays.contains(calendar.component(.weekday, from: day)) { started += 1 }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        // A rest day borrows the next use day's share (e.g. Sunday may use Monday's).
        if !useWeekdays.contains(calendar.component(.weekday, from: now)) { started += 1 }
        started = min(started, n)
        self.init(percent: Double(started) * 100 / Double(n), daysStarted: started, totalDays: n)
    }

    /// What may still be used today, in whole percent: allowed by today minus `used`.
    /// Both are rounded first, so the numbers shown add up (17% allowed, 10% used, 7% left).
    /// Negative when usage is already over today's allowance.
    public func left(used: Double) -> Int {
        Int(percent.rounded()) - Int(used.rounded())
    }

    public init(percent: Double, daysStarted: Int, totalDays: Int) {
        self.percent = percent
        self.daysStarted = daysStarted
        self.totalDays = totalDays
    }
}
