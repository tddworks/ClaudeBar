import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
import Mockable
import Quotas
import DataSources
import Providers
@testable import Monitoring

/// *ACCOUNT USAGE* is read with a page, as this Mac's usage is — never in the
/// background (account-usage design §5).
@MainActor
@Suite
struct QuotaMonitorAccountUsageTests {
    nonisolated private static let definition = #"""
    {"profile":{"id":"acme","name":"Acme","links":{}},"defaultDataSource":"api",
     "dataSources":[{"kind":"api","credential":{"environment":"ACME_KEY"},
        "fetch":{"http":{"url":"https://acme.test/quota"}},"mapping":{"usage":{}}}],
     "accountUsage":{"zone":"UTC","dataSource":{"kind":"accountUsage","credential":{"same":"api"},
        "fetch":{"http":{"url":"https://acme.test/usage?from={{range.start}}"}},
        "mapping":{"script":{"file":"acme-usage.js"}}}}}
    """#

    nonisolated private static let script = """
    function read(response) {
      if (response.json && response.json.rows) return { periods: response.json.rows };
      return { quotas: [] };
    }
    """

    private func monitor() throws -> (QuotaMonitor, Provider) {
        let today = ISO8601DateFormatter.string(from: Date(), timeZone: TimeZone(identifier: "UTC")!,
                                                formatOptions: [.withFullDate, .withDashSeparatorInDate])
        let network = MockNetworkClient()
        given(network).request(.any).willProduce { @Sendable request in
            let body = request.url?.path == "/usage"
                ? #"{"rows":[{"start":"\#(today)","model":"m","tokens":{"total":5}}]}"#
                : #"{"quotas":[]}"#
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let definition = try ProviderDefinition.parse(Data(Self.definition.utf8), origin: .custom)
        let acme = Provider(definition: definition, settings: LegacySettings(MockRepositoryFactory.makeSettingsRepository()),
                            makeDataSource: { source, _ in
            DataSources.make(source, providerId: "acme", cliExecutor: MockCLIExecutor(), network: network,
                             makeTransport: { _, _, _, _ in throw UsageError.executionFailed("no RPC") },
                             scripts: { _ in Self.script }, environment: { $0 == "ACME_KEY" ? "key" : nil },
                             homeDirectory: FileManager.default.temporaryDirectory, now: { Date() })
        })
        return (QuotaMonitor(providers: kept([acme]), clock: SystemClock()), acme)
    }

    @Test
    func `should read the account's usage when a page refreshes`() async throws {
        let (monitor, acme) = try monitor()

        await monitor.refresh(ProductTab.everyProduct(in: monitor.providers)[0])

        #expect(acme.defaultAccount.accountUsage?.lastThirtyDays?.stats.last?.totalTokens == 5)
    }

    @Test
    func `should read the account's usage when the All page reads every login`() async throws {
        let (monitor, acme) = try monitor()

        await monitor.readToday()

        #expect(acme.defaultAccount.accountUsage?.lastThirtyDays != nil)
    }
}
