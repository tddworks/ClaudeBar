import Foundation
import Quotas

/// Records into days: each record on the local day its own time falls in,
/// priced, with working sessions split by `sessionGap`. A day is the sum of
/// its lines — one per model, and, when the log names a working directory,
/// one per project (daily-usage design §1, quota-by-project design §3) —
/// and one per hour of the day a record was written in (recap design §3).
enum DayAggregator {
    /// Bumped when how days are summed changes. The log's fingerprint
    /// carries it, so kept days are summed again — a ledger is a cache, not
    /// a record.
    static let summingVersion = 3

    /// One stat per day of `range`, every date present. A day total a
    /// vendor's log answered names its date on the vendor's clock
    /// (`vendorZone`, daily-usage design §9): placed on that date in the
    /// reader's calendar, wherever the Mac sits. Every other record falls on
    /// the local day its own time does.
    /// - Parameter freeOn: the day an unpriced model costs nothing — the day
    ///   that holds now, when the route is local.
    static func days(_ records: [LogRecord], in range: DateRange, calendar: Calendar, sessionGap: Double?,
                     prices: PriceList?, freeOn: Date?, vendorZone: TimeZone? = nil) -> [DailyUsageStat] {
        let placed = records.map { record -> (day: Date, record: LogRecord) in
            guard record.grain == .day, let vendorZone else { return (record.at, record) }
            var vendor = Calendar(identifier: .gregorian)
            vendor.timeZone = vendorZone
            let named = vendor.dateComponents([.year, .month, .day], from: record.at)
            return (calendar.date(from: named) ?? record.at, record)
        }
        let byDay = Dictionary(grouping: placed.filter { range.contains($0.day, calendar: calendar) }) {
            calendar.startOfDay(for: $0.day)
        }
        return range.days(in: calendar).map { day in
            stat(byDay[day]?.map { $0.record } ?? [], on: day, calendar: calendar, sessionGap: sessionGap, prices: prices,
                 servedLocally: day == freeOn)
        }
    }

    static func stat(_ records: [LogRecord], on day: Date, calendar: Calendar, sessionGap: Double?,
                     prices: PriceList?, servedLocally: Bool) -> DailyUsageStat {
        guard !records.isEmpty else { return .empty(for: day) }
        // A day total is the whole of the day (daily-usage design §9): no
        // hour lines beside it, or its tokens would be read twice. Sessions
        // and working time come from requests alone — a count of a vendor's
        // rows would be a count of its models.
        let hasDayTotal = records.contains { $0.grain == .day }
        let allRequests = records.allSatisfy { $0.grain == .request }
        var cost: Decimal = 0
        var savings: Decimal = 0
        var models: [String: Spend] = [:]
        var projects: [String: Spend] = [:]
        var hours: [Int: Spend] = [:]
        for record in records {
            let spent: Decimal?
            if let own = record.cost {
                cost += own
                spent = own
            } else if let prices {
                let priced = prices.cost(of: record, servedLocally: servedLocally)
                cost += priced
                savings += prices.savings(of: record, servedLocally: servedLocally)
                spent = priced
            } else {
                spent = nil
            }
            let spend = Spend(inputTokens: record.input, outputTokens: record.output,
                              cacheCreationTokens: record.cacheWrite, cacheReadTokens: record.cacheRead,
                              totalTokens: record.tokens, cost: spent ?? 0)
            // A record without a declared model is one unnamed line; the
            // day's totals still hold it.
            models[record.model ?? "", default: .none] = models[record.model ?? "", default: .none] + spend
            // …and a named record to its project, named by the working
            // directory's last path component — the one place the naming
            // happens, so a day is never kept with a path. What no project
            // names is the day's remainder, the day's own to work out.
            // …and to the hour of the day it was written in, in the log's
            // own calendar, as the day itself is — a request's or a vendor's
            // hour bucket's, never a day total's.
            if !hasDayTotal {
                let hour = calendar.component(.hour, from: record.at)
                hours[hour, default: .none] = hours[hour, default: .none] + spend
            }
            let project = record.project.map { ProjectUsageLine.name(of: $0) } ?? ""
            if !project.isEmpty {
                projects[project, default: .none] = projects[project, default: .none] + spend
            }
        }
        // Named models in name order; the unnamed line last, so it reads as
        // what remains of the day.
        var lines = models
            .filter { !$0.key.isEmpty }
            .sorted { $0.key < $1.key }
            .map { ModelUsageLine(model: $0.key, spend: $0.value) }
        if let unnamed = models[""] {
            lines.append(ModelUsageLine(model: "", spend: unnamed))
        }
        let (workingTime, sessions): (TimeInterval, Int?) = allRequests ? {
            let (time, count) = sessionsAndTime(records, gap: sessionGap)
            return (time, count)
        }() : (0, nil)
        return DailyUsageStat(
            date: day,
            totalCost: cost,
            totalTokens: records.reduce(0) { $0 + $1.tokens },
            workingTime: workingTime,
            sessionCount: sessions,
            inputTokens: records.reduce(0) { $0 + $1.input },
            outputTokens: records.reduce(0) { $0 + $1.output },
            cacheCreationTokens: records.reduce(0) { $0 + $1.cacheWrite },
            cacheReadTokens: records.reduce(0) { $0 + $1.cacheRead },
            cachedSavings: savings,
            lines: lines,
            // The named projects, in name order; the remainder is the day's.
            projects: projects.sorted { $0.key < $1.key }.map { ProjectUsageLine(project: $0.key, spend: $0.value) },
            hours: hasDayTotal ? .notKept : .known(hours.sorted { $0.key < $1.key }.map { HourUsageLine(hour: $0.key, spend: $0.value) })
        )
    }

    /// Working time from first to last record of each session, a pause longer
    /// than `gap` starting the next. Without a gap each record is a session
    /// and no working time is known.
    private static func sessionsAndTime(_ records: [LogRecord], gap: Double?) -> (TimeInterval, Int) {
        guard let gap else { return (0, records.count) }
        let times = records.map(\.at).sorted()
        var workingTime: TimeInterval = 0
        var sessions = 1
        var start = times[0]
        var last = times[0]
        for time in times.dropFirst() {
            if time.timeIntervalSince(last) > gap {
                workingTime += last.timeIntervalSince(start)
                start = time
                sessions += 1
            }
            last = time
        }
        workingTime += last.timeIntervalSince(start)
        return (workingTime, sessions)
    }
}
