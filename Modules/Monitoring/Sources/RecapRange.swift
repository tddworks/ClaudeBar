import Foundation
import Quotas

/// The recap's ranges: this period or the last one, of a week or a month —
/// each read against the period before it. The span is `RecapPeriod`'s; the
/// words are the App's.
public enum RecapRange: CaseIterable, Hashable, Sendable {
    /// The period that holds today.
    case this(RecapPeriod)
    /// The period before the one that holds today.
    case last(RecapPeriod)

    /// Every range the recap offers, a period's two together: this week, last
    /// week, this month, last month.
    public static let allCases: [RecapRange] = RecapPeriod.allCases.flatMap { [.this($0), .last($0)] }

    /// The span it adds up.
    public var period: RecapPeriod {
        switch self {
        case .this(let period), .last(let period): period
        }
    }

    /// The range it names: the period that holds `now`, or the one before it.
    public func range(containing now: Date, calendar: Calendar) -> DateRange {
        switch self {
        case .this(let period): period.range(containing: now, calendar: calendar)
        case .last(let period): period.before(period.range(containing: now, calendar: calendar), calendar: calendar)
        }
    }

    /// Whether it holds today and is still running: this week, this month.
    public var isOpen: Bool {
        switch self {
        case .this: true
        case .last: false
        }
    }

    /// The range it is read against. A closed range is read against the whole
    /// period before it; an open one against **the same point before** — the
    /// period before, cut to as many days as this one has run through `now`,
    /// never past that period's own end — so a Monday is never read against
    /// a whole week (recap design §1a).
    public func rangeBefore(containing now: Date, calendar: Calendar) -> DateRange {
        let range = range(containing: now, calendar: calendar)
        let whole = period.before(range, calendar: calendar)
        guard isOpen else { return whole }
        let run = calendar.dateComponents([.day], from: range.first, to: calendar.startOfDay(for: now)).day ?? 0
        guard let last = calendar.date(byAdding: .day, value: max(run, 0), to: whole.first) else { return whole }
        return DateRange(first: whole.first, last: min(last, whole.last), calendar: calendar)
    }
}
