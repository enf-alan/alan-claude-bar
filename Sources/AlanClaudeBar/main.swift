import AppKit
import UsageCore

Settings.migrateFromOldName()

// `AlanClaudeBar --print`: fetch once, print the menu bar text and exit.
if CommandLine.arguments.contains("--print") {
    let done = DispatchSemaphore(value: 0)
    Task.detached {
        do {
            let u = try await UsageClient.fetch()
            let used = u.sevenDay?.utilization.map { "\(Int($0.rounded()))%" } ?? "–"
            let allowed = u.sevenDay?.resetsAt.map {
                Allowance(resetsAt: $0, now: Date(), useWeekdays: Settings.useWeekdays)
            }
            let a = allowed.map { "\(Int($0.percent.rounded()))%" } ?? "–"
            print("\(used) • \(a)")
            if let allowed { print("allowed by today: \(allowed.daysStarted) of \(allowed.totalDays) use days") }
            if let r = u.sevenDay?.resetsAt { print("7-day resets in \(formatRemaining(r.timeIntervalSinceNow))") }
            if let f = u.fiveHour?.utilization { print("5-hour: \(Int(f.rounded()))% used") }
        } catch let e as FetchError {
            print(e.message)
        } catch {
            print(error.localizedDescription)
        }
        done.signal()
    }
    done.wait()
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let controller = StatusController()
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(controller) { app.run() }
}
