import Diagnostics
import Foundation

/// The one reader of a vendor's usage series (daily-usage design §9): it
/// plans its requests from `since` to now — whole days in windows of at most
/// `days`, oldest first, and one hours request from the later of `since` and
/// the start of yesterday — reads each with the data source's own credential
/// and the same HTTP worker a quota fetch uses, and lets the log's script
/// read every answer. A read that fails throws: a failed read is not an
/// empty day.
///
/// Overlapping reads queue on the actor, as a file reader's do, and answer
/// from one request made again when a minute has passed.
actor HTTPLogReader {
    /// How long an answer stands in: reads that overlap within a minute share
    /// one request, so a popover's cards, chart and recap ask it once.
    static let minute: TimeInterval = 60
    static let timeout: TimeInterval = 15

    private let call: UsageLog.HTTPCall
    private let script: LogScript
    /// The data source's own credential lookup — the key this series reads
    /// with, resolved as the same login resolves it for its quota.
    private let credentials: (any CredentialFinding)?
    private let network: any NetworkClient
    /// The person's zone, for `{{system.*}}` in the request, as a quota
    /// fetch's is.
    private let systemZone: any TimeZoneSource
    /// The person's calendar: which of its days are open is judged here, the
    /// text sent on the vendor's clock.
    private let calendar: Calendar
    /// The vendor's clock, as the login's settings filled it. `nil` when the
    /// platform names none: a platform without a probed clock has no remote
    /// log, and this one reads empty (daily-usage design §9).
    private let vendorZone: TimeZone?
    private let now: @Sendable () -> Date
    private var cache: [Date: (records: [LogRecord], at: Date)] = [:]

    init(call: UsageLog.HTTPCall, script: LogScript, credentials: (any CredentialFinding)?, network: any NetworkClient,
         systemZone: any TimeZoneSource, calendar: Calendar, vendorZone: TimeZone?, now: @escaping @Sendable () -> Date) {
        self.call = call
        self.script = script
        self.credentials = credentials
        self.network = network
        self.systemZone = systemZone
        self.calendar = calendar
        self.vendorZone = vendorZone
        self.now = now
    }

    /// Every record the series holds from `since` on — the hours of the open
    /// days, and whole days in windows to the hour window's start, oldest
    /// first. A vendor names no range: what is asked for is cut above.
    func records(since: Date) async throws -> [LogRecord] {
        guard let vendorZone else {
            AppLog.probes.debug("Usage history: no clock on this platform — the log reads empty")
            return []
        }
        let now = now()
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        // Hours while a day is open: one request, from the later of `since`
        // and the start of yesterday, never longer than this vendor still
        // answers hours for.
        let hours = max(1, call.hours ?? 8)
        let hoursStart = max(since, yesterday, now.addingTimeInterval(-Double(hours) * 86_400))
        var windows: [(start: Date, end: Date)] = []
        if now > hoursStart { windows.append((hoursStart, now)) }
        // Whole days once closed: windows of at most `days`, oldest first,
        // covering `since` up to the hour window's start.
        let span = max(1, call.days ?? 32)
        var cursor = calendar.startOfDay(for: since)
        while cursor < hoursStart {
            let end = min(calendar.date(byAdding: .day, value: span, to: cursor) ?? hoursStart, hoursStart)
            guard end > cursor else { break }
            windows.append((cursor, end))
            cursor = end
        }
        var records: [LogRecord] = []
        for window in windows.sorted(by: { $0.start < $1.start }) {
            records += try await read(window, zone: vendorZone)
        }
        return records
    }

    // MARK: - Private

    /// One window, from the cache when a minute hasn't passed, else asked.
    private func read(_ window: (start: Date, end: Date), zone: TimeZone) async throws -> [LogRecord] {
        let asked = now()
        if let cached = cache[window.start], asked.timeIntervalSince(cached.at) < Self.minute {
            return cached.records
        }
        cache = cache.filter { asked.timeIntervalSince($0.value.at) < Self.minute }
        let credential = try findCredential()
        let answer: Response
        do {
            answer = try await HTTPFetcher(request: request(window, zone: zone), network: network, zone: systemZone, now: now)
                .fetch(with: credential)
        } catch {
            throw DataSourceError.wrap(error, as: .fetch)
        }
        let records: [LogRecord]
        do {
            records = try script.records(from: answer, zone: zone)
        } catch {
            throw DataSourceError.wrap(error, as: .mapping)
        }
        cache[window.start] = (records, asked)
        AppLog.probes.info("Usage history: asked for \(Self.text(window.start, zone)) … \(Self.text(window.end, zone)), \(records.count) records")
        return records
    }

    /// The key the `with` data source finds, or a lookup failure: no key is
    /// *Couldn't read your key*, not an empty series.
    private func findCredential() throws -> Credential {
        guard let credentials else { throw DataSourceError(.lookup, .authenticationRequired) }
        let found: FoundCredential?
        do {
            found = try credentials.find()
        } catch {
            throw DataSourceError.wrap(error, as: .lookup)
        }
        guard let credential = found?.credential else { throw DataSourceError(.lookup, .authenticationRequired) }
        return credential
    }

    /// The call as one request: `{{since}}` and `{{until}}` filled with the
    /// window on the vendor's clock, its query items sorted and encoded.
    /// `{{token}}` and `{{baseURL#host}}` stay for the fetch, filled from the
    /// credential as every other request's are.
    private func request(_ window: (start: Date, end: Date), zone: TimeZone) -> HTTPRequest {
        let start = Self.text(window.start, zone)
        let end = Self.text(window.end, zone)
        let items = call.query
            .map { name, value -> String in
                let filled = value.replacingOccurrences(of: "{{since}}", with: start)
                    .replacingOccurrences(of: "{{until}}", with: end)
                return "\(Self.encoded(name))=\(Self.encoded(filled))"
            }
            .sorted()
        var url = call.url
        if !items.isEmpty {
            url += (url.contains("?") ? "&" : "?") + items.joined(separator: "&")
        }
        return HTTPRequest(url: url, headers: call.headers, timeout: Self.timeout)
    }

    /// A moment on the vendor's clock, as the API reads it.
    private static func text(_ moment: Date, _ zone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.timeZone = zone
        return formatter.string(from: moment)
    }

    /// A query item's one part, as it goes into a URL: a space becomes
    /// `%20`, so a value can never add an item or end the query.
    private static func encoded(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+?#")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
