@testable import DataSources
import Foundation
import Mockable
import Providers
import Quotas
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension Platform {
    /// This platform with the person's zone fixed at `zone`.
    static func current(in zone: any TimeZoneSource) -> Platform {
        var platform = Platform.current
        platform.timeZone = zone
        return platform
    }
}

/// A vendor keeps the series (daily-usage design §9): a read that failed is
/// not an empty day — it keeps the last days and says so — the log counts an
/// account, never this Mac's requests, and the plain login's history reads
/// with its own key, on the platform's clock.
@MainActor
@Suite
struct VendorUsageHistoryTests {
    private let settings = InMemoryProviderSettings()
    private let vault = MemoryVault()

    /// 2026-05-28 11:30 in Seoul — 2026-05-28 10:30 on the vendor's clock.
    nonisolated static let now = Date(timeIntervalSince1970: 1_779_935_400)

    // MARK: - Fixtures

    /// A vendor's log the way zai.json names one: a call to its series with
    /// the login's key, cut on the platform's clock.
    private nonisolated static func vendorLog(zone: String = "Asia/Shanghai") -> UsageLog.Definition {
        let call = UsageLog.HTTPCall(with: "api", url: "https://api.acme.dev/usage",
                                     headers: ["Authorization": "Bearer {{token}}"],
                                     query: ["startTime": "{{since}}", "endTime": "{{until}}"],
                                     zone: zone, hours: 8, days: 32)
        return UsageLog.Definition(records: .init(http: call, script: "acme-usage.js"))
    }

    private nonisolated static let fileLog = UsageLog.Definition(records: UsageLog.Records(
        files: "~/.acme/*.jsonl", at: "$.at", tokens: UsageLog.Tokens(total: "$.tokens")))

    private nonisolated static let script = """
    function read(answer) {
        return [{ id: "d", day: answer.day, tokens: { total: answer.dayTokens } },
                { id: "h", at: answer.hour, tokens: { total: answer.hourTokens } }];
    }
    """

    private nonisolated static let answer = #"{"day":"2026-05-25","dayTokens":900,"hour":"2026-05-27 14:00","hourTokens":30}"#

    private func history(_ definition: UsageLog.Definition, secrets: (any SecretStore)? = nil,
                         network: (any NetworkClient)? = nil) -> UsageHistory {
        UsageHistory(definition, login: "acme", log: {
            DataSources.makeUsageLog($0, platform: .current(in: Zones.fixed("Asia/Seoul")), providerId: "acme",
                                     scripts: { $0 == "acme-usage.js" ? Self.script : nil },
                                     credential: .setting("apiKey"), secrets: secrets, network: network,
                                     environment: { _ in nil }, now: { Self.now })
        })
    }

    /// The requests the log's calls made, in order.
    private final class Requests: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var requests: [URLRequest] = []
        func record(_ request: URLRequest) {
            lock.lock(); defer { lock.unlock() }
            requests.append(request)
        }
    }

    // MARK: - A read that failed

    @Test func `should publish no days and keep the failure when a vendor's log throws`() async throws {
        // No key saved: the log's lookup fails before anything is asked.
        let history = history(Self.vendorLog(), secrets: MemoryVault())

        await history.read()

        #expect(history.report == nil)
        #expect(history.lastThirtyDays == nil)
        let error = try #require(history.lastError)
        #expect(error.step == .lookup)

        await history.readYear()
        #expect(history.lastYear == nil)
    }

    // MARK: - What the log counts

    @Test func `should count an account in a vendor's log, not in a tool's`() {
        #expect(history(Self.vendorLog()).countsAnAccount)
        #expect(history(Self.fileLog).countsAnAccount == false)
    }

    // MARK: - The plain login's history

    /// A provider shaped like z.ai: a key in the vault, a platform choice
    /// that names the vendor's clock, and a log that reads the series with
    /// the key of the quota's data source.
    private nonisolated static let acme = """
    {"profile":{"id":"acme","name":"Acme","links":{"dashboard":"https://acme.dev/usage"}},
     "settings":[
       {"id":"apiKey","label":"API key","scope":"account","kind":"secret"},
       {"id":"platform","label":"Platform","scope":"account","default":"china",
        "kind":{"choice":[{"id":"china","label":"China","host":"acme.cn","zone":"Asia/Shanghai"},
                          {"id":"intl","label":"International","host":"acme.com"}]}}],
     "dataSources":[{"kind":"api","credential":{"setting":"apiKey"},
       "fetch":{"http":{"url":"https://{{setting.platform.host}}/quota",
                        "headers":{"Authorization":"Bearer {{token}}"}}},
       "mapping":{"json":{"quotas":[{"kind":"weekly","usedPercent":"used"}]}}}],
     "defaultDataSource":"api",
     "usageHistory":{"records":{
       "http":{"with":"api","url":"https://{{setting.platform.host}}/usage",
               "headers":{"Authorization":"Bearer {{token}}"},
               "query":{"startTime":"{{since}}","endTime":"{{until}}"},
               "zone":"{{setting.platform.zone}}","hours":8,"days":32},
       "script":"acme-usage.js"}}}
    """

    private func provider(_ sent: Requests, network: MockNetworkClient, vault: MemoryVault) throws -> Provider {
        let definition = try ProviderDefinition.parse(Data(Self.acme.utf8))
        given(network).request(.any).willProduce { @Sendable request in
            sent.record(request)
            return (Data(Self.answer.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        return Provider(
            definition: definition,
            settings: settings,
            accounts: settings.accounts(forProvider: "acme"),
            makeDataSource: { source, login in
                DataSources.make(source, providerId: "acme", cliExecutor: MockCLIExecutor(), network: network,
                                 makeTransport: { _, _, _, _ in MockRPCTransport() }, secrets: vault.scoped(to: login),
                                 environment: { _ in nil }, homeDirectory: FileManager.default.temporaryDirectory, now: { Date() })
            },
            makeUsageHistory: { filled, login, credential in
                UsageHistory(filled, login: login, log: {
                    DataSources.makeUsageLog($0, platform: .current(in: Zones.fixed("Asia/Seoul")), providerId: "acme",
                                             scripts: { $0 == "acme-usage.js" ? Self.script : nil },
                                             credential: credential, secrets: vault.scoped(to: login), network: network,
                                             environment: { _ in nil }, now: { Self.now })
                })
            },
            vault: vault,
            paths: FakePaths(folders: []))
    }

    @Test func `should read the plain login's history with its own key and the platform's clock`() async throws {
        let sent = Requests()
        let acme = try provider(sent, network: MockNetworkClient(), vault: vault)
        try acme.configuration.set("apiKey", to: "key-1")
        let history = try #require(acme.defaultAccount.usageHistory)

        await history.read()

        // The hours from the start of yesterday (one window: `since` is the
        // start of yesterday), then the 28 days before them for the month.
        #expect(sent.requests.count == 2)
        #expect(sent.requests[0].url?.absoluteString == "https://acme.cn/usage?endTime=2026-05-28%2010:30:00&startTime=2026-05-26%2023:00:00")
        #expect(sent.requests[1].url?.absoluteString == "https://acme.cn/usage?endTime=2026-05-26%2023:00:00&startTime=2026-04-28%2023:00:00")
        for request in sent.requests {
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer key-1")
        }
        #expect(history.lastError == nil)

        let report = try #require(history.report)
        #expect(report.previous.totalTokens == 30) // the hour of 2026-05-27 14:00 Shanghai
        #expect(history.lastThirtyDays != nil)
    }
}
