import Foundation

/// A claude.ai organization, from `GET https://claude.ai/api/organizations`.
public struct Organization: Codable, Equatable, Sendable {
    public let uuid: String
    public let name: String
    public let capabilities: [String]?

    public init(uuid: String, name: String, capabilities: [String]? = nil) {
        self.uuid = uuid
        self.name = name
        self.capabilities = capabilities
    }

    public static func decodeList(_ data: Data) throws -> [Organization] {
        try JSONDecoder().decode([Organization].self, from: data)
    }
}

/// The organization whose usage to show: the one claude.ai last had open
/// (the `lastActiveOrg` cookie), else the first that can chat, else the first.
public func pickOrganization(_ orgs: [Organization], lastActiveOrg: String?) -> Organization? {
    if let id = lastActiveOrg, let org = orgs.first(where: { $0.uuid == id }) { return org }
    return orgs.first(where: { $0.capabilities?.contains("chat") == true }) ?? orgs.first
}
