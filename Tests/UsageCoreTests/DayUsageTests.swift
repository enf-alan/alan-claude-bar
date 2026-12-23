import Foundation
import Testing
@testable import UsageCore

private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
    return c
}()

/// A local time (UTC+8) in December 2026.
private func local(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

private let reset = local(27, 17)

private func start(_ used: Double, _ at: Date, resetsAt: Date? = reset) -> DayUsage {
    DayUsage(used: used, resetsAt: resetsAt, at: at, account: "a")
}

private extension DayUsage {
    func then(_ used: Double, _ at: Date, resetsAt: Date? = reset, account: String = "a") -> DayUsage {
        adding(used: used, resetsAt: resetsAt, at: at, account: account, calendar: cal)
    }
    func pct(_ now: Date) -> Double { percent(now: now, calendar: cal) }
}

@Test func firstReadingCountsFromItself() {
    let d = start(20, local(22, 15))
    #expect(d.pct(local(22, 15)) == 0)
    #expect(d.since == local(22, 15))
}

@Test func growsWithinTheDay() {
    let d = start(20, local(22, 9)).then(23, local(22, 12)).then(28, local(22, 18))
    #expect(d.pct(local(22, 18)) == 8)
    #expect(d.since == local(22, 9))
}

@Test func newDayCountsFromTheLastReadingBeforeMidnight() {
    let d = start(5, local(22, 9)).then(12, local(22, 23, 57)).then(13, local(23, 0, 2)).then(20, local(23, 14))
    #expect(d.pct(local(23, 14)) == 8)
    #expect(d.since == local(22, 23, 57))
}

@Test func newDayIsZeroBeforeItsFirstReading() {
    let d = start(5, local(22, 9)).then(12, local(22, 23, 57))
    #expect(d.pct(local(22, 23, 59)) == 7)
    #expect(d.pct(local(23, 0, 1)) == 0)
    #expect(d.rolled(to: local(23, 0, 1), calendar: cal).since == local(22, 23, 57))
}

@Test func gapOfSeveralDaysCountsFromTheLastReading() {
    let d = start(10, local(21, 9)).then(15, local(21, 18)).then(19, local(24, 10))
    #expect(d.pct(local(24, 10)) == 4)
    #expect(d.since == local(21, 18))
}

@Test func resetDuringTheDayKeepsWhatWasUsedBefore() {
    let later = reset + 7 * 86400
    let d = start(60, local(26, 23, 55)).then(70, local(27, 16, 58)).then(0, local(27, 17, 3), resetsAt: later)
    #expect(d.pct(local(27, 17, 3)) == 10)
    #expect(d.then(3, local(27, 20), resetsAt: later).pct(local(27, 20)) == 13)
    // The next day starts clean.
    #expect(d.then(3, local(27, 20), resetsAt: later).then(5, local(28, 9), resetsAt: later).pct(local(28, 9)) == 2)
}

@Test func resetIsSeenEvenWhenUsageIsNotLower() {
    let d = start(2, local(27, 9)).then(4, local(27, 16)).then(6, local(27, 22), resetsAt: reset + 7 * 86400)
    #expect(d.pct(local(27, 22)) == 8)
}

@Test func resetOvernightCountsOnlyTheNewWindow() {
    let early = local(23, 3)
    let d = start(50, local(22, 9), resetsAt: early).then(80, local(22, 23, 55), resetsAt: early)
        .then(4, local(23, 9), resetsAt: early + 7 * 86400)
    #expect(d.pct(local(23, 9)) == 4)
}

@Test func earlyResetWithoutAResetTime() {
    let d = start(30, local(22, 9)).then(40, local(22, 12)).then(0, local(22, 13), resetsAt: nil)
        .then(2, local(22, 14), resetsAt: nil)
    #expect(d.pct(local(22, 14)) == 12)
}

@Test func smallChangesAreNotAReset() {
    // Another rounding, and a reset time that jitters by a second.
    let d = start(20, local(22, 9)).then(24.6, local(22, 10)).then(24, local(22, 11), resetsAt: reset + 1)
    #expect(d.pct(local(22, 11)) == 4)
    #expect(start(20.4, local(22, 9)).then(20, local(22, 10)).pct(local(22, 10)) == 0)
}

@Test func anotherAccountStartsOver() {
    let d = start(20, local(22, 9)).then(30, local(22, 12)).then(55, local(22, 13), account: "b")
    #expect(d.pct(local(22, 13)) == 0)
    #expect(d.since == local(22, 13))
    #expect(d.then(57, local(22, 14), account: "b").pct(local(22, 14)) == 2)
}

@Test func survivesARestart() throws {
    let d = start(20, local(22, 9)).then(28, local(22, 12))
    let back = try JSONDecoder().decode(DayUsage.self, from: JSONEncoder().encode(d))
    #expect(back == d)
    #expect(back.then(30, local(22, 13)).pct(local(22, 13)) == 10)
}
