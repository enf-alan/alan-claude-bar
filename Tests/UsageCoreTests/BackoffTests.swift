import Foundation
import Testing
@testable import UsageCore

@Test func backoffDoublesAndCaps() {
    #expect(nextDelay(consecutive429: 0, retryAfter: nil) == 300)
    #expect(nextDelay(consecutive429: 1, retryAfter: nil) == 600)
    #expect(nextDelay(consecutive429: 2, retryAfter: nil) == 1200)
    #expect(nextDelay(consecutive429: 3, retryAfter: nil) == 2400)
    #expect(nextDelay(consecutive429: 4, retryAfter: nil) == 3600)
    #expect(nextDelay(consecutive429: 50, retryAfter: nil) == 3600)
}

@Test func retryAfterWinsWhenLonger() {
    #expect(nextDelay(consecutive429: 1, retryAfter: 0) == 600)
    #expect(nextDelay(consecutive429: 1, retryAfter: 60) == 600)
    #expect(nextDelay(consecutive429: 1, retryAfter: 5400) == 5400)
}
