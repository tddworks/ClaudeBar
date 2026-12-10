import DataSources
import Foundation
import Observation
import Quotas

/// *TODAY'S USAGE* — what one login used, day by day, read from its tool's
/// own logs on this Mac. Not a meter: nothing is left or judged, and the
/// monitor never refreshes it; it is read when the popover opens. The login
/// owns it, as `account.usageHistory` (CANONICAL §2.1); how the days are
/// extracted is its provider's `usageHistory`, run as a `UsageLog`.
@MainActor
@Observable
public final class UsageHistory {
    /// Today's and yesterday's usage, once read and when either holds any.
    public private(set) var report: DailyUsageReport?
    /// *DAILY USAGE — LAST 30 DAYS*: the thirty days ending today, oldest
    /// first, once read and when any of them holds usage.
    public private(set) var lastThirtyDays: Quotas.Days?
    /// *HOURLY USAGE — LAST 24 HOURS*: the clock hours ending with the one
    /// that holds now, read from the same days as the thirty — `nil` while
    /// they are (daily-usage design §7).
    public private(set) var lastTwentyFourHours: RecentHours?
    /// *USAGE INSIGHTS*: the last year ending today, oldest first, once read
    /// and when any of them holds usage — the heatmap's range and the mix's.
    /// `nil` until `readYear()`, which only a shown year section asks for.
    public private(set) var lastYear: Quotas.Days?
    /// Why the last read failed, when it did — the step (*Couldn't read your
    /// key · Couldn't connect · Couldn't find the numbers*) and its detail.
    /// `nil` when the last read succeeded: `read()` and `readYear()` start
    /// each refresh clean and publish nothing from one that failed anywhere
    /// (daily-usage design §9).
    public private(set) var lastError: DataSourceError?

    /// Whether a day's cost means anything; without it only tokens do.
    public var knowsCost: Bool { log.knowsCost }

    /// Whether this history counts an account instead of a tool's requests —
    /// a log a vendor's API answers (daily-usage design §9). Shown, never
    /// summed across logins: whoever adds days across logins reads this.
    public var countsAnAccount: Bool { log.countsAnAccount }

    /// Whether cost is worth a card: the last thirty days hold one
    /// (`Days.hasCost`), so an idle day or two keeps a priced login's Cost
    /// card, and a log that prices everything at zero never shows `$0.00`.
    public var hasCost: Bool { lastThirtyDays?.hasCost ?? false }

    /// The app this history counts, when it isn't the login's own tool —
    /// another app on this Mac that uses the same plan.
    public let label: String?
    /// Other apps on this Mac that use the same plan, each its own history:
    /// shown under its own name, never added to this one's days.
    public let otherApps: [UsageHistory]
    /// The other apps used today or yesterday — the ones with a card.
    public var usedOtherApps: [UsageHistory] { otherApps.filter { $0.report != nil } }
    /// Whether there is anything to show — this login's days or another app's.
    public var hasUsage: Bool { report != nil || !usedOtherApps.isEmpty }

    private let log: UsageLog
    private let ledger: DayLedger?

    /// - Parameter ledger: where closed days are kept; without one every
    ///   read goes to the logs.
    public init(log: UsageLog, ledger: DayLedger? = nil, label: String? = nil, otherApps: [UsageHistory] = []) {
        self.log = log
        self.ledger = ledger
        self.label = label
        self.otherApps = otherApps
    }

    /// A login's history as its definition says, with one history per other
    /// app — each its own log and, under `ledger("<login>/<label>")`, its own
    /// kept days.
    public convenience init(_ definition: UsageLog.Definition, login: String,
                            log makeLog: (UsageLog.Definition) -> UsageLog,
                            ledger: (String) -> DayLedger? = { _ in nil }) {
        self.init(log: makeLog(definition), ledger: ledger(login), otherApps: (definition.otherApps ?? []).map { app in
            UsageHistory(log: makeLog(app.definition), ledger: ledger("\(login)/\(app.label)"), label: app.label)
        })
    }

    /// One range of dates, every date present. Closed days come from the
    /// ledger; the logs are read only from the first day the ledger doesn't
    /// hold — or holds from before days were split by hour, whose hours are
    /// still to read (`needsHoursRead`). Every day from there on is read
    /// again, and none of them is replaced by a read that says less
    /// (`settled`).
    ///
    /// A read that fails — a vendor's log can — keeps nothing of itself: the
    /// days the ledger held before stand, the rest are empty, and `lastError`
    /// says why. Nothing is kept from it, so the next read asks again.
    public func days(in range: DateRange) async -> Quotas.Days {
        let knowsCost = log.knowsCost
        guard let ledger else {
            do {
                let days = Quotas.Days(try await log.days(in: range), knowsCost: knowsCost)
                lastError = nil
                return days
            } catch let error as DataSourceError {
                lastError = error
                return Quotas.Days([], knowsCost: knowsCost)
            } catch {
                lastError = DataSourceError(.mapping, .executionFailed(error.localizedDescription))
                return Quotas.Days([], knowsCost: knowsCost)
            }
        }
        let calendar = log.calendar
        let now = log.currentTime
        let kept = ledger.days(readAs: log.fingerprint, in: calendar)
        let dates = range.days(in: calendar)
        guard let firstMissing = dates.first(where: { day in
            guard DayLedger.isClosed(day, at: now, calendar: calendar),
                  let held = kept[DayLedger.name(of: day, calendar: calendar)] else { return true }
            return held.needsHoursRead
        }) else {
            return Quotas.Days(dates.compactMap { kept[DayLedger.name(of: $0, calendar: calendar)] }, knowsCost: knowsCost)
        }

        let read: [DailyUsageStat]
        do {
            read = try await log.days(in: DateRange(first: firstMissing, last: range.last, calendar: calendar)).map { day in
                Self.settled(day, over: kept[DayLedger.name(of: day.date, calendar: calendar)])
            }
            lastError = nil
        } catch let error as DataSourceError {
            lastError = error
            let before = dates.prefix { $0 < firstMissing }.compactMap { kept[DayLedger.name(of: $0, calendar: calendar)] }
            return Quotas.Days(before, knowsCost: knowsCost)
        } catch {
            lastError = DataSourceError(.mapping, .executionFailed(error.localizedDescription))
            let before = dates.prefix { $0 < firstMissing }.compactMap { kept[DayLedger.name(of: $0, calendar: calendar)] }
            return Quotas.Days(before, knowsCost: knowsCost)
        }
        var closed: [String: DailyUsageStat] = [:]
        for day in read where DayLedger.isClosed(day.date, at: now, calendar: calendar) {
            closed[DayLedger.name(of: day.date, calendar: calendar)] = day
        }
        ledger.keep(closed, readAs: log.fingerprint)

        let before = dates.prefix { $0 < firstMissing }.compactMap { kept[DayLedger.name(of: $0, calendar: calendar)] }
        return Quotas.Days(before + read, knowsCost: knowsCost)
    }

    /// A day read again over the one the ledger holds — whatever the kept
    /// day knows of its hours. The logs' answer stands when it holds at
    /// least what was kept; when a tool has since cleared its logs and they
    /// say less, the kept day stays, so a kept day is never lost to a
    /// re-read. A kept day whose hours were still to read is then marked as
    /// not kept, and never asked of the logs again.
    static func settled(_ read: DailyUsageStat, over kept: DailyUsageStat?) -> DailyUsageStat {
        guard let kept, !kept.isEmpty,
              read.isEmpty || read.totalTokens < kept.totalTokens || read.totalCost < kept.totalCost else { return read }
        return kept.needsHoursRead ? kept.with(hours: .notKept) : kept
    }

    /// Reads the logs again: today against yesterday first, for the cards,
    /// then the last thirty days, for the chart and whether cost is worth a
    /// card. The year is its own read (`readYear`), so a long history never
    /// holds these back. Closed days come from the ledger; a range with
    /// nothing in it is kept as none.
    public func read() async {
        for app in otherApps { await app.read() }
        let days = await days(in: .last(2, endingOn: log.currentTime, calendar: log.calendar))
        guard lastError == nil, days.stats.count == 2 else { return }
        let report = DailyUsageReport(today: days.stats[1], previous: days.stats[0])

        let month = await self.days(in: .last(30, endingOn: log.currentTime, calendar: log.calendar))
        // A read that failed anywhere publishes nothing: the cards, the chart
        // and the hours stay as they were last read (daily-usage design §9).
        guard lastError == nil else { return }
        self.report = report.today.isEmpty && report.previous.isEmpty ? nil : report
        lastThirtyDays = month.stats.allSatisfy(\.isEmpty) ? nil : month
        lastTwentyFourHours = lastThirtyDays.map { RecentHours(of: $0, endingAt: log.currentTime, calendar: log.calendar) }
    }

    /// Reads the last year, for the insights — asked for only while the
    /// *Last year* or *Model mix* section is shown, since a first read of a
    /// long history goes through every log of the year.
    public func readYear() async {
        let year = await days(in: .last(365, endingOn: log.currentTime, calendar: log.calendar))
        guard lastError == nil else { return }
        lastYear = year.stats.allSatisfy(\.isEmpty) ? nil : year
    }
}
