import Foundation

/// How long to wait before the next usage request after `consecutive429` rate-limit
/// answers in a row: base × 2^n (10, 20, 40 min with a 5 min base), capped at `cap`.
/// A longer `Retry-After` from the server wins.
public func nextDelay(consecutive429 n: Int, retryAfter: TimeInterval?,
                      base: TimeInterval = 300, cap: TimeInterval = 3600) -> TimeInterval {
    guard n > 0 else { return base }
    var delay = min(cap, base * pow(2, Double(min(n, 16))))
    if let r = retryAfter, r > delay { delay = r }
    return delay
}
