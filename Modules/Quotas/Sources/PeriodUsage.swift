import Foundation

/// WHAT ONE MODEL USED IN ONE PERIOD, as a source reports it — the hour of
/// *Hourly usage*, the day of *Daily usage*, whatever length the source
/// counts in (account-usage design §4). A vendor reports an account's usage
/// this way; a request on this Mac is a log's record, never a period's usage.
public struct PeriodUsage: Sendable, Equatable {
    public let period: DateInterval
    /// The model it counted; `nil` when the source names none — the day's
    /// unnamed line.
    public let model: String?
    public let spend: Spend

    public init(period: DateInterval, model: String?, spend: Spend) {
        self.period = period
        self.model = model
        self.spend = spend
    }

    /// An hour or less: it says when in the day it was spent. A day is a day
    /// even when the clocks change and it lasts 23 hours.
    var saysTheHour: Bool { period.duration <= 3600 }
}

extension Days {
    /// The days `periods` add up to, one per date of `range`, every date
    /// present (account-usage design §4). A period counts on the day of
    /// `calendar` it starts in — the vendor's calendar, so the days are the
    /// vendor's — split by model. A day counted by the hour knows its hours;
    /// one counted as a whole day doesn't keep them. A vendor's totals know
    /// no sessions or working time.
    public init(periods: [PeriodUsage], in range: DateRange, calendar: Calendar) {
        let byDay = Dictionary(grouping: periods.filter { range.contains($0.period.start, calendar: calendar) }) {
            calendar.startOfDay(for: $0.period.start)
        }
        let stats = range.days(in: calendar).map { day in
            Self.day(day, of: byDay[day] ?? [], calendar: calendar)
        }
        self.init(stats, knowsCost: periods.contains { $0.spend.cost > 0 })
    }

    private static func day(_ date: Date, of periods: [PeriodUsage], calendar: Calendar) -> DailyUsageStat {
        guard !periods.isEmpty else { return .empty(for: date) }
        let spend = periods.reduce(Spend.none) { $0 + $1.spend }
        let lines = ModelUsageLine.summed(periods.map { ModelUsageLine(name: $0.model ?? "", spend: $0.spend) })
        let hours: DayHours = periods.allSatisfy(\.saysTheHour)
            ? .known(HourUsageLine.summed(periods.map {
                HourUsageLine(hour: calendar.component(.hour, from: $0.period.start), spend: $0.spend)
            }))
            : .notKept
        return DailyUsageStat(date: date, totalCost: spend.cost, totalTokens: spend.totalTokens, workingTime: 0,
                              sessionCount: 0, inputTokens: spend.inputTokens, outputTokens: spend.outputTokens,
                              cacheCreationTokens: spend.cacheCreationTokens, cacheReadTokens: spend.cacheReadTokens,
                              lines: lines, hours: hours)
    }
}
