import Foundation
import Testing
@testable import UsageCore

private let json = """
[{"uuid":"a","name":"API only","capabilities":["api"],"extra":1},
 {"uuid":"b","name":"Team","capabilities":["chat","claude_pro"]},
 {"uuid":"c","name":"Personal","capabilities":["chat"]}]
"""

@Test func decodesOrganizations() throws {
    let orgs = try Organization.decodeList(Data(json.utf8))
    #expect(orgs.map(\.uuid) == ["a", "b", "c"])
}

@Test func picksLastActiveOrg() throws {
    let orgs = try Organization.decodeList(Data(json.utf8))
    #expect(pickOrganization(orgs, lastActiveOrg: "c")?.name == "Personal")
}

@Test func fallsBackToFirstChatOrg() throws {
    let orgs = try Organization.decodeList(Data(json.utf8))
    #expect(pickOrganization(orgs, lastActiveOrg: nil)?.uuid == "b")
    #expect(pickOrganization(orgs, lastActiveOrg: "gone")?.uuid == "b")
    #expect(pickOrganization([Organization(uuid: "x", name: "X")], lastActiveOrg: nil)?.uuid == "x")
    #expect(pickOrganization([], lastActiveOrg: nil) == nil)
}
