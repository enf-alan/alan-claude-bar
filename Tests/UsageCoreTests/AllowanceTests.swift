import Foundation
import Testing
@testable import UsageCore

private let monSat: Set<Int> = [2, 3, 4, 5, 6, 7]
private let monFri: Set<Int> = [2, 3, 4, 5, 6]

private var cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
    return c
}()

/// A local time (UTC+8) in December 2026. Dec 20, 2026 is a Sunday.
private func local(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

private func pct(_ resetsAt: Date, _ now: Date, _ days: Set<Int>) -> Double {
    Allowance(resetsAt: resetsAt, now: now, useWeekdays: days, calendar: cal).percent
}

/// Window: Sun Dec 20 17:00 → Sun Dec 27 17:00.
private let sundayReset = local(27, 17)
/// Window: Wed Dec 16 17:00 → Wed Dec 23 17:00.
private let wednesdayReset = local(23, 17)

@Test func sundayEveningAfterResetBorrowsMonday() {
    #expect(abs(pct(sundayReset, local(20, 18), monSat) - 100.0 / 6) < 0.001)
    #expect(pct(sundayReset, local(20, 18), monFri) == 20)
}

@Test func monSatAddsASixthPerDay() {
    #expect(abs(pct(sundayReset, local(21, 0, 1), monSat) - 100.0 / 6) < 0.001)
    #expect(abs(pct(sundayReset, local(22, 9), monSat) - 200.0 / 6) < 0.001)
    #expect(pct(sundayReset, local(26, 9), monSat) == 100)
    #expect(pct(sundayReset, local(27, 12), monSat) == 100)
}

@Test func restDayAtTheEndStaysAtHundred() {
    let a = Allowance(resetsAt: sundayReset, now: local(27, 12), useWeekdays: monSat, calendar: cal)
    #expect(a.percent == 100)
    #expect(a.daysStarted == 6)
}

@Test func monFriAddsAFifthPerDay() {
    #expect(pct(sundayReset, local(21, 9), monFri) == 20)
    #expect(pct(sundayReset, local(23, 9), monFri) == 60)
    #expect(pct(sundayReset, local(25, 9), monFri) == 100)
    #expect(pct(sundayReset, local(26, 9), monFri) == 100)
}

@Test func windowStartingMidWeek() {
    #expect(abs(pct(wednesdayReset, local(16, 20), monSat) - 100.0 / 6) < 0.001)
    #expect(pct(wednesdayReset, local(18, 9), monSat) == 50)
    #expect(abs(pct(wednesdayReset, local(19, 9), monSat) - 400.0 / 6) < 0.001)
    // Sunday is a rest day and borrows Monday: same as Monday.
    #expect(abs(pct(wednesdayReset, local(20, 9), monSat) - 500.0 / 6) < 0.001)
    #expect(abs(pct(wednesdayReset, local(21, 9), monSat) - 500.0 / 6) < 0.001)
    // Mon–Fri: Saturday and Sunday both borrow Monday.
    #expect(pct(wednesdayReset, local(19, 9), monFri) == 80)
    #expect(pct(wednesdayReset, local(20, 9), monFri) == 80)
    #expect(pct(wednesdayReset, local(21, 9), monFri) == 80)
    #expect(pct(wednesdayReset, local(22, 9), monSat) == 100)
}

@Test func capsAtHundred() {
    // The window covers Wed..Wed: seven use days started, capped at six.
    let a = Allowance(resetsAt: wednesdayReset, now: local(23, 10), useWeekdays: monSat, calendar: cal)
    #expect(a.percent == 100)
    #expect(a.daysStarted == 6)
    #expect(a.totalDays == 6)
}

@Test func staleResetRollsOver() {
    // Data still says the window ended Sun Dec 20 17:00; it is now Monday.
    #expect(abs(pct(local(20, 17), local(21, 9), monSat) - 100.0 / 6) < 0.001)
}

@Test func pace() {
    #expect(Pace(used: 30, allowance: 33.3) == .onTrack)
    #expect(Pace(used: 33.4, allowance: 33.3) == .onTrack)
    #expect(Pace(used: 40, allowance: 33.3) == .slightlyOver)
    #expect(Pace(used: 44, allowance: 33.3) == .over)
}

@Test func decodesUsage() throws {
    let json = """
    {"five_hour":{"utilization":34.0,"resets_at":"2026-12-20T09:20:00+00:00"},
     "seven_day":{"utilization":81.0,"resets_at":"2026-12-20T09:00:00.123+00:00"},
     "seven_day_opus":null,"limits":[]}
    """
    let u = try UsageResponse.decode(Data(json.utf8))
    #expect(u.fiveHour?.utilization == 34)
    #expect(u.sevenDay?.utilization == 81)
    #expect(u.fiveHour?.resetsAt == local(20, 17, 20))
}

@Test func decodesNullWindows() throws {
    let u = try UsageResponse.decode(Data(#"{"five_hour":null,"seven_day":{"utilization":null,"resets_at":null}}"#.utf8))
    #expect(u.fiveHour == nil)
    #expect(u.sevenDay?.utilization == nil)
}

@Test func remaining() {
    #expect(formatRemaining(2 * 86400 + 4 * 3600 + 59) == "2d 4h")
    #expect(formatRemaining(3600 + 12 * 60) == "1h 12m")
    #expect(formatRemaining(300) == "5m")
    #expect(formatRemaining(-5) == "now")
}
