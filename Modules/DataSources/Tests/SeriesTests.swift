import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Quotas
import Testing
@testable import DataSources

/// A data source can answer a SERIES — what each model used in each period
/// of a range — through the same credential, fetch and mapping a quota uses
/// (account-usage design §3, §4). Neutral: a vendor called Acme, on Shanghai's
/// clock.
@Suite
struct SeriesTests {
    private let vendorZone = TimeZone(identifier: "Asia/Shanghai")!

    /// 2026-12-10 00:00 and 2026-12-11 18:30, Shanghai.
    private var start: Date { date(10, 0, 0) }
    private var end: Date { date(11, 18, 30) }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = vendorZone
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func source(script: String, network: any NetworkClient, key: String? = "key-1") -> DataSource {
        let definition = DataSourceDefinition(
            kind: "accountUsage",
            credential: .environment("ACME_KEY"),
            fetch: .http(HTTPRequest(url: "https://acme.test/usage?from={{range.start}}&to={{range.end}}",
                                     headers: ["Authorization": "Bearer {{token}}"])),
            mapping: .script(ScriptMapping(file: "acme-usage.js")))
        return DataSources.make(definition, providerId: "acme", cliExecutor: MockCLIExecutor(), network: network,
                                makeTransport: { _, _, _, _ in MockRPCTransport() }, scripts: { _ in script },
                                environment: { $0 == "ACME_KEY" ? key : nil },
                                homeDirectory: FileManager.default.temporaryDirectory, now: { Date() })
    }

    private let hourly = """
    function read(response) {
      return { periods: response.json.rows.map(function (row) {
        return { start: row.at, model: row.model, tokens: { total: row.tokens } };
      }) };
    }
    """

    @Test func `should ask for the range on the vendor's clock, with the key`() async throws {
        let network = SeriesNetwork(body: #"{"rows":[]}"#)

        _ = try await source(script: hourly, network: network).series(from: start, to: end, zone: vendorZone)

        #expect(network.urls == ["https://acme.test/usage?from=2026-12-10%2000:00:00&to=2026-12-11%2018:30:00"])
        #expect(network.headers.first?["Authorization"] == "Bearer key-1")
    }

    @Test func `should read each period the script returns, on the vendor's clock`() async throws {
        let network = SeriesNetwork(body: #"{"rows":[{"at":"2026-12-10 17:00","model":"GLM-5.4","tokens":400}]}"#)

        let periods = try await source(script: hourly, network: network).series(from: start, to: end, zone: vendorZone)

        #expect(periods == [PeriodUsage(period: DateInterval(start: date(10, 17), end: date(10, 18)), model: "GLM-5.4",
                                        spend: Spend(totalTokens: 400))])
    }

    @Test func `should read a bare date as a whole day`() async throws {
        let network = SeriesNetwork(body: #"{"rows":[{"at":"2026-12-10","model":"GLM-5.4","tokens":400}]}"#)

        let periods = try await source(script: hourly, network: network).series(from: start, to: end, zone: vendorZone)

        #expect(periods.first?.period == DateInterval(start: date(10, 0), end: date(11, 0)))
    }

    @Test func `should leave out a period that used nothing`() async throws {
        let network = SeriesNetwork(body: #"{"rows":[{"at":"2026-12-10 17:00","model":"GLM-5.4","tokens":0}]}"#)

        let periods = try await source(script: hourly, network: network).series(from: start, to: end, zone: vendorZone)

        #expect(periods.isEmpty)
    }

    private let asGiven = "function read(response) { return { periods: response.json.rows }; }"

    @Test func `should keep a period that read only the cache`() async throws {
        let network = SeriesNetwork(body: #"{"rows":[{"start":"2026-12-10 17:00","model":"m","tokens":{"cacheRead":100}}]}"#)

        let periods = try await source(script: asGiven, network: network).series(from: start, to: end, zone: vendorZone)

        #expect(periods.first?.spend.cacheReadTokens == 100)
    }

    @Test func `should say it couldn't find the numbers when a period's counts are too large to add`() async {
        let network = SeriesNetwork(body: #"{"rows":[{"start":"2026-12-10 17:00","tokens":{"input":9223372036854775807,"output":1}}]}"#)

        await #expect {
            try await source(script: asGiven, network: network).series(from: start, to: end, zone: vendorZone)
        } throws: { ($0 as? DataSourceError)?.step == .mapping }
    }

    @Test func `should say it couldn't read the key when none is set`() async {
        let network = SeriesNetwork(body: #"{"rows":[]}"#)

        await #expect(throws: DataSourceError(.lookup, .authenticationRequired)) {
            try await source(script: hourly, network: network, key: nil).series(from: start, to: end, zone: vendorZone)
        }
        #expect(network.urls.isEmpty)
    }

    @Test func `should say it couldn't find the numbers when the script refuses the answer`() async {
        let network = SeriesNetwork(body: #"{"success":false}"#)
        let refusing = #"function read(response) { throw new Error("Invalid usage answer"); }"#

        await #expect {
            try await source(script: refusing, network: network).series(from: start, to: end, zone: vendorZone)
        } throws: { ($0 as? DataSourceError)?.step == .mapping }
    }

    @Test func `should say it couldn't find the numbers when a period counts fewer than no tokens`() async {
        let network = SeriesNetwork(body: #"{"rows":[{"at":"2026-12-10 17:00","model":"GLM-5.4","tokens":-5}]}"#)

        await #expect {
            try await source(script: hourly, network: network).series(from: start, to: end, zone: vendorZone)
        } throws: { ($0 as? DataSourceError)?.step == .mapping }
    }

    @Test func `should say it couldn't find the numbers when a period's time is no time`() async {
        let network = SeriesNetwork(body: #"{"rows":[{"at":"yesterday","model":"GLM-5.4","tokens":4}]}"#)

        await #expect {
            try await source(script: hourly, network: network).series(from: start, to: end, zone: vendorZone)
        } throws: { ($0 as? DataSourceError)?.step == .mapping }
    }
}

/// A network that answers one body and remembers what it was asked.
final class SeriesNetwork: NetworkClient, @unchecked Sendable {
    private let lock = NSLock()
    private var made: [URLRequest] = []
    private let body: Data

    init(body: String) { self.body = Data(body.utf8) }

    var urls: [String] { lock.withLock { made.compactMap { $0.url?.absoluteString } } }
    var headers: [[String: String]] { lock.withLock { made.map { $0.allHTTPHeaderFields ?? [:] } } }

    func request(_ request: URLRequest) async throws -> (Data, URLResponse) {
        lock.withLock { made.append(request) }
        return (body, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}
