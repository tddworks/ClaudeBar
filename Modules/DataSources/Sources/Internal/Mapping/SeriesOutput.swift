import Foundation
import Quotas

/// What a mapping script returns when its data source answers a series —
/// `{ periods: [...] }`, one per period and model (account-usage design §4).
struct SeriesOutput: Decodable {
    let periods: [Period]

    struct Period: Decodable {
        /// When it starts, on the series' clock: `yyyy-MM-dd HH:mm:ss`,
        /// `yyyy-MM-dd HH:mm` or `yyyy-MM-dd`.
        let start: String
        /// When it ends; left out, the start says the length — a date is a
        /// day, a date and a time an hour.
        let end: String?
        let model: String?
        let tokens: Tokens?
        /// The source's own cost, when it states one.
        let cost: Decimal?

        struct Tokens: Decodable {
            let total: Int?
            let input: Int?
            let output: Int?
            let cacheWrite: Int?
            let cacheRead: Int?
        }
    }

    /// The periods, timed on `zone`. A period that used nothing is left out;
    /// a time that is no time, or a count below zero, fails the read — a
    /// read that failed is not an empty day.
    func periods(in zone: TimeZone, file: String) throws -> [PeriodUsage] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return try periods.compactMap { period in
            guard let (start, length) = Self.moment(period.start, in: zone) else {
                throw UsageError.parseFailed("Mapping script '\(file)' returned a period starting '\(period.start)', which is no time")
            }
            let end: Date
            if let text = period.end {
                guard let read = Self.moment(text, in: zone)?.at, read > start else {
                    throw UsageError.parseFailed("Mapping script '\(file)' returned a period ending '\(text)', which is no end")
                }
                end = read
            } else {
                end = calendar.date(byAdding: length, value: 1, to: start) ?? start
            }
            let tokens = period.tokens
            let counts = [tokens?.total, tokens?.input, tokens?.output, tokens?.cacheWrite, tokens?.cacheRead].compactMap { $0 }
            guard counts.allSatisfy({ $0 >= 0 }), (period.cost ?? 0) >= 0 else {
                throw UsageError.parseFailed("Mapping script '\(file)' returned a period starting '\(period.start)' that used less than nothing")
            }
            let input = tokens?.input ?? 0, output = tokens?.output ?? 0
            let (sum, overflowed) = input.addingReportingOverflow(output)
            guard !overflowed else {
                throw UsageError.parseFailed("Mapping script '\(file)' returned a period starting '\(period.start)' too large to add up")
            }
            let spend = Spend(inputTokens: input, outputTokens: output,
                              cacheCreationTokens: tokens?.cacheWrite ?? 0, cacheReadTokens: tokens?.cacheRead ?? 0,
                              totalTokens: tokens?.total ?? sum, cost: period.cost ?? 0)
            guard spend.totalTokens > 0 || spend.cacheCreationTokens > 0 || spend.cacheReadTokens > 0 || spend.cost > 0 else {
                return nil
            }
            return PeriodUsage(period: DateInterval(start: start, end: end), model: period.model, spend: spend)
        }
    }

    /// `text` on `zone`, and the length its precision says: a day for a
    /// date, an hour for a date and a time. Text the format doesn't give back
    /// unchanged — `2026-02-30` — is no time.
    private static func moment(_ text: String, in zone: TimeZone) -> (at: Date, length: Calendar.Component)? {
        for (format, length) in [("yyyy-MM-dd HH:mm:ss", Calendar.Component.hour), ("yyyy-MM-dd HH:mm", .hour),
                                 ("yyyy-MM-dd", .day)] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = zone
            formatter.dateFormat = format
            if let date = formatter.date(from: text), formatter.string(from: date) == text { return (date, length) }
        }
        return nil
    }
}
