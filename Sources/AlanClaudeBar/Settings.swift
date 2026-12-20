import Foundation

/// User settings kept in UserDefaults.
enum Settings {
    private static let useWeekdaysKey = "useWeekdays"
    /// Calendar weekday numbers (1 = Sunday … 7 = Saturday). Default Mon–Sat.
    static let defaultUseWeekdays: Set<Int> = [2, 3, 4, 5, 6, 7]

    /// The app was called ClaudeUsageBar before 0.2.0; carry its settings over once.
    static func migrateFromOldName() {
        let d = UserDefaults.standard
        guard d.object(forKey: useWeekdaysKey) == nil,
              let old = UserDefaults(suiteName: "io.github.enf-alan.claude-usage-bar"),
              let arr = old.array(forKey: useWeekdaysKey) as? [Int] else { return }
        d.set(arr, forKey: useWeekdaysKey)
    }

    /// "0.2.0", or "dev" when not built by scripts/package.sh.
    static var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        return (v == nil || v == "__VERSION__") ? "dev" : v!
    }

    static var useWeekdays: Set<Int> {
        get {
            guard let arr = UserDefaults.standard.array(forKey: useWeekdaysKey) as? [Int] else {
                return defaultUseWeekdays
            }
            let set = Set(arr.filter { (1...7).contains($0) })
            return set.isEmpty ? defaultUseWeekdays : set
        }
        set {
            UserDefaults.standard.set(newValue.sorted(), forKey: useWeekdaysKey)
        }
    }
}
