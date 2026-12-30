import DataSources
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Mockable
@testable import Providers
import Quotas
import Testing

/// *Account usage* — what the whole account used, day by day, as its vendor
/// reports it, read with the quota's own key (account-usage design). Neutral:
/// Acme, whose `cloud` platform counts on Shanghai's clock and whose `edge`
/// platform names no clock.
@MainActor @Suite
struct AccountUsageTests {
    nonisolated static let definition = #"""
    {"profile":{"id":"acme","name":"Acme"},
     "settings":[{"id":"platform","label":"Platform","default":"cloud","kind":{"choice":[
        {"id":"cloud","label":"Cloud","host":"cloud.acme.test","zone":"Asia/Shanghai"},
        {"id":"edge","label":"Edge","host":"edge.acme.test"}]}}],
     "defaultDataSource":"api",
     "dataSources":[{"kind":"api","credential":{"environment":"ACME_KEY"},
        "fetch":{"http":{"url":"https://{{setting.platform.host}}/quota"}},"mapping":{"json":{"quotas":[]}}}],
     "accountUsage":{"zone":"{{setting.platform.zone}}","dataSource":{"kind":"accountUsage","credential":{"same":"api"},
        "fetch":{"http":{"url":"https://{{setting.platform.host}}/usage?from={{range.start}}&to={{range.end}}",
                         "headers":{"Authorization":"Bearer {{token}}"}}},
        "mapping":{"script":{"file":"acme-usage.js"}}}}}
    """#

    nonisolated static let script = """
    function read(response) {
      if (!response.json || !response.json.rows) throw new Error("Invalid usage answer");
      return { periods: response.json.rows.map(function (row) {
        return { start: row.at, model: row.model, tokens: { total: row.tokens } };
      }) };
    }
    """

    private var vendor: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// Answers hours when asked from the start of yesterday, days otherwise —
    /// as the vendor does for a short window and a long one.
    private func network(failing: Bool = false, asked: Asked = Asked()) -> MockNetworkClient {
        let network = MockNetworkClient()
        let today = vendor.startOfDay(for: Date())
        let yesterday = vendor.date(byAdding: .day, value: -1, to: today)!
        let text = { (date: Date, format: String) -> String in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")!
            formatter.dateFormat = format
            return formatter.string(from: date)
        }
        let hourly = #"{"rows":[{"at":"\#(text(yesterday, "yyyy-MM-dd")) 09:00","model":"GLM-5.4","tokens":100},"# +
            #"{"at":"\#(text(today, "yyyy-MM-dd")) 00:00","model":"GLM-5.4","tokens":40}]}"#
        let daily = #"{"rows":[{"at":"\#(text(yesterday, "yyyy-MM-dd"))","model":"GLM-5.4","tokens":100},"# +
            #"{"at":"\#(text(today, "yyyy-MM-dd"))","model":"GLM-5.4","tokens":40}]}"#
        let fromYesterday = "from=" + text(yesterday, "yyyy-MM-dd") + "%2000:00:00"
        given(network).request(.any).willProduce { @Sendable request in
            asked.record(request)
            if failing { throw URLError(.notConnectedToInternet) }
            let body = request.url!.absoluteString.contains(fromYesterday) ? hourly : daily
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        return network
    }

    private func provider(platform: String = "cloud", key: String? = "key-1", network: any NetworkClient) throws -> Provider {
        let definition = try ProviderDefinition.parse(Data(Self.definition.utf8), origin: .custom)
        let settings = InMemoryProviderSettings()
        settings.setValue(platform, "platform", forProvider: "acme")
        return Provider(definition: definition, settings: settings, makeDataSource: { source, login in
            DataSources.make(source, providerId: "acme", cliExecutor: MockCLIExecutor(), network: network,
                             makeTransport: { _, _, _, _ in MockRPCTransport() }, scripts: { _ in Self.script },
                             environment: { $0 == "ACME_KEY" ? key : nil },
                             homeDirectory: FileManager.default.temporaryDirectory, now: { Date() })
        })
    }

    final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var made: [URLRequest] = []
        func record(_ request: URLRequest) { lock.withLock { made.append(request) } }
        var count: Int { lock.withLock { made.count } }
        var hosts: [String] { lock.withLock { made.compactMap { $0.url?.host } } }
        var keys: [String] { lock.withLock { made.compactMap { $0.value(forHTTPHeaderField: "Authorization") } } }
    }

    // MARK: - What it reads

    @Test func `should read the account's last thirty days, on the vendor's days, with the quota's key`() async throws {
        let asked = Asked()
        let acme = try provider(network: network(asked: asked))
        let usage = try #require(acme.defaultAccount.accountUsage)

        await usage.read()

        let month = try #require(usage.lastThirtyDays)
        #expect(month.stats.count == 30)
        #expect(month.stats.suffix(2).map(\.totalTokens) == [100, 40])
        #expect(usage.calendar?.timeZone.identifier == "Asia/Shanghai")
        #expect(Set(asked.hosts) == ["cloud.acme.test"])
        #expect(Set(asked.keys) == ["Bearer key-1"])
    }

    @Test func `should compare today with yesterday and know the hours, from the vendor's hours`() async throws {
        let acme = try provider(network: network())
        let usage = try #require(acme.defaultAccount.accountUsage)

        await usage.read()

        let report = try #require(usage.report)
        #expect(report.previous.totalTokens == 100)
        #expect(report.today.totalTokens == 40)
        #expect(report.previous.hours.lines?.map(\.hour) == [9])
        #expect(usage.lastTwentyFourHours != nil)
    }

    @Test func `should ask once a minute however often the page opens`() async throws {
        let asked = Asked()
        let acme = try provider(network: network(asked: asked))
        let reachable = try #require(acme.defaultAccount.accountUsage)
        var now = Date()
        let usage = AccountUsage(ask: { reachable.series() }, now: { now })

        await usage.read()
        now = now.addingTimeInterval(59)
        await usage.read()
        #expect(asked.count == 2)

        now = now.addingTimeInterval(1)
        await usage.read()
        #expect(asked.count == 4)
    }

    @Test func `should ask once when two pages read at the same moment`() async throws {
        let asked = Asked()
        let acme = try provider(network: network(asked: asked))
        let usage = try #require(acme.defaultAccount.accountUsage)

        async let first: Void = usage.read()
        async let second: Void = usage.read()
        _ = await (first, second)

        #expect(asked.count == 2)
    }

    @Test func `should show the vendor's days on the same dates on the person's calendar`() async throws {
        let acme = try provider(network: network())
        let reachable = acme.defaultAccount.accountUsage!
        var losAngeles = Calendar(identifier: .gregorian)
        losAngeles.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let usage = AccountUsage(ask: { reachable.series() }, personal: losAngeles)

        await usage.read()

        let vendorToday = vendor.dateComponents([.year, .month, .day], from: Date())
        #expect(usage.lastThirtyDays?.stats.last?.date == losAngeles.date(from: vendorToday))
        #expect(usage.report?.today.date == losAngeles.date(from: vendorToday))
    }

    // MARK: - When it can't

    @Test func `should keep the last read and say it couldn't connect when the vendor can't be reached`() async throws {
        let online = try provider(network: network()), offlineAcme = try provider(network: network(failing: true))
        let reachable = online.defaultAccount.accountUsage!, unreachable = offlineAcme.defaultAccount.accountUsage!
        var offline = false
        var now = Date()
        let usage = AccountUsage(ask: { (offline ? unreachable : reachable).series() }, now: { now })
        await usage.read()
        let read = usage.lastThirtyDays

        offline = true
        now = now.addingTimeInterval(61)
        await usage.read()

        #expect(read != nil)
        #expect(usage.lastThirtyDays == read)
        guard case .failed(let error, let lastRead) = usage.sync else { Issue.record("not failed"); return }
        #expect(error.step == .fetch)
        #expect(lastRead != nil)
    }

    @Test func `should not ask again within a minute after a read failed`() async throws {
        let asked = Asked()
        let acme = try provider(network: network(failing: true, asked: asked))
        let unreachable = try #require(acme.defaultAccount.accountUsage)
        var now = Date()
        let usage = AccountUsage(ask: { unreachable.series() }, now: { now })

        await usage.read()
        now = now.addingTimeInterval(59)
        await usage.read()

        #expect(asked.count == 1)
    }

    @Test func `should show nothing once the platform names no clock`() async throws {
        let acme = try provider(network: network())
        let reachable = acme.defaultAccount.accountUsage!
        var supported = true
        var now = Date()
        let usage = AccountUsage(ask: { supported ? reachable.series() : nil }, now: { now })
        await usage.read()

        supported = false
        now = now.addingTimeInterval(61)
        await usage.read()

        #expect(usage.lastThirtyDays == nil)
        #expect(usage.report == nil)
        #expect(usage.sync == .notRead)
    }

    @Test func `should say it couldn't read the key, and ask nothing, when the quota's key is nowhere`() async throws {
        let asked = Asked()
        let acme = try provider(key: nil, network: network(asked: asked))
        let usage = try #require(acme.defaultAccount.accountUsage)

        await usage.read()

        guard case .failed(let error, _) = usage.sync else { Issue.record("not failed"); return }
        #expect(error.step == .lookup)
        #expect(usage.lastThirtyDays == nil)
        #expect(asked.count == 0)
    }

    @Test func `should read nothing on a platform that names no clock`() async throws {
        let asked = Asked()
        let acme = try provider(platform: "edge", network: network(asked: asked))
        let usage = try #require(acme.defaultAccount.accountUsage)

        await usage.read()

        #expect(usage.sync == .notRead)
        #expect(asked.count == 0)
    }

    // MARK: - The definition

    @Test func `should offer no account usage when the definition declares none`() throws {
        let json = Self.definition.replacingOccurrences(of: #""accountUsage":{"zone""#, with: #""unused":{"zone""#)
        let definition = try ProviderDefinition.parse(Data(json.utf8), origin: .custom)
        let provider = Provider(definition: definition, settings: InMemoryProviderSettings(),
                                makeDataSource: { source, _ in DataSources.make(source, providerId: "acme") })

        #expect(provider.defaultAccount.accountUsage == nil)
    }

    @Test func `should refuse an account series that falls back to another source`() {
        let json = Self.definition.replacingOccurrences(of: #""kind":"accountUsage","#,
                                                        with: #""kind":"accountUsage","fallback":{"to":"api"},"#)
        #expect(throws: (any Error).self) {
            try ProviderDefinition.parse(Data(json.utf8), origin: .custom)
        }
    }

    @Test func `should list the series' host among where the key goes`() throws {
        let definition = try ProviderDefinition.parse(Data(Self.definition.utf8), origin: .custom)

        #expect(definition.keyDestinations == ["cloud.acme.test", "edge.acme.test"])
    }
}
