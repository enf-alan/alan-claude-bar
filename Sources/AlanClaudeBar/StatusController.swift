import AppKit
import ServiceManagement
import UsageCore

@MainActor
final class StatusController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var timer: Timer?
    private let login = ClaudeWebLogin()

    private var usage: UsageResponse?
    private var source: UsageSource?
    private var dayUsage: DayUsage?
    private var lastUpdate: Date?
    private var lastError: FetchError?
    private var loading = false

    private var consecutive429 = 0
    private var nextFetchAt = Date()
    /// Set while backing off after HTTP 429; Refresh waits until then.
    private var backoffUntil: Date?

    /// How often to check usage when all is well.
    private static let interval: TimeInterval = 300
    /// Dim the numbers when the last good data is older than this.
    private static let staleAfter: TimeInterval = 1800
    private static let weekdayNames = [2: "Monday", 3: "Tuesday", 4: "Wednesday", 5: "Thursday",
                                       6: "Friday", 7: "Saturday", 1: "Sunday"]
    private static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]

    override init() {
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu

        // Show the last good numbers at once; fetch when they are 5 minutes old.
        if UsageService.fakeFile == nil, let cached = Settings.cachedUsage, let u = try? UsageResponse.decode(cached.data) {
            usage = u
            lastUpdate = cached.at
            dayUsage = Settings.dayUsage
            if dayUsage == nil { countToday(u, at: cached.at, source: UsageService.currentSource) }
            schedule(after: max(5, Self.interval - Date().timeIntervalSince(cached.at)))
        } else {
            schedule(after: 0)
        }
        render()

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 3_000_000_000) // let the network come back
                guard let self, self.nextFetchAt <= Date() else { return }
                self.fetch()
            }
        }
    }

    // MARK: Data

    private func schedule(after delay: TimeInterval) {
        timer?.invalidate()
        nextFetchAt = Date().addingTimeInterval(delay)
        timer = Timer.scheduledTimer(withTimeInterval: max(0, delay), repeats: false) { [weak self] _ in
            Task { @MainActor in self?.fetch() }
        }
        timer?.tolerance = min(30, delay / 10)
    }

    /// The Refresh menu item: fetch now, unless Anthropic asked us to slow down.
    @objc func refresh() {
        if let until = backoffUntil, until > Date() {
            render()
            return
        }
        fetch()
    }

    private func fetch() {
        guard !loading else { return }
        loading = true
        Task { @MainActor in
            do {
                let (u, data, src) = try await UsageService.fetch()
                usage = u
                source = src
                lastUpdate = Date()
                countToday(u, at: Date(), source: src)
                lastError = nil
                consecutive429 = 0
                backoffUntil = nil
                if UsageService.fakeFile == nil { Settings.cachedUsage = (data, Date()) }
                schedule(after: Self.interval)
            } catch let e as FetchError {
                lastError = e
                if case .rateLimited(let retryAfter) = e {
                    consecutive429 += 1
                    let delay = nextDelay(consecutive429: consecutive429, retryAfter: retryAfter, base: Self.interval)
                    backoffUntil = Date().addingTimeInterval(delay)
                    schedule(after: delay)
                } else {
                    schedule(after: Self.interval)
                }
            } catch {
                lastError = .network(error.localizedDescription)
                schedule(after: Self.interval)
            }
            loading = false
            render()
        }
    }

    /// Adds a reading to what was used today.
    private func countToday(_ u: UsageResponse, at: Date, source: UsageSource) {
        guard let week = u.sevenDay, let used = week.utilization else { return }
        let account = source.accountKey
        dayUsage = dayUsage?.adding(used: used, resetsAt: week.resetsAt, at: at, account: account)
            ?? DayUsage(used: used, resetsAt: week.resetsAt, at: at, account: account)
        if UsageService.fakeFile == nil { Settings.dayUsage = dayUsage }
    }

    private var allowance: Allowance? {
        guard let reset = usage?.sevenDay?.resetsAt else { return nil }
        return Allowance(resetsAt: reset, now: Date(), useWeekdays: Settings.useWeekdays)
    }

    private var isStale: Bool {
        lastUpdate.map { Date().timeIntervalSince($0) > Self.staleAfter } ?? true
    }

    // MARK: Title

    private func render() {
        item.button?.attributedTitle = title()
        // No toolTip on the button: macOS shows it as a stray label over other apps
        // while the item is hidden in a full menu bar. The menu's header explains the numbers.
        buildMenu()
    }

    private func title() -> NSAttributedString {
        let size = NSFont.menuBarFont(ofSize: 0).pointSize
        let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
        let s = NSMutableAttributedString()
        func add(_ text: String, _ color: NSColor) {
            s.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]))
        }

        guard let used = usage?.sevenDay?.utilization, let allowed = allowance else {
            add(lastError == nil ? "…" : "–", .secondaryLabelColor)
            return s
        }

        let left = allowed.left(used: used)
        var color = NSColor.systemOrange
        var leftColor = left < 0 ? NSColor.systemRed : NSColor.systemGreen
        var todayColor = NSColor.systemCyan
        if isStale {
            color = color.withAlphaComponent(0.45)
            leftColor = leftColor.withAlphaComponent(0.45)
            todayColor = todayColor.withAlphaComponent(0.45)
        }
        add("\(Int(used.rounded()))%", color)
        if Settings.showLeft {
            add(" • ", leftColor)
            add(left < 0 ? "−\(-left)%" : "\(left)%", leftColor)
        }
        if Settings.showUsedToday, let dayUsage {
            add(" • ", todayColor)
            add("\(Int(dayUsage.percent(now: Date()).rounded()))%", todayColor)
        }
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
        header.toolTip = "Menu bar: " + ["7-day used", Settings.showLeft ? "left for today" : nil,
                                        Settings.showUsedToday ? "used today" : nil]
            .compactMap { $0 }.joined(separator: " • ")
        menu.addItem(header)
        menu.addItem(.separator())

        func info(_ text: String, tip: String? = nil) {
            let mi = NSMenuItem(title: text, action: nil, keyEquivalent: "")
            mi.isEnabled = false
            mi.toolTip = tip
            menu.addItem(mi)
        }
        func bar(_ name: String, _ window: UsageWindow?, _ length: WindowProgress.Length) {
            let mi = NSMenuItem(title: name, action: nil, keyEquivalent: "")
            mi.isEnabled = false
            mi.view = UsageBarView(name: name, window: window, length: length, now: now,
                                   dimmed: isStale, exactTime: Self.exact)
            menu.addItem(mi)
        }

        bar("Current session", usage?.fiveHour, .fiveHours)
        bar("Current week (all models)", usage?.sevenDay, .sevenDays)
        for limit in usage?.scopedWeekly ?? [] {
            bar("Current week (\(limit.name))", limit.window, .sevenDays)
        }

        if let a = allowance {
            menu.addItem(.separator())
            info("Allowed by today: \(Int(a.percent.rounded()))% (\(a.daysStarted) of \(a.totalDays) use days)",
                 tip: "The 7-day quota spread evenly over your use days. Unused days carry over.")
            if let used = usage?.sevenDay?.utilization {
                let left = a.left(used: used)
                info(left < 0 ? "Over today's allowance by \(-left)%" : "Left for today: \(left)%",
                     tip: "Allowed by today minus 7-day used.")
            }
            if let today = dayUsage?.rolled(to: now) {
                info("Used today: \(Int(today.percent(now: now).rounded()))%",
                     tip: "Part of the 7-day quota. Counted from the reading at \(Self.exact(today.since)).")
            }
        }

        menu.addItem(.separator())

        info("Account: \((source ?? UsageService.currentSource).label)")
        if Settings.webOrg == nil || Settings.webSessionExpired {
            let signIn = NSMenuItem(title: "Sign in to Claude.ai…", action: #selector(signIn), keyEquivalent: "")
            signIn.target = self
            signIn.toolTip = "Read usage from claude.ai, which has its own rate limit, instead of Claude Code's login."
            menu.addItem(signIn)
        } else {
            let orgs = Settings.webOrgs
            if orgs.count > 1 {
                let orgItem = NSMenuItem(title: "Organization", action: nil, keyEquivalent: "")
                let orgMenu = NSMenu()
                orgMenu.autoenablesItems = false
                for org in orgs {
                    let mi = NSMenuItem(title: org.name, action: #selector(pickOrg(_:)), keyEquivalent: "")
                    mi.target = self
                    mi.representedObject = org.uuid
                    mi.state = org.uuid == Settings.webOrg?.uuid ? .on : .off
                    orgMenu.addItem(mi)
                }
                orgItem.submenu = orgMenu
                menu.addItem(orgItem)
            }
            let signOut = NSMenuItem(title: "Sign out of Claude.ai", action: #selector(signOut), keyEquivalent: "")
            signOut.target = self
            menu.addItem(signOut)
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

        let showItem = NSMenuItem(title: "Show in menu bar", action: nil, keyEquivalent: "")
        let showMenu = NSMenu()
        showMenu.autoenablesItems = false
        func toggle(_ title: String, _ action: Selector, on: Bool) {
            let mi = NSMenuItem(title: title, action: action, keyEquivalent: "")
            mi.target = self
            mi.state = on ? .on : .off
            showMenu.addItem(mi)
        }
        toggle("Left for today", #selector(toggleShowLeft), on: Settings.showLeft)
        toggle("Used today", #selector(toggleShowUsedToday), on: Settings.showUsedToday)
        showItem.submenu = showMenu
        menu.addItem(showItem)

        let refreshItem = NSMenuItem(title: "Refresh", action: #selector(refresh), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let login = NSMenuItem(title: "Launch at login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        if let e = lastError {
            if e.isRateLimited, let until = backoffUntil {
                info("Rate-limited by Anthropic. Next try in \(formatRemaining(until.timeIntervalSince(now))).",
                     tip: "Usage checks are limited per login. Signing in to Claude.ai uses a separate limit.")
            } else {
                info(e.message)
            }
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

    // MARK: Claude.ai account

    @objc private func signIn() {
        login.show { [weak self] in
            Task { @MainActor in await self?.finishSignIn() }
        }
    }

    private func finishSignIn() async {
        do {
            let (org, orgs) = try await ClaudeWebClient.pickAfterSignIn()
            Settings.webOrgs = orgs
            Settings.webOrg = org
            Settings.webSessionExpired = false
            backoffUntil = nil
            consecutive429 = 0
            fetch()
        } catch let e as FetchError {
            lastError = e
            render()
        } catch {
            lastError = .network(error.localizedDescription)
            render()
        }
    }

    @objc private func signOut() {
        Task { @MainActor in
            await ClaudeWebClient.signOut()
            Settings.webOrg = nil
            Settings.webOrgs = []
            Settings.webSessionExpired = false
            source = nil
            render()
        }
    }

    @objc private func pickOrg(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let org = Settings.webOrgs.first(where: { $0.uuid == id }) else { return }
        Settings.webOrg = org
        fetch()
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

    @objc private func toggleShowLeft() {
        Settings.showLeft.toggle()
        render()
    }

    @objc private func toggleShowUsedToday() {
        Settings.showUsedToday.toggle()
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
