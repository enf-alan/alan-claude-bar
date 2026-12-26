import Foundation
import UsageCore
import WebKit

/// Reads usage from claude.ai with the session from "Sign in to Claude.ai…".
///
/// The session cookies live only in this app's own WebKit data store and are sent
/// only to claude.ai. Requests use the same User-Agent as the sign-in window, because
/// Cloudflare ties its clearance cookie to the browser that earned it.
@MainActor
enum ClaudeWebClient {
    static let base = URL(string: "https://claude.ai")!
    static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

    static var store: WKWebsiteDataStore { .default() }

    static func cookies() async -> [HTTPCookie] {
        let all = await withCheckedContinuation { (c: CheckedContinuation<[HTTPCookie], Never>) in
            store.httpCookieStore.getAllCookies { c.resume(returning: $0) }
        }
        return all.filter { $0.domain == "claude.ai" || $0.domain.hasSuffix(".claude.ai") }
    }

    static func hasSession() async -> Bool {
        await cookies().contains { $0.name == "sessionKey" && !$0.value.isEmpty }
    }

    static func organizations() async throws -> [Organization] {
        let data = try await get("/api/organizations")
        do { return try Organization.decodeList(data) } catch { throw FetchError.badResponse }
    }

    /// The organization to use after signing in.
    static func pickAfterSignIn() async throws -> (Organization, [Organization]) {
        let all = try await organizations()
        // API-only organizations have no chat usage to show.
        let chat = all.filter { $0.capabilities?.contains("chat") == true }
        let orgs = chat.isEmpty ? all : chat
        let last = await cookies().first { $0.name == "lastActiveOrg" }?.value
        guard let org = pickOrganization(orgs, lastActiveOrg: last) else { throw FetchError.badResponse }
        return (org, orgs)
    }

    /// The raw usage JSON (same shape as Claude Code's usage endpoint).
    static func usage(orgId: String) async throws -> Data {
        try await get("/api/organizations/\(orgId)/usage")
    }

    static func signOut() async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        let ours = records.filter { r in
            ["claude.ai", "anthropic.com"].contains { r.displayName == $0 || r.displayName.hasSuffix("." + $0) }
        }
        await store.removeData(ofTypes: types, for: ours)
    }

    // MARK: Requests

    private static func get(_ path: String, retried: Bool = false) async throws -> Data {
        let jar = await cookies()
        guard jar.contains(where: { $0.name == "sessionKey" && !$0.value.isEmpty }) else {
            throw FetchError.webSessionExpired
        }
        var req = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: 20)
        req.httpShouldHandleCookies = false
        req.setValue(HTTPCookie.requestHeaderFields(with: jar)["Cookie"], forHTTPHeaderField: "Cookie")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("https://claude.ai/settings/usage", forHTTPHeaderField: "Referer")

        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw FetchError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw FetchError.badResponse }

        switch http.statusCode {
        case 200:
            return data
        case 401:
            throw FetchError.webSessionExpired
        case 403:
            if isCloudflareChallenge(http, data) {
                guard !retried else { throw FetchError.cloudflare }
                await CloudflareRefresher.refresh()
                return try await get(path, retried: true)
            }
            // claude.ai answers 403 with a JSON permission error when the session is no good.
            let body = String(decoding: data.prefix(2000), as: UTF8.self).lowercased()
            if ["session", "authoriz", "login", "authenticat"].contains(where: body.contains) {
                throw FetchError.webSessionExpired
            }
            throw FetchError.http(403)
        case 429:
            throw FetchError.rateLimited(retryAfter: retryAfter(http))
        default:
            throw FetchError.http(http.statusCode)
        }
    }

    private static func isCloudflareChallenge(_ http: HTTPURLResponse, _ data: Data) -> Bool {
        if http.value(forHTTPHeaderField: "cf-mitigated") != nil { return true }
        let type = http.value(forHTTPHeaderField: "Content-Type") ?? ""
        return type.contains("text/html")
    }
}

/// Loads claude.ai once in an off-screen web view, so Cloudflare can renew its
/// clearance cookie in the shared data store.
@MainActor
final class CloudflareRefresher: NSObject, WKNavigationDelegate {
    private var webView: WKWebView?
    private var done: CheckedContinuation<Void, Never>?
    private static var current: CloudflareRefresher?

    static func refresh() async {
        let r = CloudflareRefresher()
        current = r
        await r.run()
        current = nil
    }

    private func run() async {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = ClaudeWebClient.store
        let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: config)
        wv.customUserAgent = ClaudeWebClient.userAgent
        wv.navigationDelegate = self
        webView = wv
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            done = c
            wv.load(URLRequest(url: ClaudeWebClient.base))
            // Give the challenge time to run; stop waiting after 20 s either way.
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.finish() }
        }
        webView = nil
    }

    private func finish() {
        done?.resume()
        done = nil
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // The challenge page reloads itself when solved; wait a moment for the cookie.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            MainActor.assumeIsolated { self?.finish() }
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.finish() } }
    }
}
