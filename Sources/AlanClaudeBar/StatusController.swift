import AppKit
import ServiceManagement
import UsageCore

@MainActor
final class StatusController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var timer: Timer?

    private var usage: UsageResponse?
    private var lastUpdate: Date?
    private var lastError: FetchError?
    private var loading = false

    private static let pollInterval: TimeInterval = 120
    private static let weekdayNames = [2: "Monday", 3: "Tuesday", 4: "Wednesday", 5: "Thursday",
                                       6: "Friday", 7: "Saturday", 1: "Sunday"]
    private static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]

    override init() {
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        render()

        timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer?.tolerance = 10
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 3_000_000_000) // let the network come back
                self?.refresh()
            }
        }
        refresh()
    }

    // MARK: Data

    @objc func refresh() {
        guard !loading else { return }
        loading = true
        Task { @MainActor in
            do {
                usage = try await UsageClient.fetch()
                lastUpdate = Date()
                lastError = nil
            } catch let e as FetchError {
                lastError = e
            } catch {
                lastError = .network(error.localizedDescription)
            }
            loading = false
            render()
        }
    }

    private var allowance: Allowance? {
        guard let reset = usage?.sevenDay?.resetsAt else { return nil }
        return Allowance(resetsAt: reset, now: Date(), useWeekdays: Settings.useWeekdays)
    }

    // MARK: Title

    private func render() {
        item.button?.attributedTitle = title()
        item.button?.toolTip = "Claude usage: 7-day used • allowed by today"
        buildMenu()
    }

    private func title() -> NSAttributedString {
        let size = NSFont.menuBarFont(ofSize: 0).pointSize
        let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
        let s = NSMutableAttributedString()
        func add(_ text: String, _ color: NSColor) {
            s.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]))
        }

        let expired: Bool = { if case .loginExpired = lastError { return true }; if case .noLogin = lastError { return true }; return false }()
        guard !expired, let used = usage?.sevenDay?.utilization, let allowed = allowance else {
            add(lastError == nil ? "…" : "–", .secondaryLabelColor)
            return s
        }

        let stale = lastError != nil
        var color = NSColor.systemOrange
        var allowedColor = NSColor.systemGreen
        if stale {
            color = color.withAlphaComponent(0.45)
            allowedColor = allowedColor.withAlphaComponent(0.45)
        }
        add("\(Int(used.rounded()))%", color)
        add(" • ", allowedColor)
        add("\(Int(allowed.percent.rounded()))%", allowedColor)
        return s
    }

    // MARK: Menu

    func menuWillOpen(_ menu: NSMenu) {
        buildMenu() // keep the "resets in" countdowns current
    }

    private func buildMenu() {
        menu.removeAllItems()
        let now = Date()

        let header = NSMenuItem(title: "Alan's Claude Bar \(Settings.appVersion)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        func info(_ text: String, tip: String? = nil) {
            let mi = NSMenuItem(title: text, action: nil, keyEquivalent: "")
            mi.isEnabled = false
            mi.toolTip = tip
            menu.addItem(mi)
        }
        func windowLine(_ name: String, _ w: UsageWindow?) {
            guard let w, let u = w.utilization else { info("\(name): –"); return }
            var text = "\(name): \(Int(u.rounded()))% used"
            var tip: String?
            if let r = w.resetsAt {
                text += " · resets in \(formatRemaining(r.timeIntervalSince(now)))"
                tip = "Resets \(Self.exact(r))"
            }
            info(text, tip: tip)
        }

        windowLine("7-day", usage?.sevenDay)
        windowLine("5-hour", usage?.fiveHour)
        if let a = allowance {
            info("Allowed by today: \(Int(a.percent.rounded()))% (\(a.daysStarted) of \(a.totalDays) use days)",
                 tip: "The 7-day quota spread evenly over your use days. Unused days carry over.")
        }

        menu.addItem(.separator())

        let daysItem = NSMenuItem(title: "Use days", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.autoenablesItems = false
        let picked = Settings.useWeekdays
        for wd in Self.weekdayOrder {
            let mi = NSMenuItem(title: Self.weekdayNames[wd]!, action: #selector(toggleDay(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = wd
            mi.state = picked.contains(wd) ? .on : .off
            mi.isEnabled = !(picked.contains(wd) && picked.count == 1) // keep at least one
            sub.addItem(mi)
        }
        daysItem.submenu = sub
        menu.addItem(daysItem)

        let refreshItem = NSMenuItem(title: "Refresh", action: #selector(refresh), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let login = NSMenuItem(title: "Launch at login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        if let e = lastError {
            info(e.message)
        }
        if loading && usage == nil {
            info("Loading…")
        } else if let t = lastUpdate {
            info("Updated \(formatRemaining(now.timeIntervalSince(t))) ago"
                    .replacingOccurrences(of: "Updated now ago", with: "Updated just now"),
                 tip: Self.exact(t))
        }

        let quit = NSMenuItem(title: "Quit Alan's Claude Bar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    @objc private func toggleDay(_ sender: NSMenuItem) {
        var days = Settings.useWeekdays
        if days.contains(sender.tag) {
            guard days.count > 1 else { return }
            days.remove(sender.tag)
        } else {
            days.insert(sender.tag)
        }
        Settings.useWeekdays = days
        render()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not change Launch at login"
            alert.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
        render()
    }

    private static func exact(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEE MMM d, HH:mm"
        return f.string(from: d)
    }
}
