import Foundation
import Testing
@testable import Quotas

/// A recap is what a range added up to across every provider, read in the one
/// unit every range offers, against the range before it. The one read that
/// sums across logins (CANONICAL §5, `Recap`).
@Suite
struct RecapTests {
    private let monday = Date(timeIntervalSince1970: 1_760_000_000)
    private let tuesday = Date(timeIntervalSince1970: 1_760_086_400)

    private let large = ModelUsageLine(model: "acme-large-2", totalTokens: 100, cost: 12)
    private let small = ModelUsageLine(model: "acme-small-1", totalTokens: 400, cost: 2)
    /// The days a recap was read for — the range it carries.
    private let week = DateRange.last(7, endingOn: Date(timeIntervalSince1970: 1_760_086_400),
                                      calendar: Calendar(identifier: .gregorian))

    /// A day with only the fields a test names set.
    private func day(_ date: Date, cost: Decimal = 0, tokens: Int = 0, workingTime: TimeInterval = 0,
                     sessions: Int = 1, savings: Decimal = 0, lines: [ModelUsageLine] = []) -> DailyUsageStat {
        DailyUsageStat(date: date, totalCost: cost, totalTokens: tokens, workingTime: workingTime,
                       sessionCount: sessions, cachedSavings: savings, lines: lines)
    }

    private func priced(_ stats: DailyUsageStat...) -> Days { Days(stats, knowsCost: true) }
    private func unpriced(_ stats: DailyUsageStat...) -> Days { Days(stats, knowsCost: false) }

    // MARK: - The unit

    @Test func `should read in cost when every provider prices its days`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 10, tokens: 100)),
                                 "b": priced(day(monday, cost: 5, tokens: 900))], before: [:])

        #expect(recap.unit == .cost)
        #expect(recap.total == 15)
    }

    /// One unpriced provider would count as $0 in dollars, so the whole recap
    /// reads in tokens.
    @Test func `should read in tokens when one provider prices nothing`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 10, tokens: 100)),
                                 "b": unpriced(day(monday, tokens: 900))], before: [:])

        #expect(recap.unit == .tokens)
        #expect(recap.total == 1_000)
    }

    /// A priced provider that was idle this week has nothing to say, and
    /// doesn't take dollars away from the ones that were used.
    @Test func `should keep cost when an idle provider has no cost this week`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 10, tokens: 100)),
                                 "b": priced(DailyUsageStat.empty(for: monday))], before: [:])

        #expect(recap.unit == .cost)
    }

    /// The total and the week before are read in one unit, so an unpriced
    /// provider used only the week before still turns the recap to tokens.
    @Test func `should read the week before in the same unit as the week`() {
        let recap = Recap(range: week, this: ["a": priced(day(tuesday, cost: 10, tokens: 100))],
                          before: ["b": unpriced(day(monday, tokens: 50))])

        #expect(recap.unit == .tokens)
        #expect(recap.change == 1)
    }

    /// Tokens mean what the chart means: input and output, never the cache.
    @Test func `should count tokens as the chart does, cache apart`() {
        let cached = DailyUsageStat(date: monday, totalCost: 0, totalTokens: 100, workingTime: 0, sessionCount: 1,
                                    cacheCreationTokens: 50, cacheReadTokens: 5_000)

        #expect(Recap(range: week, this: ["a": unpriced(cached)], before: [:]).total == 100)
    }

    /// Beside a dollar total, the tokens are told too; beside a token total
    /// they would only repeat it.
    @Test func `should tell the tokens beside a total in dollars, and not repeat them beside tokens`() {
        let dollars = Recap(range: week, this: ["a": priced(day(monday, cost: 10, tokens: 100))], before: [:])
        let tokens = Recap(range: week, this: ["a": unpriced(day(monday, tokens: 100))], before: [:])

        #expect(dollars.tokens == 100)
        #expect(tokens.tokens == nil)
    }

    // MARK: - The money line

    /// A partly priced range reads in tokens, but the priced side's dollars
    /// are still known — said in one line, with its people named.
    @Test func `should tell what the priced providers spent beside a tokens total`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 12, tokens: 100)),
                                  "b": unpriced(day(monday, tokens: 900))], before: [:])

        #expect(recap.unit == .tokens)
        #expect(recap.cost?.value == 12)
        #expect(recap.cost?.pricedBy == ["a"])
        #expect(recap.cost?.unpricedBy == ["b"])
    }

    /// A provider whose logs write cost zero everywhere is unpriced, not free:
    /// never a $0.00 in the money line.
    @Test func `should leave a zero-cost provider out of the money line`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 12, tokens: 100)),
                                  "b": priced(day(monday, cost: 0, tokens: 900))], before: [:])

        #expect(recap.cost?.pricedBy == ["a"])
        #expect(recap.cost?.unpricedBy == ["b"])
        #expect(recap.cost?.value == 12)
    }

    /// Beside a dollar total the line would repeat it, and with nothing priced
    /// it would be empty — gone both times.
    @Test func `should have no money line when the recap reads in cost or nothing priced`() {
        let dollars = Recap(range: week, this: ["a": priced(day(monday, cost: 10, tokens: 100))], before: [:])
        let tokens = Recap(range: week, this: ["a": unpriced(day(monday, tokens: 100))], before: [:])

        #expect(dollars.cost == nil)
        #expect(tokens.cost == nil)
    }

    /// A priced provider that sat idle this week counted nothing, so the line
    /// has nothing to say either.
    @Test func `should have no money line when the priced provider was idle this week`() {
        let recap = Recap(range: week, this: ["a": priced(DailyUsageStat.empty(for: monday)),
                                  "b": unpriced(day(monday, tokens: 900))], before: [:])

        #expect(recap.cost == nil)
    }

    /// The money's change is read from the same two ranges as the total's,
    /// when both sides count the same providers.
    @Test func `should compare the money with the same point before when both sides count the same providers`() {
        let recap = Recap(range: week, this: ["a": priced(day(tuesday, cost: 12, tokens: 100)),
                                  "b": unpriced(day(tuesday, tokens: 900))],
                          before: ["a": priced(day(monday, cost: 10, tokens: 50)),
                                   "b": unpriced(day(monday, tokens: 400))])

        #expect(recap.cost?.change == 0.2)
    }

    /// A provider that priced only one of the two ranges would make the
    /// change one over unlike sums.
    @Test func `should not compare the money when the counted providers differ`() {
        let recap = Recap(range: week, this: ["a": priced(day(tuesday, cost: 12, tokens: 100))],
                          before: ["a": priced(day(monday, cost: 10, tokens: 50)),
                                   "c": priced(day(monday, cost: 5, tokens: 20))])

        #expect(recap.cost?.change == nil)
    }

    @Test func `should have no money change when nothing was priced the range before`() {
        let recap = Recap(range: week, this: ["a": priced(day(tuesday, cost: 12, tokens: 100)),
                                  "b": unpriced(day(tuesday, tokens: 900))],
                          before: ["b": unpriced(day(monday, tokens: 400))])

        #expect(recap.cost?.change == nil)
    }

    /// The money line is the mirror of `tokens`: it stands beside any total
    /// that isn't dollars, whatever unit the page reads in.
    @Test func `should keep the money beside a total read in another unit`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 12, tokens: 100)),
                                  "b": unpriced(day(monday, tokens: 900))], before: [:])

        #expect(recap.read(in: .cache).cost?.value == 12)
    }

    // MARK: - The change

    @Test func `should compare the week with the one before it`() {
        let recap = Recap(range: week, this: ["a": priced(day(tuesday, cost: 12))], before: ["a": priced(day(monday, cost: 10))])

        #expect(recap.change == 0.2)
    }

    @Test func `should have no change when nothing was used the week before`() {
        let recap = Recap(range: week, this: ["a": priced(day(tuesday, cost: 12))],
                          before: ["a": priced(DailyUsageStat.empty(for: monday))])

        #expect(recap.change == nil)
    }

    // MARK: - The providers

    @Test func `should name each provider with its share, largest first`() {
        let recap = Recap(range: week, this: ["b": priced(day(monday, cost: 5)), "a": priced(day(monday, cost: 15))], before: [:])

        #expect(recap.providers == [Recap.Part(provider: "a", value: 15, share: 0.75),
                                    Recap.Part(provider: "b", value: 5, share: 0.25)])
    }

    @Test func `should leave out a provider that used nothing in the week`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 15)), "b": priced(DailyUsageStat.empty(for: monday))],
                          before: [:])

        #expect(recap.providers.map(\.provider) == ["a"])
    }

    // MARK: - The highlights, read across every provider

    /// The top model is the mix's, read over every provider's days at once.
    @Test func `should name the model that spent the most across every provider`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 2, tokens: 400, lines: [small])),
                                 "b": priced(day(monday, cost: 12, tokens: 100, lines: [large]))], before: [:])

        #expect(recap.topModel?.line.model == large.model)
    }

    /// The biggest day adds every provider's day up before it compares.
    @Test func `should name the day that added up to the most across every provider`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 8), day(tuesday, cost: 6)),
                                 "b": priced(day(monday, cost: 1), day(tuesday, cost: 5))], before: [:])

        #expect(recap.biggestDay?.date == tuesday)
        #expect(recap.biggestDay?.value == 11)
    }

    @Test func `should add up the cache savings, working time and sessions of every provider`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 1, workingTime: 3_600, sessions: 2, savings: 3)),
                                 "b": priced(day(monday, cost: 1, workingTime: 600, sessions: 1, savings: 1))],
                          before: [:])

        #expect(recap.cacheSavings == 4)
        #expect(recap.workingTime == 4_200)
        #expect(recap.sessions == 3)
    }

    // MARK: - The shape, read by the report

    /// The day-by-day is `DayActivity`'s read of the merged days: every day
    /// once, oldest first, each provider's day added in.
    @Test func `should read the day by day from the merged days, oldest first`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 8), day(tuesday, cost: 6)),
                                 "b": priced(day(monday, cost: 1), day(tuesday, cost: 5))], before: [:])

        #expect(recap.days.map(\.date) == [monday, tuesday])
        #expect(recap.days.map(\.value) == [9, 11])
    }

    /// The model-by-model is the mix's read: every model, largest first.
    @Test func `should read every model from the mix, largest first`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 2, tokens: 400, lines: [small])),
                                 "b": priced(day(monday, cost: 12, tokens: 100, lines: [large]))], before: [:])

        #expect(recap.models.map(\.line.model) == [large.model, small.model])
        #expect(recap.models.map(\.value) == [12, 2])
    }

    /// A week that held nothing has no shape to read.
    @Test func `should read no days and no models when the week held nothing`() {
        let recap = Recap(range: week, this: ["a": priced(DailyUsageStat.empty(for: monday))], before: [:])

        #expect(recap.days.isEmpty)
        #expect(recap.models.isEmpty)
    }

    // MARK: - The other units, the projects and each part's change

    /// A priced recap can be read in tokens too: every figure follows.
    @Test func `should read the same range in tokens when the person asks`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 10, tokens: 100)),
                                 "b": priced(day(monday, cost: 5, tokens: 900))],
                          before: ["a": priced(day(monday, cost: 1, tokens: 500))])
        let tokens = recap.read(in: .tokens)

        #expect(recap.units == [.cost, .tokens])
        #expect(tokens.unit == .tokens)
        #expect(tokens.total == 1_000)
        #expect(tokens.change == 1)
        #expect(tokens.providers.map(\.provider) == ["b", "a"])
    }

    /// Dollars would count an unpriced provider as nothing, so they are never offered.
    @Test func `should never offer cost when one provider prices nothing`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 10, tokens: 100)),
                                 "b": unpriced(day(monday, tokens: 900))], before: [:])

        #expect(recap.units == [.tokens])
        #expect(recap.read(in: .cost).unit == .tokens)
    }

    @Test func `should offer the cache as a unit when the range holds cache tokens`() {
        let cached = DailyUsageStat(date: monday, totalCost: 0, totalTokens: 100, workingTime: 0, sessionCount: 1,
                                    cacheCreationTokens: 50, cacheReadTokens: 150)
        let recap = Recap(range: week, this: ["a": unpriced(cached)], before: [:])

        #expect(recap.units == [.tokens, .cache])
        #expect(recap.read(in: .cache).total == 200)
    }

    @Test func `should tell each provider's change against the range before`() {
        let recap = Recap(range: week, this: ["a": priced(day(tuesday, cost: 15)), "b": priced(day(tuesday, cost: 5))],
                          before: ["a": priced(day(monday, cost: 10))])

        #expect(recap.providers.map(\.change) == [0.5, nil])
    }

    @Test func `should tell a model's change against the range before`() {
        let earlier = ModelUsageLine(model: large.model, totalTokens: 100, cost: 6)
        let recap = Recap(range: week, this: ["a": priced(day(tuesday, cost: 14, lines: [large, small]))],
                          before: ["a": priced(day(monday, cost: 6, lines: [earlier]))])

        #expect(recap.models.map { recap.change(of: $0) } == [1, nil])
    }

    /// Where the work went: every named project, and what the logs left unnamed.
    @Test func `should split the range by project across every provider`() {
        let site = ProjectUsageLine(project: "site", cost: 6)
        let app = ProjectUsageLine(project: "app", cost: 3)
        let a = DailyUsageStat(date: monday, totalCost: 8, totalTokens: 0, workingTime: 0, sessionCount: 1, projects: [site])
        let b = DailyUsageStat(date: monday, totalCost: 3, totalTokens: 0, workingTime: 0, sessionCount: 1, projects: [app])
        let recap = Recap(range: week, this: ["a": priced(a), "b": priced(b)], before: [:])

        #expect(recap.projects.map(\.line.project) == ["site", "app", ""])
        #expect(recap.projects.map(\.value) == [6, 3, 2])
    }

    @Test func `should split by no project when no log names one`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 8))], before: [:])

        #expect(recap.projects.isEmpty)
    }

    /// A day's list keeps the range's rows, each with its part of the day.
    @Test func `should tell each provider's part of a day, in the range's order`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 8), day(tuesday, cost: 6)),
                                 "b": priced(day(monday, cost: 2))], before: [:])

        #expect(recap.providers(on: monday).map(\.value) == [8, 2])
        #expect(recap.providers(on: monday).map(\.share) == [0.8, 0.2])
        #expect(recap.providers(on: tuesday).map(\.value) == [6, 0])
    }

    @Test func `should tell each model's part of a day, in the range's order`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 14, lines: [large, small]),
                                                           day(tuesday, cost: 2, lines: [small]))], before: [:])

        #expect(recap.parts(of: recap.models, on: tuesday).map(\.line.model) == [large.model, small.model])
        #expect(recap.parts(of: recap.models, on: tuesday).map(\.value) == [0, 2])
        #expect(recap.parts(of: recap.models, on: tuesday).map(\.share) == [0, 1])
    }

    /// An average over the days that held anything, so an idle weekend doesn't thin it.
    @Test func `should average over the days that held anything, and over the sessions`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 8, sessions: 3), day(tuesday, cost: 4, sessions: 1),
                                                           DailyUsageStat.empty(for: tuesday.addingTimeInterval(86_400)))],
                          before: [:])

        #expect(recap.activeDays == 2)
        #expect(recap.dailyAverage == 6)
        #expect(recap.perSession == 3)
    }

    // MARK: - Every figure's change

    /// Sessions, time worked, the active days, the averages and the cache
    /// each move against their own value before, as the total does.
    @Test func `should tell every figure's change against the range before`() {
        let recap = Recap(range: week,
                          this: ["a": priced(day(monday, cost: 6, workingTime: 3_600, sessions: 3, savings: 3),
                                             day(tuesday, cost: 6, workingTime: 3_600, sessions: 3, savings: 3))],
                          before: ["a": priced(day(monday, cost: 10, workingTime: 4_800, sessions: 4, savings: 4))])

        #expect(recap.change(of: .total) == .relative(0.2))
        #expect(recap.change(of: .sessions) == .relative(0.5))
        #expect(recap.change(of: .workingTime) == .relative(0.5))
        #expect(recap.change(of: .activeDays) == .relative(1))
        #expect(recap.change(of: .dailyAverage) == .relative(-0.4))
        #expect(recap.change(of: .perSession) == .relative(-0.2))
        #expect(recap.change(of: .cacheSavings) == .relative(0.5))
    }

    /// A rate moves in points: 50% to 75% is +25 points, never +50%.
    @Test func `should tell the cache hit rate's change in points`() {
        let cached = { (date: Date, read: Int, fresh: Int) in
            DailyUsageStat(date: date, totalCost: 1, totalTokens: 10, workingTime: 0, sessionCount: 1,
                           inputTokens: fresh, cacheReadTokens: read)
        }
        let recap = Recap(range: week, this: ["a": priced(cached(tuesday, 75, 25))],
                          before: ["a": priced(cached(monday, 50, 50))])

        #expect(recap.change(of: .cacheHitRate) == .points(0.25))
    }

    @Test func `should have no figure's change when nothing was used before`() {
        let recap = Recap(range: week, this: ["a": priced(day(tuesday, cost: 12, sessions: 2))], before: [:])

        #expect(Recap.Figure.allCases.allSatisfy { recap.change(of: $0) == nil })
    }

    /// The figures before are read in the recap's one unit, and follow it to another.
    @Test func `should read the figures before in the recap's unit`() {
        let recap = Recap(range: week, this: ["a": priced(day(tuesday, cost: 12, tokens: 300))],
                          before: ["a": priced(day(monday, cost: 10, tokens: 100))])

        #expect(recap.figuresBefore.total == 10)
        #expect(recap.read(in: .tokens).figuresBefore.total == 100)
        #expect(recap.read(in: .tokens).change(of: .total) == .relative(2))
    }

    // MARK: - Nothing

    @Test func `should hold nothing when no provider used anything in the week`() {
        let recap = Recap(range: week, this: ["a": priced(DailyUsageStat.empty(for: monday))], before: [:])

        #expect(recap.isEmpty)
        #expect(recap.providers.isEmpty)
        #expect(recap.topModel == nil)
        #expect(recap.biggestDay == nil)
        #expect(Recap(range: week, this: [:], before: [:]).isEmpty)
    }

    // MARK: - The range

    /// A recap says which days it sums — the one answer a header and a sender read.
    @Test func `should carry the days it was read for`() {
        let recap = Recap(range: week, this: ["a": priced(day(monday, cost: 1))], before: [:])

        #expect(recap.range == week)
    }
}
