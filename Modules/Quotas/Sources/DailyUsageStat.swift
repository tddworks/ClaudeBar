import Foundation

/// A single day's aggregated usage statistics from Claude Code session logs.
/// Rich domain model with formatting behavior.
///
/// - Note: Interim — today's shape, moved unchanged into the kernel.
///   Final version (docs/architecture/CANONICAL_MODEL.md) — leaves the kernel for `UsageHistory` (§7) with `DailyUsageReport`.
public struct DailyUsageStat: Sendable, Equatable, Codable {
    /// The date this stat represents (day granularity)
    public let date: Date

    /// Total estimated cost in USD (includes input, output, and cache token costs)
    public let totalCost: Decimal

    /// Total non-cache tokens consumed (input + output only)
    public let totalTokens: Int

    /// Total working time in seconds (wall clock across sessions)
    public let workingTime: TimeInterval

    /// Number of sessions in this day — `nil` when the day cannot say: a day
    /// summed from a vendor's buckets knows none, a count of its rows being a
    /// count of its models (daily-usage design §9).
    public let sessionCount: Int?

    /// Raw input tokens (excludes cache)
    public let inputTokens: Int

    /// Raw output tokens
    public let outputTokens: Int

    /// Tokens written to cache (cache_creation_input_tokens)
    public let cacheCreationTokens: Int

    /// Tokens served from cache (cache_read_input_tokens)
    public let cacheReadTokens: Int

    /// Estimated USD saved by cache hits vs full input price
    public let cachedSavings: Decimal

    /// One line per model, ordered by name — the lines a chart stacks. Empty
    /// when the day came from a log that doesn't name models.
    public let lines: [ModelUsageLine]

    /// One line per NAMED project — what the records spent in each working
    /// directory, in name order. The unnamed part is never kept: it is what
    /// remains of the day (`projectSplit`). Empty when the log names no
    /// directory (quota-by-project design §3).
    public let projects: [ProjectUsageLine]

    /// *When* in the day it was spent: the hour lines, or why there are
    /// none — never read, or read and not kept. A day that used nothing
    /// knows its hours, none, whatever it is built with (recap design §3).
    public let hours: DayHours

    public init(
        date: Date,
        totalCost: Decimal,
        totalTokens: Int,
        workingTime: TimeInterval,
        sessionCount: Int? = nil,
        inputTokens: Int = 0,
        outputTokens: Int = 0,
        cacheCreationTokens: Int = 0,
        cacheReadTokens: Int = 0,
        cachedSavings: Decimal = 0,
        lines: [ModelUsageLine] = [],
        projects: [ProjectUsageLine] = [],
        hours: DayHours = .notRead
    ) {
        self.date = date
        self.totalCost = totalCost
        self.totalTokens = totalTokens
        self.workingTime = workingTime
        self.sessionCount = sessionCount
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheCreationTokens = cacheCreationTokens
        self.cacheReadTokens = cacheReadTokens
        self.cachedSavings = cachedSavings
        self.lines = lines
        self.projects = projects.filter { !$0.project.isEmpty }
        self.hours = Self.settled(hours, idle: totalTokens == 0 && totalCost == 0 && workingTime == 0)
    }

    /// A day that used nothing knows its hours: none. Any other day's are as
    /// it was told.
    private static func settled(_ hours: DayHours, idle: Bool) -> DayHours {
        idle ? .known([]) : hours
    }

    private enum CodingKeys: String, CodingKey {
        case date, totalCost, totalTokens, workingTime, sessionCount
        case inputTokens, outputTokens, cacheCreationTokens, cacheReadTokens, cachedSavings, lines, projects, hours
    }

    /// Days kept before lines existed decode without them.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.decode(Date.self, forKey: .date)
        totalCost = try container.decode(Decimal.self, forKey: .totalCost)
        totalTokens = try container.decode(Int.self, forKey: .totalTokens)
        workingTime = try container.decode(TimeInterval.self, forKey: .workingTime)
        // A day kept before sessions could be unknown wrote a count: known.
        sessionCount = try container.decodeIfPresent(Int.self, forKey: .sessionCount)
        inputTokens = try container.decodeIfPresent(Int.self, forKey: .inputTokens) ?? 0
        outputTokens = try container.decodeIfPresent(Int.self, forKey: .outputTokens) ?? 0
        cacheCreationTokens = try container.decodeIfPresent(Int.self, forKey: .cacheCreationTokens) ?? 0
        cacheReadTokens = try container.decodeIfPresent(Int.self, forKey: .cacheReadTokens) ?? 0
        cachedSavings = try container.decodeIfPresent(Decimal.self, forKey: .cachedSavings) ?? 0
        lines = try container.decodeIfPresent([ModelUsageLine].self, forKey: .lines) ?? []
        projects = (try container.decodeIfPresent([ProjectUsageLine].self, forKey: .projects) ?? [])
            .filter { !$0.project.isEmpty }
        // A day kept before hours were has no key: never read.
        hours = Self.settled(try container.decodeIfPresent(DayHours.self, forKey: .hours) ?? .notRead,
                             idle: totalTokens == 0 && totalCost == 0 && workingTime == 0)
    }

    /// Written as it is read; a day with no project lines writes none, and
    /// one never split by hour writes no hours, so a day kept before either
    /// split is written back byte for byte.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(date, forKey: .date)
        try container.encode(totalCost, forKey: .totalCost)
        try container.encode(totalTokens, forKey: .totalTokens)
        try container.encode(workingTime, forKey: .workingTime)
        // An unknown session count writes no key, so a day kept before it was
        // known and one that knows none read back as they were kept.
        try container.encodeIfPresent(sessionCount, forKey: .sessionCount)
        try container.encode(inputTokens, forKey: .inputTokens)
        try container.encode(outputTokens, forKey: .outputTokens)
        try container.encode(cacheCreationTokens, forKey: .cacheCreationTokens)
        try container.encode(cacheReadTokens, forKey: .cacheReadTokens)
        try container.encode(cachedSavings, forKey: .cachedSavings)
        try container.encode(lines, forKey: .lines)
        if !projects.isEmpty { try container.encode(projects, forKey: .projects) }
        switch hours {
        case .notRead: break
        case .known(let lines) where lines.isEmpty: break
        case .notKept, .known: try container.encode(hours, forKey: .hours)
        }
    }

    /// Whether the day can say when it was spent.
    public var knowsHours: Bool { hours.lines != nil }

    /// Whether the day's hours are still to read from the logs: it was
    /// summed before hours were kept and hasn't been asked since. The one
    /// place that says so.
    public var needsHoursRead: Bool { hours == .notRead }

    /// The same day with `hours` as its hour lines — every other figure as
    /// it was.
    public func with(hours: DayHours) -> DailyUsageStat {
        DailyUsageStat(date: date, totalCost: totalCost, totalTokens: totalTokens, workingTime: workingTime,
                       sessionCount: sessionCount, inputTokens: inputTokens, outputTokens: outputTokens,
                       cacheCreationTokens: cacheCreationTokens, cacheReadTokens: cacheReadTokens,
                       cachedSavings: cachedSavings, lines: lines, projects: projects, hours: hours)
    }

    /// The same day dated `date` — every figure as it was.
    public func with(date: Date) -> DailyUsageStat {
        DailyUsageStat(date: date, totalCost: totalCost, totalTokens: totalTokens, workingTime: workingTime,
                       sessionCount: sessionCount, inputTokens: inputTokens, outputTokens: outputTokens,
                       cacheCreationTokens: cacheCreationTokens, cacheReadTokens: cacheReadTokens,
                       cachedSavings: cachedSavings, lines: lines, projects: projects, hours: hours)
    }

    /// What the whole day spent — its tokens by kind and its cost.
    public var spend: Spend {
        Spend(inputTokens: inputTokens, outputTokens: outputTokens, cacheCreationTokens: cacheCreationTokens,
              cacheReadTokens: cacheReadTokens, totalTokens: totalTokens, cost: totalCost)
    }

    /// The day split by project: its named lines and, when they leave some
    /// of the day, the remainder — the unnamed part, the day less its named
    /// lines — so the parts add up to the day. A day that names no project
    /// is all remainder; a day with nothing spent has no parts. The day alone
    /// works the remainder out, so a sum of days with and without names
    /// keeps it, and a mix only sums (quota-by-project design §3).
    public var projectSplit: [ProjectUsageLine] {
        let remainder = spend - projects.reduce(Spend.none) { $0 + $1.spend }
        return remainder == .none ? projects : projects + [ProjectUsageLine(project: "", spend: remainder)]
    }

    /// Two days of one date as one: every count, the cost, the time and the
    /// savings added, and each model's and each named project's lines added
    /// into one line, in name order — so several logins' days read as one
    /// never drop a field, and what a day without a split spent stays in the
    /// sum's remainder. Each hour's lines add into one too.
    public static func + (lhs: DailyUsageStat, rhs: DailyUsageStat) -> DailyUsageStat {
        precondition(lhs.date == rhs.date, "only days of one date add up")
        return DailyUsageStat(
            date: lhs.date,
            totalCost: lhs.totalCost + rhs.totalCost,
            totalTokens: lhs.totalTokens + rhs.totalTokens,
            workingTime: lhs.workingTime + rhs.workingTime,
            sessionCount: lhs.sessionCount.flatMap { left in rhs.sessionCount.map { left + $0 } },
            inputTokens: lhs.inputTokens + rhs.inputTokens,
            outputTokens: lhs.outputTokens + rhs.outputTokens,
            cacheCreationTokens: lhs.cacheCreationTokens + rhs.cacheCreationTokens,
            cacheReadTokens: lhs.cacheReadTokens + rhs.cacheReadTokens,
            cachedSavings: lhs.cachedSavings + rhs.cachedSavings,
            lines: ModelUsageLine.summed(lhs.lines + rhs.lines),
            projects: ProjectUsageLine.summed(lhs.projects + rhs.projects),
            hours: lhs.hours + rhs.hours
        )
    }

    // MARK: - Formatting

    /// Formatted cost string (e.g., "$14.26")
    public var formattedCost: String {
        MoneyFormat.string(totalCost)
    }

    /// Formatted token count (e.g., "19.5M", "1.2K", "500")
    public var formattedTokens: String {
        if totalTokens >= 1_000_000 {
            let millions = Double(totalTokens) / 1_000_000.0
            return String(format: "%.1fM", millions)
        } else if totalTokens >= 1_000 {
            let thousands = Double(totalTokens) / 1_000.0
            return String(format: "%.1fK", thousands)
        }
        return "\(totalTokens)"
    }

    /// Formatted working time (e.g., "22h 16m", "5m 30s")
    public var formattedWorkingTime: String {
        let hours = Int(workingTime) / 3600
        let minutes = Int(workingTime) / 60 % 60

        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            let seconds = Int(workingTime) % 60
            return "\(minutes)m \(seconds)s"
        }
    }

    /// Formatted date (e.g., "Mar 11")
    public var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }

    /// Whether this day has any usage
    public var isEmpty: Bool {
        totalTokens == 0 && totalCost == 0 && workingTime == 0
    }

    /// An empty stat for a given date
    public static func empty(for date: Date) -> DailyUsageStat {
        DailyUsageStat(date: date, totalCost: 0, totalTokens: 0, workingTime: 0, sessionCount: 0)
    }

    // MARK: - Cache

    /// All tokens including cache: `totalTokens` (input + output, or the
    /// log's own total when it keeps only that) + cache_creation + cache_read.
    public var totalTokensWithCache: Int {
        totalTokens + cacheCreationTokens + cacheReadTokens
    }

    /// Total cache tokens (creation + read)
    public var totalCacheTokens: Int {
        cacheCreationTokens + cacheReadTokens
    }

    /// Cache hit rate: portion of input that was served from cache.
    /// Formula: cache_read / (cache_read + cache_write + input); a cache
    /// write is a miss. Returns 0 when the denominator is zero.
    public var cacheHitRate: Double { spend.cacheHitRate }

    /// Formatted cache hit rate (e.g., "92.4%")
    public var formattedHitRate: String {
        String(format: "%.1f%%", cacheHitRate * 100)
    }

    /// Formatted cached savings (e.g., "$412.30")
    public var formattedSavings: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.locale = Locale(identifier: "en_US")
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: cachedSavings as NSDecimalNumber) ?? "$\(cachedSavings)"
    }

    /// Formatted cache token count (e.g., "37.0M")
    public var formattedCacheTokens: String {
        let total = totalCacheTokens
        if total >= 1_000_000 {
            return String(format: "%.1fM", Double(total) / 1_000_000.0)
        } else if total >= 1_000 {
            return String(format: "%.1fK", Double(total) / 1_000.0)
        }
        return "\(total)"
    }

    /// Formatted total tokens including cache (e.g., "38.0M")
    public var formattedTotalTokensWithCache: String {
        let total = totalTokensWithCache
        if total >= 1_000_000 {
            return String(format: "%.1fM", Double(total) / 1_000_000.0)
        } else if total >= 1_000 {
            return String(format: "%.1fK", Double(total) / 1_000.0)
        }
        return "\(total)"
    }
}
