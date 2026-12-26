import AppKit
import WebKit

/// "Sign in to Claude.ai…": the real claude.ai login page in a small window.
/// The password never passes through this app; it only watches for the
/// `sessionKey` cookie that claude.ai sets once you are signed in.
@MainActor
final class ClaudeWebLogin: NSObject, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate, WKHTTPCookieStoreObserver {
    private var window: NSWindow?
    private var webView: WKWebView?
    private var popups: [NSWindow] = []
    private var onSignedIn: (() -> Void)?
    private var finished = false

    func show(onSignedIn: @escaping () -> Void) {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        self.onSignedIn = onSignedIn
        finished = false

        let config = WKWebViewConfiguration()
        config.websiteDataStore = ClaudeWebClient.store
        let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: 480, height: 720), configuration: config)
        wv.customUserAgent = ClaudeWebClient.userAgent
        wv.navigationDelegate = self
        wv.uiDelegate = self
        webView = wv
        ClaudeWebClient.store.httpCookieStore.add(self)

        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 720),
                         styleMask: [.titled, .closable, .resizable, .miniaturizable],
                         backing: .buffered, defer: false)
        w.title = "Sign in to Claude.ai"
        w.contentView = wv
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()
        window = w

        wv.load(URLRequest(url: URL(string: "https://claude.ai/login")!))
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    // MARK: Signed in?

    nonisolated func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
        Task { @MainActor in await self.checkSession() }
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in await self.checkSession() }
    }

    private func checkSession() async {
        guard !finished, window != nil, await ClaudeWebClient.hasSession() else { return }
        // Only once claude.ai has left the login page, so the session is complete.
        if let path = webView?.url?.path, path.hasPrefix("/login") || path.hasPrefix("/magic-link") { return }
        finished = true
        let done = onSignedIn
        close()
        done?()
    }

    private func close() {
        ClaudeWebClient.store.httpCookieStore.remove(self)
        popups.forEach { $0.close() }
        popups.removeAll()
        window?.delegate = nil
        window?.close()
        window = nil
        webView = nil
        onSignedIn = nil
    }

    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === window else { return }
        close()
    }

    // MARK: Pop-ups (Google / SSO sign-in)

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let popup = WKWebView(frame: NSRect(x: 0, y: 0, width: 480, height: 640), configuration: configuration)
        popup.customUserAgent = ClaudeWebClient.userAgent
        popup.uiDelegate = self
        popup.navigationDelegate = self
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 640),
                         styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.title = "Sign in"
        w.contentView = popup
        w.isReleasedWhenClosed = false
        if let parent = window {
            w.setFrameTopLeftPoint(NSPoint(x: parent.frame.minX + 40, y: parent.frame.maxY - 40))
        } else {
            w.center()
        }
        w.makeKeyAndOrderFront(nil)
        popups.append(w)
        return popup
    }

    func webViewDidClose(_ webView: WKWebView) {
        if let w = popups.first(where: { $0.contentView === webView }) {
            w.close()
            popups.removeAll { $0 === w }
        }
    }
}
