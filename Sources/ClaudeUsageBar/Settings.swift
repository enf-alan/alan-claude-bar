import Foundation

/// User settings kept in UserDefaults.
enum Settings {
    private static let useWeekdaysKey = "useWeekdays"
    /// Calendar weekday numbers (1 = Sunday … 7 = Saturday). Default Mon–Sat.
    static let defaultUseWeekdays: Set<Int> = [2, 3, 4, 5, 6, 7]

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
