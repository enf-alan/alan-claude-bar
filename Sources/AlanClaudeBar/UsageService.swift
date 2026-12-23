import Foundation
import UsageCore

/// Where the numbers come from.
enum UsageSource: Equatable {
    case claudeAI(Organization)
    case claudeCode

    var label: String {
        switch self {
        case .claudeAI(let org): return "Claude.ai — \(org.name)"
        case .claudeCode: return "Claude Code login"
        }
    }

    /// Tells accounts apart when counting what was used today.
    var accountKey: String {
        switch self {
        case .claudeAI(let org): return org.uuid
        case .claudeCode: return "claudeCode"
        }
    }
}

/// Fetches usage from claude.ai when signed in there, otherwise with Claude Code's login.
@MainActor
enum UsageService {
    /// The source the next fetch will use.
    static var currentSource: UsageSource {
        if let org = Settings.webOrg, !Settings.webSessionExpired { return .claudeAI(org) }
        return .claudeCode
    }

    /// For testing: a JSON file to read instead of asking Anthropic. It is never saved as the last good answer.
    static let fakeFile = ProcessInfo.processInfo.environment["ALAN_CLAUDE_BAR_FAKE_USAGE"]

    static func fetch() async throws -> (UsageResponse, Data, UsageSource) {
        if ProcessInfo.processInfo.environment["ALAN_CLAUDE_BAR_FAKE_429"] == "1" {
            throw FetchError.rateLimited(retryAfter: nil)
        }
        if let fakeFile {
            guard let data = FileManager.default.contents(atPath: fakeFile) else { throw FetchError.badResponse }
            return (try decode(data), data, .claudeCode)
        }
        if let org = Settings.webOrg, !Settings.webSessionExpired {
            do {
                let data = try await ClaudeWebClient.usage(orgId: org.uuid)
                return (try decode(data), data, .claudeAI(org))
            } catch FetchError.webSessionExpired {
                // Fall back to Claude Code's login until the user signs in again.
                Settings.webSessionExpired = true
            }
        }
        let data = try await ClaudeCodeClient.fetch()
        return (try decode(data), data, .claudeCode)
    }

    private static func decode(_ data: Data) throws -> UsageResponse {
        do { return try UsageResponse.decode(data) } catch { throw FetchError.badResponse }
    }
}
