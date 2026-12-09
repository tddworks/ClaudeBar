import Testing
import Foundation
import Quotas
@testable import ClaudeBar

/// A recap's figures in words: an amount's change as a percent, a rate's in
/// points, and which way of a change is worth a warning.
@Suite
struct RecapFigureWordsTests {
    @Test func `should write an amount's change as a percent and a rate's in points`() {
        #expect(UsageFormat.change(Recap.Change.relative(0.125)) == "+13%")
        #expect(UsageFormat.change(Recap.Change.relative(-0.4)) == "\u{2212}40%")
        #expect(UsageFormat.change(Recap.Change.points(0.04)) == "+4 pts")
        #expect(UsageFormat.change(Recap.Change.points(-0.021)) == "\u{2212}2 pts")
    }

    @Test func `should warn when spend goes up, and when the cache hit rate goes down`() {
        #expect(Recap.Figure.perSession.warns(.relative(0.1)) == true)
        #expect(Recap.Figure.perSession.warns(.relative(-0.1)) == false)
        #expect(Recap.Figure.cacheHitRate.warns(.points(-0.04)) == true)
        #expect(Recap.Figure.cacheHitRate.warns(.points(0.04)) == false)
    }

    /// More sessions or more time worked is neither good nor bad.
    @Test func `should neither warn nor praise a change in how much was done`() {
        #expect(Recap.Figure.sessions.warns(.relative(0.5)) == nil)
        #expect(Recap.Figure.workingTime.warns(.relative(-0.5)) == nil)
        #expect(Recap.Figure.total.warns(.relative(0)) == nil)
    }

    /// "+0 pts" in green would praise a change too small to write.
    @Test func `should neither warn nor praise a change that rounds to nothing`() {
        #expect(Recap.Figure.cacheHitRate.warns(.points(0.0004)) == nil)
        #expect(Recap.Figure.perSession.warns(.relative(-0.004)) == nil)
    }

    @Test func `should say a figure the range doesn't have as nothing, never as zero`() {
        let empty = Recap.Figures(of: Days([], knowsCost: true), in: .cost)

        #expect(Recap.Figure.shown.allSatisfy { $0.value(of: empty, in: .cost, days: 7) == nil })
    }

    @Test func `should say the active days out of the days the range runs`() {
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        let days = Days([DailyUsageStat(date: date, totalCost: 2, totalTokens: 10, workingTime: 0, sessionCount: 1)],
                        knowsCost: true)

        #expect(Recap.Figure.activeDays.value(of: Recap.Figures(of: days, in: .cost), in: .cost, days: 7) == "1 of 7")
    }
}
