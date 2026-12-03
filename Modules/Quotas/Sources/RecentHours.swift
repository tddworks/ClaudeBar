import Foundation

/// *WHICH HOURS SPENT IT* — the last twenty-four clock hours, the last one
/// holding now, each read from its own day's hour lines in the log's
/// calendar; and the quota window running on them. Built from `Days`, so it
/// reads no log of its own (daily-usage design §7).
public struct RecentHours: Sendable, Equatable {
    /// One clock hour: when it starts and ends, and what it spent — nil
    /// when its day doesn't know its hours (never read, or not kept).
    public struct Hour: Sendable, Equatable {
        public let start: Date
        public let end: Date
        public let spend: Spend?

        /// Whether what the hour spent is known.
        public var isKnown: Bool { spend != nil }

        /// Whether any of the hour falls in `window`.
        public func overlaps(_ window: DateInterval) -> Bool {
            start < window.end && end > window.start
        }
    }

    /// How many clock hours a range of recent hours spans.
    public static let span = 24

    /// The hours, oldest first. On the autumn change the hour that comes
    /// twice is one hour, so the range holds one fewer.
    public let hours: [Hour]
    /// The moment the hours end at.
    public let now: Date

    /// The last `span` clock hours of `range`, ending with the one that holds `now`.
    public init(of range: Days, endingAt now: Date, calendar: Calendar) {
        self.now = now
        var byDay: [Date: DailyUsageStat] = [:]
        for day in range.stats { byDay[calendar.startOfDay(for: day.date)] = day }

        let last = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        let starts = (0..<Self.span).reversed().map { last.addingTimeInterval(-Double($0) * 3600) }
        // A clock hour is its day and its hour of the day, as a day keeps it;
        // the autumn hour that comes twice is the first one, until the next.
        var seen: Set<[Int]> = []
        var kept: [(start: Date, day: Date, hour: Int)] = []
        for start in starts {
            let day = calendar.startOfDay(for: start)
            let hour = calendar.component(.hour, from: start)
            guard seen.insert([Int(day.timeIntervalSince1970), hour]).inserted else { continue }
            kept.append((start, day, hour))
        }
        hours = kept.enumerated().map { index, slot in
            // The last hour runs to the end of the clock hour that holds now,
            // through the second pass of an hour that comes twice.
            let end = index + 1 < kept.count ? kept[index + 1].start : last.addingTimeInterval(3600)
            let spend: Spend? = byDay[slot.day]?.hours.lines.map { lines in
                lines.filter { $0.hour == slot.hour }.reduce(.none) { $0 + $1.spend }
            }
            return Hour(start: slot.start, end: end, spend: spend)
        }
    }

    /// An hour's value in `unit` — nil when it isn't known.
    public func value(of hour: Hour, in unit: Days.Unit) -> Double? {
        hour.spend?.value(in: unit)
    }

    /// The first hour's start to the last hour's end.
    public var interval: DateInterval {
        DateInterval(start: hours.first?.start ?? now, end: hours.last?.end ?? now)
    }

    /// The hour holding `moment` — nil outside the hours.
    public func hour(at moment: Date) -> Hour? {
        hours.first { $0.start <= moment && moment < $0.end }
    }

    /// What the known hours spent — nil when no hour is known. With
    /// `hasUnknownHours` it is part of the hours, never all of them.
    public var spend: Spend? {
        let known = hours.compactMap(\.spend)
        return known.isEmpty ? nil : known.reduce(.none, +)
    }

    /// The known hours' total in `unit` — nil when no hour is known.
    public func total(in unit: Days.Unit) -> Double? {
        spend?.value(in: unit)
    }

    /// An hour's cache hit rate — nil when it isn't known or asked nothing
    /// (daily-usage design §8).
    public func cacheHitRate(of hour: Hour) -> Double? {
        hour.spend?.cacheHitRateIfAsked
    }

    /// The known hours' cache hit rate, from their summed tokens — never an
    /// average of the hours' rates.
    public var cacheHitRate: Double? {
        spend?.cacheHitRateIfAsked
    }

    /// Whether no known hour held anything.
    public var isEmpty: Bool {
        hours.allSatisfy { hour in Days.Unit.allCases.allSatisfy { (value(of: hour, in: $0) ?? 0) == 0 } }
    }


    /// Whether any hour's spend isn't known.
    public var hasUnknownHours: Bool { hours.contains { !$0.isKnown } }

    /// The window running on these hours: the shortest of `quotas`'
    /// windows running now (`Window.running(at:)`) no longer than the hours
    /// span. Nil when no quota has one.
    public func window(of quotas: [UsageQuota]) -> DateInterval? {
        let span = TimeInterval(Self.span) * 3600
        return quotas
            .compactMap { $0.window?.running(at: now) }
            .filter { $0.duration <= span }
            .min { $0.duration < $1.duration }
    }
}
