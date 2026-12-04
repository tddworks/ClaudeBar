import Foundation
import Testing
@testable import Quotas

/// *Which hours spent it* — the last twenty-four clock hours, read from the
/// days' own hour lines, with the quota's running window marked on them
/// (daily-usage design §7).
@Suite
struct RecentHoursTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// 2026-10-20 00:00 UTC, and the day before.
    private let today = Date(timeIntervalSince1970: 1_792_454_400)
    private var yesterday: Date { today.addingTimeInterval(-86_400) }
    /// Today, 16:30.
    private var now: Date { today.addingTimeInterval(16.5 * 3600) }

    private func hour(_ hour: Int, cost: Decimal, tokens: Int = 0) -> HourUsageLine {
        HourUsageLine(hour: hour, spend: Spend(totalTokens: tokens, cost: cost))
    }

    private func day(_ date: Date, hours: [HourUsageLine]?, calendar: Calendar? = nil) -> DailyUsageStat {
        let lines = hours ?? []
        let cost = lines.reduce(Decimal(0)) { $0 + $1.spend.cost }
        let tokens = lines.reduce(0) { $0 + $1.spend.totalTokens }
        return DailyUsageStat(date: date, totalCost: hours == nil ? 1 : cost, totalTokens: hours == nil ? 10 : tokens,
                              workingTime: 0, sessionCount: 1, hours: hours.map(DayHours.known) ?? .notRead)
    }

    private func recent(_ stats: [DailyUsageStat], at now: Date? = nil, calendar: Calendar? = nil) -> RecentHours {
        RecentHours(of: Days(stats, knowsCost: true), endingAt: now ?? self.now, calendar: calendar ?? self.calendar)
    }

    @Test func `should show twenty-four hours, the last one holding now`() {
        let hours = recent([day(yesterday, hours: []), day(today, hours: [])])

        #expect(hours.hours.count == 24)
        #expect(hours.hours.last?.start == today.addingTimeInterval(16 * 3600))
        #expect(hours.hours.first?.start == yesterday.addingTimeInterval(17 * 3600))
    }

    @Test func `should read each hour from its own day`() {
        let hours = recent([day(yesterday, hours: [hour(18, cost: 3), hour(9, cost: 50)]),
                            day(today, hours: [hour(16, cost: 2), hour(9, cost: 5)])])

        #expect(hours.value(of: hours.hours[1], in: .cost) == 3)   // yesterday 18:00
        #expect(hours.value(of: hours.hours[16], in: .cost) == 5)  // today 09:00
        #expect(hours.value(of: hours.hours[23], in: .cost) == 2)  // today 16:00
        #expect(hours.total(in: .cost) == 10)                      // yesterday 09:00 is outside
    }

    @Test func `should read an idle hour of a known day as nothing`() {
        let hours = recent([day(yesterday, hours: []), day(today, hours: [hour(16, cost: 2)])])

        #expect(hours.value(of: hours.hours[10], in: .cost) == 0)
        #expect(hours.hours[10].isKnown)
    }

    /// A day kept before hours were: it used something, and nothing says when.
    @Test func `should say an hour is not known when its day's hours were never kept`() {
        let hours = recent([day(yesterday, hours: nil), day(today, hours: [hour(16, cost: 2)])])

        #expect(!hours.hours[0].isKnown)
        #expect(hours.value(of: hours.hours[0], in: .cost) == nil)
        #expect(hours.hours[23].isKnown)
        #expect(hours.hasUnknownHours)
        #expect(hours.total(in: .cost) == 2)
    }

    @Test func `should say an hour is not known when the range holds no day for it`() {
        let hours = recent([day(today, hours: [hour(16, cost: 2)])])

        #expect(!hours.hours[0].isKnown)
        #expect(hours.hours[23].isKnown)
    }

    @Test func `should read the hours in the unit asked`() {
        let hours = recent([day(yesterday, hours: []), day(today, hours: [hour(16, cost: 2, tokens: 900)])])

        #expect(hours.total(in: .tokens) == 900)
    }

    /// A log that keeps only a total (Mistral's sessions) says no input or output.
    @Test func `should draw an hour's tokens its log didn't split into input and output as their own part`() {
        let split = recent([day(yesterday, hours: []), day(today, hours: [
            HourUsageLine(hour: 16, spend: Spend(inputTokens: 600, outputTokens: 300, totalTokens: 900))])])
        let totalOnly = recent([day(yesterday, hours: []), day(today, hours: [hour(16, cost: 2, tokens: 900)])])

        #expect(split.hours[23].spend?.parts(in: .tokens).map(\.kind) == [.input, .output])
        #expect(totalOnly.hours[23].spend?.parts(in: .tokens).map(\.kind) == [.tokens])
        #expect(totalOnly.hours[23].spend?.unsplitTokens == 900)
    }

    @Test func `should be empty when no known hour held anything`() {
        let idle = recent([day(yesterday, hours: [hour(2, cost: 9)]), day(today, hours: [])])
        let used = recent([day(yesterday, hours: []), day(today, hours: [hour(16, cost: 2)])])

        #expect(idle.isEmpty)
        #expect(!used.isEmpty)
    }

    @Test func `should make the hour that comes twice in autumn one bar`() throws {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        // 2026-10-25: 03:00 CEST goes back to 02:00 CET; 12:00 CET is 11:00 UTC.
        let day = try #require(berlin.date(from: DateComponents(year: 2026, month: 10, day: 25)))
        let noon = try #require(berlin.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 12, minute: 30)))
        let before = try #require(berlin.date(byAdding: .day, value: -1, to: day))
        let hours = recent([self.day(before, hours: []), self.day(day, hours: [hour(2, cost: 4)])], at: noon, calendar: berlin)

        let twos = hours.hours.filter { berlin.component(.hour, from: $0.start) == 2 && berlin.isDate($0.start, inSameDayAs: day) }
        #expect(twos.count == 1)
        #expect(hours.total(in: .cost) == 4)
    }

    @Test func `should end with the hour that holds now during the hour that comes twice`() throws {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        // 2026-10-25 01:30 UTC is the second 02:30 in Berlin, CET.
        let secondHalfPastTwo = Date(timeIntervalSince1970: 1_792_891_800)
        let day = berlin.startOfDay(for: secondHalfPastTwo)
        let before = try #require(berlin.date(byAdding: .day, value: -1, to: day))
        let hours = recent([self.day(before, hours: []), self.day(day, hours: [])], at: secondHalfPastTwo, calendar: berlin)

        let last = try #require(hours.hours.last)
        #expect(last.start <= secondHalfPastTwo && secondHalfPastTwo < last.end)
    }

    @Test func `should mark the running window, not a shorter one that has not started`() {
        let running = UsageQuota(percentRemaining: 30, quotaType: .session, providerId: "claude",
                                 resetsAt: now.addingTimeInterval(3600), windowDuration: 5 * 3600)
        let notStarted = UsageQuota(percentRemaining: 90, quotaType: .timeLimit("burst"), providerId: "claude",
                                    resetsAt: now.addingTimeInterval(2 * 3600), windowDuration: 3600)
        let hours = recent([day(yesterday, hours: []), day(today, hours: [])])

        #expect(hours.window(of: [notStarted, running])?.end == running.resetsAt)
    }

    @Test func `should mark the running window of the shortest quota that fits in the hours`() {
        let resets = now.addingTimeInterval(2 * 3600)
        let session = UsageQuota(percentRemaining: 30, quotaType: .session, providerId: "claude",
                                 resetsAt: resets, windowDuration: 5 * 3600)
        let weekly = UsageQuota(percentRemaining: 60, quotaType: .weekly, providerId: "claude",
                                resetsAt: now.addingTimeInterval(86_400), windowDuration: 7 * 86_400)
        let hours = recent([day(yesterday, hours: []), day(today, hours: [])])

        let window = hours.window(of: [weekly, session])

        #expect(window == DateInterval(start: resets.addingTimeInterval(-5 * 3600), end: resets))
    }

    @Test func `should mark no window when no quota says how long its window is`() {
        let session = UsageQuota(percentRemaining: 30, quotaType: .session, providerId: "claude",
                                 resetsAt: now.addingTimeInterval(3600))
        let hours = recent([day(yesterday, hours: []), day(today, hours: [])])

        #expect(hours.window(of: [session]) == nil)
    }

    @Test func `should mark no window once its reset has passed`() {
        let session = UsageQuota(percentRemaining: 30, quotaType: .session, providerId: "claude",
                                 resetsAt: now.addingTimeInterval(-60), windowDuration: 5 * 3600)
        let hours = recent([day(yesterday, hours: []), day(today, hours: [])])

        #expect(hours.window(of: [session]) == nil)
    }

    @Test func `should tell whether an hour falls in the window`() {
        let resets = now.addingTimeInterval(2 * 3600)  // 18:30; the window opened at 13:30
        let window = DateInterval(start: resets.addingTimeInterval(-5 * 3600), end: resets)
        let hours = recent([day(yesterday, hours: []), day(today, hours: [])])

        #expect(hours.hours[20].overlaps(window))   // 13:00 – 14:00
        #expect(!hours.hours[19].overlaps(window))  // 12:00 – 13:00
    }

    @Test func `should sum what the known hours spent`() {
        let hours = recent([day(yesterday, hours: nil), day(today, hours: [hour(16, cost: 2, tokens: 900), hour(9, cost: 1)])])

        #expect(hours.spend?.cost == 3)
        #expect(hours.spend?.totalTokens == 900)
    }

    @Test func `should have no total when no hour is known`() {
        let hours = recent([day(yesterday, hours: nil), day(today, hours: nil)])

        #expect(hours.spend == nil)
        #expect(hours.total(in: .cost) == nil)
    }

    @Test func `should span from the first hour's start to the last one's end`() {
        let hours = recent([day(yesterday, hours: []), day(today, hours: [])])

        #expect(hours.interval == DateInterval(start: yesterday.addingTimeInterval(17 * 3600),
                                               end: today.addingTimeInterval(17 * 3600)))
    }

    @Test func `should find the hour holding a moment`() {
        let hours = recent([day(yesterday, hours: []), day(today, hours: [])])

        #expect(hours.hour(at: today.addingTimeInterval(9.5 * 3600))?.start == today.addingTimeInterval(9 * 3600))
        #expect(hours.hour(at: today.addingTimeInterval(20 * 3600)) == nil)
    }

    @Test func `should mark no window that has not started yet`() {
        let session = UsageQuota(percentRemaining: 100, quotaType: .session, providerId: "claude",
                                 resetsAt: now.addingTimeInterval(6 * 3600), windowDuration: 5 * 3600)
        let hours = recent([day(yesterday, hours: []), day(today, hours: [])])

        #expect(hours.window(of: [session]) == nil)
    }

    @Test func `should keep now in the last hour during the hour that comes twice in autumn`() throws {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        // 2026-10-25: 01:30 UTC is 02:30 CET, the second 02:00 of the day.
        let day = try #require(berlin.date(from: DateComponents(year: 2026, month: 10, day: 25)))
        let before = try #require(berlin.date(byAdding: .day, value: -1, to: day))
        let repeated = Date(timeIntervalSince1970: 1_792_891_800)
        let hours = recent([self.day(before, hours: []), self.day(day, hours: [])], at: repeated, calendar: berlin)

        #expect(hours.hour(at: repeated) == hours.hours.last)
    }

    // MARK: - Cache hit rate

    private func asked(_ hour: Int, input: Int, cacheWrite: Int = 0, cacheRead: Int) -> HourUsageLine {
        HourUsageLine(hour: hour, spend: Spend(inputTokens: input, cacheCreationTokens: cacheWrite,
                                               cacheReadTokens: cacheRead, totalTokens: input))
    }

    @Test func `should read an hour's cache hit rate, none for an idle or unknown hour`() {
        let hours = recent([day(yesterday, hours: nil),
                            day(today, hours: [asked(16, input: 20, cacheRead: 80)])])

        #expect(hours.cacheHitRate(of: hours.hours[23]) == 0.8)   // today 16:00
        #expect(hours.cacheHitRate(of: hours.hours[20]) == nil)   // today 13:00, idle
        #expect(hours.cacheHitRate(of: hours.hours[0]) == nil)    // yesterday, hours not kept
    }

    @Test func `should read the known hours' cache hit rate from their summed tokens`() {
        let hours = recent([day(yesterday, hours: []),
                            day(today, hours: [asked(15, input: 10, cacheRead: 90), asked(16, input: 900, cacheRead: 0)])])

        #expect(hours.cacheHitRate == 0.09)
    }

    @Test func `should count an hour's cache writes as misses in its hit rate`() {
        let hours = recent([day(yesterday, hours: []),
                            day(today, hours: [asked(15, input: 20, cacheWrite: 80, cacheRead: 900),
                                               asked(16, input: 0, cacheWrite: 1_000, cacheRead: 0)])])

        #expect(hours.cacheHitRate(of: hours.hours[22]) == 0.9)   // today 15:00
        #expect(hours.cacheHitRate == 0.45)                       // 900 of 2000 asked
    }
}
