import Foundation
import UsageCore

enum FetchError: Error {
    case noLogin
    case loginExpired
    case http(Int)
    case network(String)
    case badResponse

    var message: String {
        switch self {
        case .noLogin: return "No Claude Code login found. Sign in to Claude Code first."
        case .loginExpired: return "Login expired. Open Claude Code to refresh it."
        case .http(let code): return "Usage request failed (HTTP \(code))."
        case .network(let msg): return "Network error: \(msg)"
        case .badResponse: return "Unexpected response from the usage endpoint."
        }
    }
}

/// Reads Claude Code's OAuth login from the Keychain and fetches usage.
/// The token is read fresh on every call, never stored, and never refreshed here:
/// refreshing would rotate Claude Code's refresh token and log it out.
enum UsageClient {
    static let keychainService =
        ProcessInfo.processInfo.environment["CLAUDE_USAGE_BAR_KEYCHAIN_SERVICE"] ?? "Claude Code-credentials"
    static let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!

    static func fetch() async throws -> UsageResponse {
        let token = try await readToken()
        var req = URLRequest(url: endpoint, timeoutInterval: 20)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw FetchError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw FetchError.badResponse }
        if http.statusCode == 401 { throw FetchError.loginExpired }
        guard http.statusCode == 200 else { throw FetchError.http(http.statusCode) }
        do { return try UsageResponse.decode(data) } catch { throw FetchError.badResponse }
    }

    /// Runs `/usr/bin/security`, the same tool Claude Code uses to store the item,
    /// so macOS does not ask for Keychain access on our behalf.
    private static func readToken() async throws -> String {
        let raw: Data = try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
                p.arguments = ["find-generic-password", "-s", keychainService, "-w"]
                let out = Pipe()
                p.standardOutput = out
                p.standardError = FileHandle.nullDevice
                do {
                    try p.run()
                    let data = out.fileHandleForReading.readDataToEndOfFile()
                    p.waitUntilExit()
                    if p.terminationStatus == 0 { cont.resume(returning: data) }
                    else { cont.resume(throwing: FetchError.noLogin) }
                } catch {
                    cont.resume(throwing: FetchError.noLogin)
                }
            }
        }

        struct Creds: Decodable {
            struct OAuth: Decodable { let accessToken: String; let expiresAt: Double? }
            let claudeAiOauth: OAuth
        }
        guard let creds = try? JSONDecoder().decode(Creds.self, from: raw) else { throw FetchError.noLogin }
        if let exp = creds.claudeAiOauth.expiresAt, Date(timeIntervalSince1970: exp / 1000) <= Date() {
            throw FetchError.loginExpired
        }
        return creds.claudeAiOauth.accessToken
    }
}
