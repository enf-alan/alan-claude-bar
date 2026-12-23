import AppKit
import UsageCore

Settings.migrateFromOldName()

MainActor.assumeIsolated {
    // `AlanClaudeBar --print`: fetch once, print the menu bar text and exit.
    if CommandLine.arguments.contains("--print") {
        Task { @MainActor in
            do {
                let (u, _, source) = try await UsageService.fetch()
                let used = u.sevenDay?.utilization.map { "\(Int($0.rounded()))%" } ?? "–"
                let allowed = u.sevenDay?.resetsAt.map {
                    Allowance(resetsAt: $0, now: Date(), useWeekdays: Settings.useWeekdays)
                }
                print("\(used) • \(allowed.map { "\(Int($0.percent.rounded()))%" } ?? "–")")
                print("source: \(source.label)")
                if let allowed { print("allowed by today: \(allowed.daysStarted) of \(allowed.totalDays) use days") }
                if let r = u.sevenDay?.resetsAt { print("7-day resets in \(formatRemaining(r.timeIntervalSinceNow))") }
                if let f = u.fiveHour?.utilization { print("5-hour: \(Int(f.rounded()))% used") }
                for limit in u.scopedWeekly {
                    print("7-day \(limit.name): \(limit.window.utilization.map { "\(Int($0.rounded()))% used" } ?? "–")")
                }
            } catch let e as FetchError {
                print(e.message)
            } catch {
                print(error.localizedDescription)
            }
            exit(0)
        }
        RunLoop.main.run()
    }

    let app = NSApplication.shared
    app.mainMenu = makeMainMenu()
    let controller = StatusController()
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(controller) { app.run() }
}

/// A menu bar app has no visible menu, but the Edit menu's shortcuts
/// (⌘C, ⌘V, ⌘A, ⌘Z) are what make copy and paste work in the sign-in window.
@MainActor
func makeMainMenu() -> NSMenu {
    let main = NSMenu()
    let appItem = NSMenuItem()
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: "Quit Alan's Claude Bar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    appItem.submenu = appMenu
    main.addItem(appItem)

    let editItem = NSMenuItem()
    let edit = NSMenu(title: "Edit")
    edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
    let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
    redo.keyEquivalentModifierMask = [.command, .shift]
    edit.addItem(.separator())
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    editItem.submenu = edit
    main.addItem(editItem)

    let windowItem = NSMenuItem()
    let window = NSMenu(title: "Window")
    window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    windowItem.submenu = window
    main.addItem(windowItem)
    return main
}
