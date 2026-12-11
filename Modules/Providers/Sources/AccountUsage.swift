import DataSources
import Foundation
import Observation
import Quotas

/// *ACCOUNT USAGE* — what the whole account used, day by day, as its vendor
/// reports it: every device, not just this Mac (account-usage design). The
/// same question as `usageHistory`, another scope: shown beside it, never
/// added to it. The login owns it, as `account.accountUsage`; it is read
/// with the page, and nothing is kept — the vendor keeps the history.
@MainActor
@Observable
public final class AccountUsage {
    /// Whether the last read stands: never read, read, or failed — the step
    /// that failed, and when what is still shown was read.
    public enum Sync: Sendable, Equatable {
        case notRead
        case read(at: Date)
        case failed(DataSourceError, lastRead: Date?)
    }

    /// Today against yesterday, from the vendor's hours.
    public private(set) var report: DailyUsageReport?
    /// *Daily usage — last 30 days*, on the vendor's days.
    public private(set) var lastThirtyDays: Quotas.Days?
    /// *Hourly usage — last 24 hours*.
    public private(set) var lastTwentyFourHours: RecentHours?
    public private(set) var sync: Sync = .notRead
    /// The vendor's calendar — its days, labelled with its zone. `nil` until read.
    public private(set) var calendar: Calendar?

    /// Whether cost is worth a card: the vendor stated one.
    public var hasCost: Bool { lastThirtyDays?.hasCost ?? false }

    /// The series as this login's settings fill it now: the data source to
    /// ask and the vendor's clock — `nil` on a platform that names no clock.
    struct Series {
        let source: DataSource
        let zone: TimeZone
    }

    /// How long a read stands: a page opened again within it draws what was read.
    static let fresh: TimeInterval = 60

    private let ask: @MainActor () -> Series?
    private let now: () -> Date
    /// The person's calendar: a vendor's day is drawn on the date it names.
    private let personal: Calendar
    /// When the vendor was last asked, whatever it answered — at most once a minute.
    private var lastAsked: Date?
    /// The read under way: a page that opens while it runs waits for it
    /// rather than asking the vendor again.
    private var reading: Task<Void, Never>?

    init(ask: @escaping @MainActor () -> Series?, now: @escaping () -> Date = Date.init,
         personal: Calendar = .current) {
        self.ask = ask
        self.now = now
        self.personal = personal
    }

    func series() -> Series? { ask() }

    /// Two asks — the last thirty days and the last two — at most once a
    /// minute, whether the last one was answered or not. A read that fails
    /// publishes nothing: what was last read stays, and `sync` names the
    /// step. It is never filled with this Mac's numbers. A platform that
    /// names no clock has nothing to read, and nothing of another platform's
    /// stays on screen.
    public func read() async {
        if let reading { return await reading.value }
        let task = Task { await readFromTheVendor() }
        reading = task
        await task.value
        reading = nil
    }

    private func readFromTheVendor() async {
        let now = now()
        if let lastAsked, now.timeIntervalSince(lastAsked) < Self.fresh { return }
        guard let series = ask() else {
            forget()
            return
        }
        lastAsked = now
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = series.zone
        let month = DateRange.last(30, endingOn: now, calendar: calendar)
        let twoDays = DateRange.last(2, endingOn: now, calendar: calendar)
        do {
            let daily = try await series.source.series(from: month.first, to: now, zone: series.zone)
            let hourly = try await series.source.series(from: twoDays.first, to: now, zone: series.zone)
            let days = Quotas.Days(periods: hourly, in: twoDays, calendar: calendar)
            let thirty = Quotas.Days(periods: daily, in: month, calendar: calendar)
            let shown = onPersonsDates(days, from: calendar)
            let report = DailyUsageReport(today: shown.stats[1], previous: shown.stats[0])
            self.report = report.today.isEmpty && report.previous.isEmpty ? nil : report
            lastThirtyDays = thirty.isEmpty ? nil : onPersonsDates(thirty, from: calendar)
            lastTwentyFourHours = RecentHours(of: days, endingAt: now, calendar: calendar)
            self.calendar = calendar
            sync = .read(at: now)
        } catch {
            let failure = (error as? DataSourceError) ?? DataSourceError(.fetch, .executionFailed(error.localizedDescription))
            sync = .failed(failure, lastRead: lastRead)
        }
    }

    /// The vendor's days on the dates they name, on the person's calendar —
    /// so a chart drawn in the person's zone puts each on its own date.
    private func onPersonsDates(_ days: Quotas.Days, from vendor: Calendar) -> Quotas.Days {
        Quotas.Days(days.stats.map { day in
            personal.date(from: vendor.dateComponents([.year, .month, .day], from: day.date)).map { day.with(date: $0) } ?? day
        }, knowsCost: days.knowsCost)
    }

    /// Nothing to read: what an earlier platform answered is not this one's.
    private func forget() {
        report = nil
        lastThirtyDays = nil
        lastTwentyFourHours = nil
        calendar = nil
        lastAsked = nil
        sync = .notRead
    }

    private var lastRead: Date? {
        switch sync {
        case .notRead: nil
        case .read(let at): at
        case .failed(_, let lastRead): lastRead
        }
    }
}

extension AccountUsage {
    /// `accountUsage` in a definition: the vendor's clock, and the data
    /// source that answers the series — its key `same` as one of the
    /// provider's own data sources, and never a `fallback`, so the account's
    /// number is never quietly replaced by one of another scope.
    public struct Definition: Sendable, Equatable, Codable, DefinitionTemplate {
        /// The vendor's clock, as an IANA identifier; a setting fills it.
        public let zone: String
        /// The kind of the provider's data source whose key the series reads with.
        public let sameKeyAs: String?
        public let dataSource: DataSourceDefinition

        public init(zone: String, sameKeyAs: String?, dataSource: DataSourceDefinition) {
            self.zone = zone
            self.sameKeyAs = sameKeyAs
            self.dataSource = dataSource
        }

        private enum CodingKeys: String, CodingKey { case zone, dataSource }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            zone = try container.decode(String.self, forKey: .zone)
            var source = try container.decode(JSONValue.self, forKey: .dataSource)
            sameKeyAs = source.takeSameKey()
            dataSource = try JSONDecoder().decode(DataSourceDefinition.self, from: JSONEncoder().encode(source))
            guard dataSource.fallback == nil, dataSource.fallbackOn.isEmpty else {
                throw DecodingError.dataCorruptedError(forKey: .dataSource, in: container,
                    debugDescription: "An account's series never falls back: its number is never replaced by another scope's.")
            }
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(zone, forKey: .zone)
            var source = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(dataSource))
            if let sameKeyAs, case .object(var fields) = source {
                fields["credential"] = .object(["same": .string(sameKeyAs)])
                source = .object(fields)
            }
            try container.encode(source, forKey: .dataSource)
        }
    }
}

private extension JSONValue {
    /// `"credential": { "same": "<kind>" }` taken out, and its kind answered.
    mutating func takeSameKey() -> String? {
        guard case .object(var fields) = self, case .object(let credential)? = fields["credential"],
              case .string(let kind)? = credential["same"] else { return nil }
        fields["credential"] = nil
        self = .object(fields)
        return kind
    }
}
