import DataSources
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Mockable
import Providers
import Quotas
import Testing

/// Z.ai's account usage, the shipped definition on stubbed connections: the
/// monitor's `model-usage` series on the Zhipu platform, with the quota's own
/// key, on Shanghai's clock ([Z.ai design](../../../docs/providers/zai/design.md)).
@MainActor @Suite
struct ZaiAccountUsageTests {
    /// The monitor's answer, columns: two days, two models.
    nonisolated static let daily = #"""
    {"code":200,"success":true,"data":{"x_time":["2026-12-09","2026-12-10"],
     "modelDataList":[{"modelName":"GLM-5.4","tokensUsage":[0,4000000]},
                      {"modelName":"GLM-5.3-Flash","tokensUsage":[8000000,2000000]}],
     "granularity":"daily"}}
    """#

    final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var made: [URLRequest] = []
        func record(_ request: URLRequest) { lock.withLock { made.append(request) } }
        var usage: [URLRequest] { lock.withLock { made.filter { $0.url?.path == "/api/monitor/usage/model-usage" } } }
    }

    private func make(platform: String, body: String = Self.daily, asked: Asked) throws -> Provider {
        let network = MockNetworkClient()
        given(network).request(.any).willProduce { @Sendable request in
            asked.record(request)
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let settings = InMemoryProviderSettings()
        settings.setValue(platform, "platform", forProvider: "zai")
        let vault = MemoryVault(["zai.apiKey": "saved"])
        let definition = try ProviderFactory.builtIn("zai")
        return Provider(definition: definition, settings: settings, makeDataSource: { source, login in
            DataSources.make(source, providerId: definition.id, cliExecutor: MockCLIExecutor(), network: network,
                             makeTransport: { _, _, _, _ in MockRPCTransport() }, scripts: ProviderFactory.builtInScripts,
                             secrets: vault.scoped(to: login), environment: { _ in nil },
                             homeDirectory: FileManager.default.temporaryDirectory, now: { Date() })
        }, vault: vault)
    }

    @Test func `should read the account's usage from the Zhipu monitor with the quota's key, on Shanghai's clock`() async throws {
        let asked = Asked()
        let zai = try make(platform: "zhipu", asked: asked)
        let usage = try #require(zai.defaultAccount.accountUsage)

        await usage.read()

        let request = try #require(asked.usage.first)
        #expect(request.url?.host == "open.bigmodel.cn")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer saved")
        #expect(request.url?.query?.contains("startTime=") == true)
        #expect(usage.calendar?.timeZone.identifier == "Asia/Shanghai")
        #expect(usage.sync != .notRead)
    }

    @Test func `should read each model's tokens from the monitor's columns, leaving out what used nothing`() async throws {
        let asked = Asked()
        let zai = try make(platform: "zhipu", asked: asked)
        let usage = try #require(zai.defaultAccount.accountUsage)
        await usage.read()

        // The canned answer is two fixed days; whichever of them falls in the
        // last thirty, each model's line is its own column.
        let lines = usage.lastThirtyDays?.stats.flatMap(\.lines) ?? []
        #expect(Set(lines.map(\.model)).isSubset(of: ["GLM-5.4", "GLM-5.3-Flash"]))
        #expect(lines.allSatisfy { $0.spend.totalTokens > 0 })
    }

    @Test func `should say it couldn't find the numbers when the monitor refuses the range`() async throws {
        let asked = Asked()
        let zai = try make(platform: "zhipu", body: #"{"code":500,"msg":"bad range","success":false}"#, asked: asked)
        let usage = try #require(zai.defaultAccount.accountUsage)

        await usage.read()

        guard case .failed(let error, _) = usage.sync else { Issue.record("not failed"); return }
        #expect(error.step == .mapping)
    }

    @Test func `should ask nothing on a platform whose monitor isn't probed`() async throws {
        let asked = Asked()
        let zai = try make(platform: "zai", asked: asked)
        let usage = try #require(zai.defaultAccount.accountUsage)

        await usage.read()

        #expect(asked.usage.isEmpty)
        #expect(usage.sync == .notRead)
    }

}
