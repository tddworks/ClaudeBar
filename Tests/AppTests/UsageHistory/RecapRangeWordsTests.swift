import Testing
import Foundation
import Monitoring
@testable import ClaudeBar

/// The recap's range choice in words: each range named for what it is
/// compared with, and an empty range said, never shown as zeros.
@Suite
struct RecapRangeWordsTests {
    @Test func `should compare this week with the same point last week, and last week with the whole week before`() {
        #expect(RecapRange.this(.week).comparedWith == "vs same point last week")
        #expect(RecapRange.last(.week).comparedWith == "vs the week before")
    }

    @Test func `should compare this month with the same point last month, and last month with the whole month before`() {
        #expect(RecapRange.this(.month).comparedWith == "vs same point last month")
        #expect(RecapRange.last(.month).comparedWith == "vs the month before")
    }

    @Test func `should say the chosen week held nothing`() {
        #expect(RecapRange.this(.week).emptyNote == "Nothing this week.")
        #expect(RecapRange.last(.week).emptyNote == "Nothing last week.")
    }

    @Test func `should say the chosen month held nothing`() {
        #expect(RecapRange.this(.month).emptyNote == "Nothing this month.")
        #expect(RecapRange.last(.month).emptyNote == "Nothing last month.")
    }

    @Test func `should name all four ranges for the chips`() {
        #expect(RecapRange.this(.week).title == "This week")
        #expect(RecapRange.last(.week).title == "Last week")
        #expect(RecapRange.this(.month).title == "This month")
        #expect(RecapRange.last(.month).title == "Last month")
    }
}
