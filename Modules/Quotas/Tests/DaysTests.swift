import Foundation
import Testing
@testable import Quotas

/// A range of days answers the page's questions — which models, in order; a
/// day's lines, largest first; its total in the unit asked; which units it
/// offers — so the view renders and never decides (CANONICAL §5, `Days`).
@Suite
struct DaysTests {
    private let date = Date(timeIntervalSince1970: 1_760_000_000)

    private func day(_ cost: Decimal, lines: [ModelUsageLine], tokens: Int = 0,
                     cacheWrite: Int = 0, cacheRead: Int = 0) -> DailyUsageStat {
        DailyUsageStat(date: date, totalCost: cost, totalTokens: tokens, workingTime: 0, sessionCount: 1,
                       cacheCreationTokens: cacheWrite, cacheReadTokens: cacheRead, lines: lines)
    }

    private let opus = ModelUsageLine(model: "claude-opus-4-6", inputTokens: 100, totalTokens: 120, cost: 12)
    private let sonnet = ModelUsageLine(model: "claude-sonnet-5", inputTokens: 300, totalTokens: 400, cost: 2)
    private let unnamed = ModelUsageLine(model: "", totalTokens: 50, cost: 1)

    @Test func `should name the days' models in name order, the unnamed line apart`() {
        let days = Days([day(15, lines: [sonnet, unnamed, opus]), day(0, lines: [opus])], knowsCost: true)

        #expect(days.models == ["claude-opus-4-6", "claude-sonnet-5"])
        #expect(days.hasModels)
    }

    @Test func `should offer no model split when no day names a model`() {
        let days = Days([day(5, lines: [unnamed]), day(3, lines: [])], knowsCost: true)

        #expect(days.models.isEmpty)
        #expect(!days.hasModels)
    }

    @Test func `should read a day's lines largest first in the unit asked`() {
        let mixed = day(15, lines: [sonnet, unnamed, opus])

        #expect(Days([mixed], knowsCost: true).lines(of: mixed, in: .cost).map(\.model)
            == ["claude-opus-4-6", "claude-sonnet-5", ""])
        #expect(Days([mixed], knowsCost: true).lines(of: mixed, in: .tokens).map(\.model)
            == ["claude-sonnet-5", "claude-opus-4-6", ""])
    }

    @Test func `should add up each model's part over the range, largest first, the unnamed line among them`() {
        let days = Days([day(15, lines: [sonnet, unnamed, opus]), day(14, lines: [opus])], knowsCost: true)

        let lines = days.lines(in: .cost)

        #expect(lines.map(\.model) == ["claude-opus-4-6", "claude-sonnet-5", ""])
        #expect(lines.map { $0.spend.value(in: .cost) } == [24, 2, 1])
        #expect(days.lines(in: .tokens).map(\.model) == ["claude-sonnet-5", "claude-opus-4-6", ""])
    }

    @Test func `should order models that spent the same by name, so the list never reshuffles`() {
        let haiku = ModelUsageLine(model: "claude-haiku-5", totalTokens: 10, cost: 2)
        let days = Days([day(4, lines: [sonnet, haiku])], knowsCost: true)

        #expect(days.lines(in: .cost).map(\.model) == ["claude-haiku-5", "claude-sonnet-5"])
    }

    @Test func `should keep the range's models in their order on a day, nothing for one the day didn't use`() {
        let onlyOpus = day(14, lines: [opus])
        let days = Days([day(15, lines: [sonnet, unnamed, opus]), onlyOpus], knowsCost: true)

        let lines = days.lines(in: .cost, on: onlyOpus)

        #expect(lines.map(\.model) == ["claude-opus-4-6", "claude-sonnet-5", ""])
        #expect(lines.map { $0.spend.value(in: .cost) } == [12, 0, 0])
    }

    @Test func `should total the days in the unit asked`() {
        let days = Days([day(15, lines: [opus], tokens: 900, cacheWrite: 10, cacheRead: 40),
                         day(3, lines: [sonnet], tokens: 100, cacheWrite: 5, cacheRead: 20)], knowsCost: true)

        #expect(days.total(in: .cost) == 18)
        #expect(days.total(in: .tokens) == 1000)
        #expect(days.total(in: .cache) == 75)
    }

    @Test func `should read a day's total in the unit asked`() {
        let mixed = day(15, lines: [opus, unnamed], tokens: 900, cacheWrite: 10, cacheRead: 40)
        let days = Days([mixed], knowsCost: true)

        #expect(days.value(of: mixed, in: .cost) == 15)
        #expect(days.value(of: mixed, in: .tokens) == 900)
        #expect(days.value(of: mixed, in: .cache) == 50)
    }

    @Test func `should offer cost when the log prices its records and a day holds one`() {
        let days = Days([day(15, lines: [opus]), day(0, lines: [])], knowsCost: true)

        #expect(days.hasCost)
        #expect(days.units == [.cost, .tokens])
        #expect(days.defaultUnit == .cost)
    }

    @Test func `should offer no cost when no day holds one, and count tokens instead`() {
        let days = Days([day(0, lines: [opus], tokens: 900), day(0, lines: [])], knowsCost: true)

        #expect(!days.hasCost)
        #expect(days.units == [.tokens])
        #expect(days.defaultUnit == .tokens)
    }

    @Test func `should offer no cost when the log prices nothing`() {
        let days = Days([day(0, lines: [opus], tokens: 900)], knowsCost: false)

        #expect(!days.hasCost)
        #expect(days.units == [.tokens])
    }

    /// Cache, by the same rule as cost, is offered only when a day of the
    /// range read or wrote the cache (daily-usage design §9).
    @Test func `should offer cache only when a day of the range read or wrote the cache`() {
        let reading = Days([day(15, lines: [opus], tokens: 900, cacheWrite: 10, cacheRead: 40)], knowsCost: true)
        let untouched = Days([day(15, lines: [opus], tokens: 900)], knowsCost: true)

        #expect(reading.units == [.cost, .tokens, .cache])
        #expect(untouched.units == [.cost, .tokens])
        #expect(Days([day(0, lines: [opus], tokens: 900, cacheRead: 5)], knowsCost: false).units == [.tokens, .cache])
    }

    @Test func `should add up what the cache saved over the range`() {
        let saved = { (savings: String) in
            DailyUsageStat(date: self.date, totalCost: 1, totalTokens: 0, workingTime: 0, sessionCount: 1,
                           cachedSavings: Decimal(string: savings)!)
        }

        #expect(Days([saved("0.25"), saved("1.75")], knowsCost: true).cacheSavings == 2)
    }

    @Test func `should hold nothing when every day is empty`() {
        let idle = DailyUsageStat.empty(for: date)

        #expect(Days([idle], knowsCost: true).isEmpty)
        #expect(!Days([idle, day(1, lines: [], tokens: 10)], knowsCost: true).isEmpty)
    }

    @Test func `should add up the working time and sessions of the range`() {
        let worked = { (seconds: TimeInterval, sessions: Int) in
            DailyUsageStat(date: self.date, totalCost: 0, totalTokens: 1, workingTime: seconds, sessionCount: sessions)
        }

        let days = Days([worked(3_600, 2), worked(600, 1)], knowsCost: true)

        #expect(days.workingTime == 4_200)
        #expect(days.sessions == 3)
    }

    /// A range summed from buckets knows no sessions, and a recap leaves the
    /// figures out rather than show part of them read as the whole.
    @Test func `should not know the range's sessions when a day of it does not`() {
        let counted = DailyUsageStat(date: date, totalCost: 0, totalTokens: 1, workingTime: 60, sessionCount: 2)
        let whole = DailyUsageStat(date: date.addingTimeInterval(86_400), totalCost: 0, totalTokens: 5,
                                   workingTime: 0, sessionCount: nil)

        #expect(Days([counted, whole], knowsCost: true).sessions == nil)
        #expect(Days([whole], knowsCost: true).sessions == nil)
    }

    /// Several ranges read as one: a date's days add up, every date kept once,
    /// oldest first.
    @Test func `should read several ranges as one, adding up each date`() {
        let tomorrow = date.addingTimeInterval(86_400)
        let first = Days([day(2, lines: [opus], tokens: 120),
                          DailyUsageStat(date: tomorrow, totalCost: 1, totalTokens: 5, workingTime: 0, sessionCount: 1)],
                         knowsCost: true)
        let second = Days([day(3, lines: [sonnet], tokens: 400)], knowsCost: true)

        let merged = Days.merged([first, second])

        #expect(merged.stats.map(\.date) == [date, tomorrow])
        #expect(merged.stats.map(\.totalCost) == [5, 1])
        #expect(merged.stats[0].lines.map(\.model) == [opus.model, sonnet.model])
        #expect(merged.knowsCost)
    }

    /// Cost speaks for the merged range only when every range prices.
    @Test func `should know cost only when every range it reads prices its records`() {
        let priced = Days([day(2, lines: [], tokens: 1)], knowsCost: true)
        let unpriced = Days([day(0, lines: [], tokens: 1)], knowsCost: false)

        #expect(!Days.merged([priced, unpriced]).knowsCost)
    }

    @Test func `should keep cost when a range that read nothing doesn't price its records`() {
        let priced = Days([day(2, lines: [], tokens: 1)], knowsCost: true)
        let idle = Days([DailyUsageStat(date: date, totalCost: 0, totalTokens: 0, workingTime: 0, sessionCount: 0)],
                        knowsCost: false)

        #expect(Days.merged([priced, idle]).knowsCost)
    }

    @Test func `should sum what the whole range spent`() {
        let days = Days([day(15, lines: [], tokens: 100, cacheRead: 5), day(3, lines: [], tokens: 20)], knowsCost: true)

        #expect(days.spend.cost == 18)
        #expect(days.spend.totalTokens == 120)
        #expect(days.spend.cacheReadTokens == 5)
    }

    // MARK: - Cache hit rate

    private func asked(input: Int, cacheWrite: Int = 0, cacheRead: Int) -> DailyUsageStat {
        DailyUsageStat(date: date, totalCost: 0, totalTokens: input, workingTime: 0, sessionCount: 1,
                       inputTokens: input, cacheCreationTokens: cacheWrite, cacheReadTokens: cacheRead)
    }

    @Test func `should read a day's cache hit rate, none for a day that asked nothing`() {
        let busy = asked(input: 10, cacheRead: 90)
        let idle = asked(input: 0, cacheRead: 0)
        let days = Days([busy, idle], knowsCost: false)

        #expect(days.cacheHitRate(of: busy) == 0.9)
        #expect(days.cacheHitRate(of: idle) == nil)
    }

    @Test func `should read the range's cache hit rate from its summed tokens, not an average of days`() {
        // 90% of 100 and 0% of 900: 90 of 1000 came from the cache, not the 45% an average says.
        let days = Days([asked(input: 10, cacheRead: 90), asked(input: 900, cacheRead: 0)], knowsCost: false)

        #expect(days.cacheHitRate == 0.09)
    }

    @Test func `should count a day's cache writes as misses in its hit rate`() {
        let day = asked(input: 20, cacheWrite: 80, cacheRead: 900)
        let days = Days([day, asked(input: 0, cacheWrite: 1_000, cacheRead: 0)], knowsCost: false)

        #expect(days.cacheHitRate(of: day) == 0.9)
        #expect(days.cacheHitRate == 0.45)   // 900 of 2000 asked
    }

    @Test func `should offer the cache hit rate only when a day read from the cache`() {
        #expect(Days([asked(input: 10, cacheRead: 5), asked(input: 3, cacheRead: 0)], knowsCost: false).offersCacheHitRate)
        #expect(!Days([asked(input: 10, cacheRead: 0)], knowsCost: false).offersCacheHitRate)
    }
}
