import Foundation
import Quotas
import Testing
@testable import DataSources
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A vendor's series, read window by window: whole days oldest first and the
/// open hours in one request, on the vendor's clock, with the data source's
/// own key — and a read that fails thrown, never an empty day (daily-usage
/// design §9).
@Suite
struct HTTPLogReaderTests {

    /// The person in Seoul, the vendor in Shanghai, so a day's boundary is
    /// never the runner's own.
    private let personZone = TimeZone(identifier: "Asia/Seoul")!
    private let vendorZone = TimeZone(identifier: "Asia/Shanghai")!
    /// 2026-05-28 11:30 in Seoul — 2026-05-28 10:30 on the vendor's clock.
    static let now = Date(timeIntervalSince1970: 1_779_935_400)
    /// 2026-05-25 00:00 in Seoul — 2026-05-24 23:00 on the vendor's clock.
    static let since = Date(timeIntervalSince1970: 1_779_634_800)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = personZone
        return calendar
    }

    private func call(hours: Int? = 8, days: Int? = 32) -> UsageLog.HTTPCall {
        UsageLog.HTTPCall(with: "api", url: "https://api.acme.dev/api/usage",
                          headers: ["Authorization": "Bearer {{token}}"],
                          query: ["startTime": "{{since}}", "endTime": "{{until}}"],
                          zone: "Asia/Shanghai", hours: hours, days: days)
    }

    /// A script that reads whatever the answer holds into one day and one
    /// hour record, as Z.ai's columns do.
    private static let script = #"""
    function read(answer) {
        return [{ id: "d", day: answer.day, tokens: { total: answer.dayTokens } },
                { id: "h", at: answer.hour, tokens: { total: answer.hourTokens } }];
    }
    """#

    private func reader(_ network: RecordingNetwork, hours: Int? = 8, days: Int? = 32,
                        credentials: (any CredentialFinding)? = KnownKey(),
                        vendorZone: TimeZone? = TimeZone(identifier: "Asia/Shanghai"),
                        clock: Clock? = nil) -> HTTPLogReader {
        let script = LogScript(file: "acme-usage.js", source: Self.script, engine: QuickJSEngine())
        let now: @Sendable () -> Date
        if let clock {
            now = clock.reading
        } else {
            now = { Self.now }
        }
        return HTTPLogReader(call: call(hours: hours, days: days), script: script, credentials: credentials,
                             network: network, systemZone: Zones.fixed("Asia/Seoul"), calendar: calendar,
                             vendorZone: vendorZone, now: now)
    }

    // MARK: - The windows

    @Test func `should ask whole days oldest first and then the open hours, on the vendor's clock`() async throws {
        let network = RecordingNetwork()
        let log = reader(network)

        _ = try await log.records(since: Self.since)

        let urls = network.urls
        #expect(urls.count == 2)
        // The days of the Mac's calendar, 2026-05-25 → 2026-05-27 Seoul, read
        // on the vendor's clock as 23:00 texts; the hours from the start of
        // yesterday to now, second.
        #expect(urls[0] == "https://api.acme.dev/api/usage?endTime=2026-05-26%2023:00:00&startTime=2026-05-24%2023:00:00")
        #expect(urls[1] == "https://api.acme.dev/api/usage?endTime=2026-05-28%2010:30:00&startTime=2026-05-26%2023:00:00")
        // The key the data source finds goes as the call asks.
        #expect(network.headers[0]["Authorization"] == "Bearer key-1")
    }

    @Test func `should ask the hours from where the log was first read, and the closed part of that day before them`() async throws {
        let network = RecordingNetwork()
        let log = reader(network)

        // Read from 2026-05-27 09:00 Seoul (08:00 Shanghai) — the day window
        // ends where the hours begin, and nothing before `since` is asked for.
        _ = try await log.records(since: Date(timeIntervalSince1970: 1_779_840_000))

        let urls = network.urls
        #expect(urls.count == 2)
        #expect(urls[0] == "https://api.acme.dev/api/usage?endTime=2026-05-27%2008:00:00&startTime=2026-05-26%2023:00:00")
        #expect(urls[1] == "https://api.acme.dev/api/usage?endTime=2026-05-28%2010:30:00&startTime=2026-05-27%2008:00:00")
    }

    @Test func `should read nothing and ask nothing when the platform names no clock`() async throws {
        let network = RecordingNetwork()
        let log = reader(network, vendorZone: nil)

        let records = try await log.records(since: Self.since)

        #expect(records.isEmpty)
        #expect(network.urls.isEmpty)
    }

    @Test func `should read every window's records as its log keeps them`() async throws {
        let network = RecordingNetwork(body: Data(#"{"day":"2026-05-25","dayTokens":900,"hour":"2026-05-27 14:00","hourTokens":30}"#.utf8))
        let log = reader(network)

        let records = try await log.records(since: Self.since)

        #expect(records.map { $0.id } == ["d", "h", "d", "h"]) // the days window's, then the hours window's
        #expect(records[0].grain == .day)
        #expect(records[1].grain == .hour)
    }

    // MARK: - The minute cache

    @Test func `should share one request between reads a minute apart, and ask again after`() async throws {
        let network = RecordingNetwork()
        let clock = Clock(startingAt: Self.now)
        let log = reader(network, clock: clock)
        // The read from 2026-05-27 00:00 Seoul — the start of yesterday — is
        // the hours window alone, so one request is the whole read.
        let since = Date(timeIntervalSince1970: 1_779_807_600)

        _ = try await log.records(since: since)
        #expect(network.urls.count == 1)
        clock.advance(by: 30)
        _ = try await log.records(since: since)
        #expect(network.urls.count == 1)

        clock.advance(by: 61)
        _ = try await log.records(since: since)
        #expect(network.urls.count == 2)
    }

    // MARK: - A read that fails

    @Test func `should fail as Couldn't read your key when the log's key is nowhere`() async throws {
        let since = Self.since
        let noFinder = try await #require(throws: DataSourceError.self) {
            try await reader(RecordingNetwork(), credentials: NoKey()).records(since: since)
        }
        #expect(noFinder == DataSourceError(.lookup, .authenticationRequired))
        let noCredentials = try await #require(throws: DataSourceError.self) {
            try await reader(RecordingNetwork(), credentials: nil).records(since: since)
        }
        #expect(noCredentials.step == .lookup)
    }

    @Test func `should fail as Couldn't connect when the vendor does not answer`() async throws {
        let log = reader(RecordingNetwork(error: URLError(.notConnectedToInternet)))

        let error = try await #require(throws: DataSourceError.self) {
            try await log.records(since: Self.since)
        }
        #expect(error.step == .fetch)
    }

    @Test func `should fail as Couldn't find the numbers when the script can't read the answer`() async throws {
        let log = reader(RecordingNetwork(body: Data("not json".utf8)))

        let error = try await #require(throws: DataSourceError.self) {
            try await log.records(since: Self.since)
        }
        #expect(error.step == .mapping)
    }

    @Test func `should fail as Couldn't read your key when finding the key itself fails`() async throws {
        let log = reader(RecordingNetwork(), credentials: BrokenKey())

        let error = try await #require(throws: DataSourceError.self) {
            try await log.records(since: Self.since)
        }
        #expect(error.step == .lookup)
    }
}

// MARK: - Helpers

/// A moment the test holds still, or moves on purpose.
private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var moment: Date

    init(startingAt: Date) { moment = startingAt }

    var reading: @Sendable () -> Date { { self.lock.withLock { self.moment } } }

    func advance(by seconds: TimeInterval) { lock.withLock { moment = moment.addingTimeInterval(seconds) } }
}

/// A key the data source finds, with the parts its request fills.
private struct KnownKey: CredentialFinding {
    func find() throws -> FoundCredential? {
        FoundCredential(credential: Credential(["token": "key-1", "baseURL": "https://api.acme.dev"]), save: nil)
    }
}

/// A key that is nowhere — *Key needed*.
private struct NoKey: CredentialFinding {
    func find() throws -> FoundCredential? { nil }
}

/// A lookup that cannot even be asked.
private struct BrokenKey: CredentialFinding {
    func find() throws -> FoundCredential? { throw UsageError.executionFailed("Keychain is locked") }
}

/// The network as the reader sees it: every request kept, to answer with what
/// the test gives — an answer, a refusal, or silence.
final class RecordingNetwork: NetworkClient, @unchecked Sendable {
    private let lock = NSLock()
    private var made: [URLRequest] = []
    private let body: Data
    private let error: Error?

    init(body: Data = Data(#"{"day":"2026-05-25","dayTokens":1,"hour":"2026-05-27 14:00","hourTokens":1}"#.utf8), error: Error? = nil) {
        self.body = body
        self.error = error
    }

    var urls: [String] { lock.withLock { made.compactMap { $0.url?.absoluteString } } }
    var headers: [[String: String]] { lock.withLock { made.map { $0.allHTTPHeaderFields ?? [:] } } }

    func request(_ request: URLRequest) async throws -> (Data, URLResponse) {
        lock.withLock { made.append(request) }
        if let error { throw error }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        return (body, response)
    }
}
