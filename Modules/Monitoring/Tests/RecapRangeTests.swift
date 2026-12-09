import Testing
import Foundation
import Quotas
import DataSources
import Providers
@testable import Monitoring

/// The recap's ranges: *This week* is the calendar's week that holds today,
/// *Last week* the one before it; *This month* the calendar's month, *Last
/// month* the one before it. Each is read against its period's one before.
@Suite
struct RecapRangeTests {
    private let calendar = DataSources.calendar()
    private let now = Date(timeIntervalSince1970: 1_760_000_000)

    private func period(_ period: RecapPeriod) -> DateRange { period.range(containing: now, calendar: calendar) }
    private func before(_ range: DateRange, _ period: RecapPeriod) -> DateRange { period.before(range, calendar: calendar) }

    @Test func `should offer this and last of a week, then of a month`() {
        #expect(RecapRange.allCases == [.this(.week), .last(.week), .this(.month), .last(.month)])
    }

    @Test func `should name the calendar week that holds today as this week`() {
        #expect(RecapRange.this(.week).range(containing: now, calendar: calendar) == period(.week))
    }

    @Test func `should name the week before this one as last week`() {
        #expect(RecapRange.last(.week).range(containing: now, calendar: calendar) == before(period(.week), .week))
    }

    @Test func `should name the calendar month that holds today as this month`() {
        #expect(RecapRange.this(.month).range(containing: now, calendar: calendar) == period(.month))
    }

    @Test func `should name the month before this one as last month`() {
        #expect(RecapRange.last(.month).range(containing: now, calendar: calendar) == before(period(.month), .month))
    }

    /// A Monday-first calendar in UTC, so the dates below are the ones named.
    private let gregorian: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        gregorian.date(from: DateComponents(year: year, month: month, day: day, hour: 15))!
    }

    private func days(_ first: Date, _ last: Date) -> DateRange {
        DateRange(first: first, last: last, calendar: gregorian)
    }

    @Test func `should call this week and this month open, and last week and last month closed`() {
        #expect(RecapRange.this(.week).isOpen)
        #expect(RecapRange.this(.month).isOpen)
        #expect(!RecapRange.last(.week).isOpen)
        #expect(!RecapRange.last(.month).isOpen)
    }

    /// On a Monday, this week holds one day: it is read against last Monday,
    /// not all of last week — so it doesn't read as a fall every Monday.
    @Test func `should read this week against last week up to the same day`() {
        let monday = date(2026, 10, 19)
        let wednesday = date(2026, 10, 21)

        #expect(RecapRange.this(.week).rangeBefore(containing: monday, calendar: gregorian)
                == days(date(2026, 10, 12), date(2026, 10, 12)))
        #expect(RecapRange.this(.week).rangeBefore(containing: wednesday, calendar: gregorian)
                == days(date(2026, 10, 12), date(2026, 10, 14)))
    }

    @Test func `should read this month against last month up to the same day`() {
        #expect(RecapRange.this(.month).rangeBefore(containing: date(2026, 10, 15), calendar: gregorian)
                == days(date(2026, 9, 1), date(2026, 9, 15)))
    }

    /// February has no 31st: the same point before is the whole of it.
    @Test func `should read the end of a long month against the whole of a shorter one`() {
        #expect(RecapRange.this(.month).rangeBefore(containing: date(2026, 3, 31), calendar: gregorian)
                == days(date(2026, 2, 1), date(2026, 2, 28)))
    }

    @Test func `should read last week against the whole week before it`() {
        #expect(RecapRange.last(.week).rangeBefore(containing: date(2026, 10, 21), calendar: gregorian)
                == days(date(2026, 10, 5), date(2026, 10, 11)))
    }

    @Test func `should read last month against the whole month before it`() {
        let month = period(.month)

        #expect(RecapRange.last(.month).rangeBefore(containing: now, calendar: calendar) == before(before(month, .month), .month))
    }
}
