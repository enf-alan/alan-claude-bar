import Foundation
import Testing
@testable import UsageCore

private func decode(limits: String) throws -> UsageResponse {
    try UsageResponse.decode(Data(#"{"seven_day":{"utilization":40,"resets_at":null},"limits":\#(limits)}"#.utf8))
}

private let fable = """
{"kind":"weekly_scoped","group":"weekly","percent":52,"percent_precise":51.6,
 "resets_at":"2026-12-27T09:00:00+00:00","scope":{"model":{"id":null,"display_name":"Fable"},"surface":null}}
"""

@Test func decodesTheFableLimit() throws {
    let u = try decode(limits: """
    [{"kind":"session","percent":10,"resets_at":null,"scope":null},
     {"kind":"weekly_all","percent":40,"resets_at":null,"scope":null}, \(fable)]
    """)
    #expect(u.scopedWeekly == [ScopedLimit(name: "Fable", window: UsageWindow(
        utilization: 51.6, resetsAt: parseISODate("2026-12-27T09:00:00+00:00")))])
}

@Test func usesTheRoundedPercentWithoutAPreciseOne() throws {
    let u = try decode(limits: #"[{"kind":"weekly_scoped","percent":52,"scope":{"model":{"display_name":"Fable"}}}]"#)
    #expect(u.scopedWeekly == [ScopedLimit(name: "Fable", window: UsageWindow(utilization: 52, resetsAt: nil))])
}

@Test func keepsTheOrderOfSeveralModels() throws {
    let other = fable.replacingOccurrences(of: "Fable", with: "Opus")
    #expect(try decode(limits: "[\(fable),\(other)]").scopedWeekly.map(\.name) == ["Fable", "Opus"])
}

@Test(arguments: ["null", "[]", "{}", "7", #"["x", null, 3]"#])
func unreadableLimitsLeaveTheMainNumbers(_ limits: String) throws {
    let u = try decode(limits: limits)
    #expect(u.scopedWeekly.isEmpty)
    #expect(u.sevenDay?.utilization == 40)
}

@Test func aMissingLimitsListIsEmpty() throws {
    let u = try UsageResponse.decode(Data(#"{"seven_day":{"utilization":40,"resets_at":null}}"#.utf8))
    #expect(u.scopedWeekly.isEmpty)
    #expect(u.sevenDay?.utilization == 40)
}

@Test func skipsOnlyTheEntriesItCannotRead() throws {
    let u = try decode(limits: """
    [{"kind":"weekly_scoped","percent":"many","scope":{"model":{"display_name":"Bad percent"}}},
     {"kind":"weekly_scoped","percent":5,"resets_at":"soon","scope":{"model":{"display_name":"Bad date"}}},
     {"kind":"weekly_scoped","percent":5,"scope":{"model":null,"surface":"chat"}},
     {"kind":"weekly_scoped","percent":5,"scope":{"model":{"display_name":""}}},
     {"percent":5}, \(fable)]
    """)
    #expect(u.scopedWeekly.map(\.name) == ["Fable"])
    #expect(u.sevenDay?.utilization == 40)
}

// MARK: WindowProgress

private let reset = parseISODate("2026-12-27T09:00:00+00:00")!

private func progress(_ remaining: TimeInterval, _ length: WindowProgress.Length) -> WindowProgress? {
    WindowProgress(resetsAt: reset, now: reset - remaining, length: length)
}

@Test func sessionProgress() {
    let hour: TimeInterval = 3600
    #expect(progress(5 * hour, .fiveHours)?.fraction == 0)
    #expect(progress(5 * hour, .fiveHours)?.text == "0m of 5h")
    #expect(progress(2.5 * hour, .fiveHours)?.fraction == 0.5)
    #expect(progress(3 * hour + 41 * 60, .fiveHours)?.text == "1h 19m of 5h")
    #expect(progress(60, .fiveHours)?.text == "4h 59m of 5h")
}

@Test func weekProgress() {
    let day: TimeInterval = 86400
    #expect(progress(7 * day, .sevenDays)?.text == "day 1 of 7")
    #expect(progress(3.5 * day, .sevenDays)?.fraction == 0.5)
    #expect(progress(4 * day + 3 * 3600, .sevenDays)?.text == "day 3 of 7")
    #expect(progress(1, .sevenDays)?.text == "day 7 of 7")
}

@Test func noProgressOnceTheWindowIsOver() {
    #expect(progress(0, .fiveHours) == nil)
    #expect(progress(-3600, .sevenDays) == nil)
}

@Test func aResetFurtherAwayThanTheWindowCountsAsTheStart() {
    #expect(progress(6 * 3600, .fiveHours)?.fraction == 0)
    #expect(progress(8 * 86400, .sevenDays)?.text == "day 1 of 7")
}
