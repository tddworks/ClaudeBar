import Foundation
import Testing
@testable import Quotas

/// *Account usage* — the days a vendor's period usage adds up to, on the
/// vendor's calendar (account-usage design §4).
@Suite
struct PeriodUsageDaysTests {
    /// The vendor's clock: Shanghai, UTC+8.
    private var vendor: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func at(_ day: Int, _ hour: Int = 0) -> Date {
        vendor.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func anHour(_ day: Int, _ hour: Int, _ model: String?, _ tokens: Int) -> PeriodUsage {
        PeriodUsage(period: DateInterval(start: at(day, hour), end: at(day, hour + 1)), model: model,
                    spend: Spend(totalTokens: tokens))
    }

    private func aDay(_ day: Int, _ model: String?, _ tokens: Int) -> PeriodUsage {
        PeriodUsage(period: DateInterval(start: at(day), end: at(day + 1)), model: model, spend: Spend(totalTokens: tokens))
    }

    private var range: DateRange { DateRange(first: at(9), last: at(10), calendar: vendor) }

    @Test func `should put each period on the vendor's day it starts in, every date present`() {
        let days = Days(periods: [aDay(10, "GLM-5.4", 300)], in: range, calendar: vendor)

        #expect(days.stats.map(\.date) == [at(9), at(10)])
        #expect(days.stats[0].isEmpty)
        #expect(days.stats[1].totalTokens == 300)
    }

    @Test func `should split a day by model, the lines adding up to it`() {
        let days = Days(periods: [aDay(10, "GLM-5.4", 300), aDay(10, "GLM-5.3-Flash", 700)], in: range, calendar: vendor)

        let day = days.stats[1]
        #expect(day.totalTokens == 1000)
        #expect(day.lines.map(\.model) == ["GLM-5.3-Flash", "GLM-5.4"])
    }

    @Test func `should know a day's hours when it was counted by the hour`() {
        let days = Days(periods: [anHour(10, 9, "GLM-5.4", 100), anHour(10, 9, "GLM-5.3-Flash", 50),
                                  anHour(10, 17, "GLM-5.4", 20)],
                        in: range, calendar: vendor)

        #expect(days.stats[1].hours.lines?.map(\.hour) == [9, 17])
        #expect(days.stats[1].hours.lines?.first?.spend.totalTokens == 150)
    }

    @Test func `should say a day's hours were not kept when it was counted as a whole day`() {
        let days = Days(periods: [aDay(10, "GLM-5.4", 300)], in: range, calendar: vendor)

        #expect(days.stats[1].hours == .notKept)
    }

    @Test func `should not take a short day for an hour when the clocks change`() {
        var losAngeles = Calendar(identifier: .gregorian)
        losAngeles.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let start = losAngeles.date(from: DateComponents(year: 2026, month: 3, day: 8))!
        let end = losAngeles.date(from: DateComponents(year: 2026, month: 3, day: 9))!
        let shortDay = PeriodUsage(period: DateInterval(start: start, end: end), model: "m", spend: Spend(totalTokens: 5))

        let days = Days(periods: [shortDay], in: DateRange(first: start, last: start, calendar: losAngeles), calendar: losAngeles)

        #expect(days.stats[0].hours == .notKept)
    }

    @Test func `should leave out a period outside the range`() {
        let days = Days(periods: [aDay(8, "GLM-5.4", 300), aDay(11, "GLM-5.4", 300)], in: range, calendar: vendor)

        #expect(days.isEmpty)
    }

    @Test func `should offer no cost when no period states one`() {
        let days = Days(periods: [anHour(10, 9, "GLM-5.4", 100)], in: range, calendar: vendor)

        #expect(days.hasCost == false)
        #expect(days.stats[1].workingTime == 0)
    }
}
