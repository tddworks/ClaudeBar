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
/// monitor's `model-usage` series on any Z.ai / Zhipu platform, with the
/// quota's own key, on Shanghai's clock ([Z.ai design](../../../docs/providers/zai/design.md)).
@MainActor @Suite
struct ZaiAccountUsageTests {
    /// The monitor's answer, columns: yesterday and today on Shanghai's
    /// clock, two models — as both asks are answered.
    nonisolated static var daily: String {
        var shanghai = Calendar(identifier: .gregorian)
        shanghai.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = shanghai.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())
        let yesterday = formatter.string(from: shanghai.date(byAdding: .day, value: -1, to: Date())!)
        return #"""
        {"code":200,"success":true,"data":{"x_time":["\#(yesterday)","\#(today)"],
         "modelDataList":[{"modelName":"GLM-5.4","tokensUsage":[0,4000000]},
                          {"modelName":"GLM-5.3-Flash","tokensUsage":[8000000,2000000]}],
         "granularity":"daily"}}
        """#
    }

    final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var made: [URLRequest] = []
        func record(_ request: URLRequest) { lock.withLock { made.append(request) } }
        var usage: [URLRequest] { lock.withLock { made.filter { $0.url?.path == "/api/monitor/usage/model-usage" } } }
    }

    private func make(
        platform: String,
        body: String? = nil,
        config: [String: Any]? = nil,
        vault: MemoryVault = MemoryVault(["zai.apiKey": "saved"]),
        asked: Asked
    ) throws -> Provider {
        let body = body ?? Self.daily
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        if let config {
            let folder = home.appendingPathComponent(".claude")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: config).write(to: folder.appendingPathComponent("settings.json"))
        }
        let network = MockNetworkClient()
        given(network).request(.any).willProduce { @Sendable request in
            asked.record(request)
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let settings = InMemoryProviderSettings()
        settings.setValue(platform, "platform", forProvider: "zai")
        let definition = try ProviderFactory.builtIn("zai")
        return Provider(definition: definition, settings: settings, makeDataSource: { source, login in
            DataSources.make(source, providerId: definition.id, cliExecutor: MockCLIExecutor(), network: network,
                             makeTransport: { _, _, _, _ in MockRPCTransport() }, scripts: ProviderFactory.builtInScripts,
                             secrets: vault.scoped(to: login), environment: { _ in nil },
                             homeDirectory: home, now: { Date() })
        }, vault: vault)
    }

    @Test(arguments: [("zai", "api.z.ai"), ("zhipu", "open.bigmodel.cn")])
    func `should read the account's usage from the chosen platform's monitor with the quota's key, on Shanghai's clock`(_ platform: String, _ host: String) async throws {
        let asked = Asked()
        let zai = try make(platform: platform, asked: asked)
        let usage = try #require(zai.defaultAccount.accountUsage)

        await usage.read()

        let request = try #require(asked.usage.first)
        #expect(request.url?.host == host)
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

        let month = try #require(usage.lastThirtyDays)
        let byModel = Dictionary(month.stats.flatMap(\.lines).map { ($0.model, $0.spend.totalTokens) }, uniquingKeysWith: +)
        #expect(byModel == ["GLM-5.4": 4_000_000, "GLM-5.3-Flash": 10_000_000])
        #expect(month.stats.suffix(2).map(\.totalTokens) == [8_000_000, 6_000_000])
    }

    @Test(arguments: [
        #"{"success":true,"data":{"x_time":["2026-12-10"],"tokensUsage":[5]}}"#,
        #"{"success":true,"data":{"x_time":["2026-12-10","2026-12-11"],"modelDataList":[{"modelName":"GLM-5.4","tokensUsage":[5]}]}}"#,
        #"{"success":true,"data":{"x_time":["2026-12-10"],"modelDataList":[{"modelName":"GLM-5.4"}]}}"#,
    ])
    func `should say it couldn't find the numbers when the monitor's columns don't line up`(body: String) async throws {
        let asked = Asked()
        let zai = try make(platform: "zhipu", body: body, asked: asked)
        let usage = try #require(zai.defaultAccount.accountUsage)

        await usage.read()

        guard case .failed(let error, _) = usage.sync else { Issue.record("not failed"); return }
        #expect(error.step == .mapping)
    }

    @Test func `should read an account that used nothing as empty days`() async throws {
        let asked = Asked()
        let zai = try make(platform: "zhipu", body: #"{"success":true,"data":{"x_time":["2026-12-10"],"modelDataList":[]}}"#, asked: asked)
        let usage = try #require(zai.defaultAccount.accountUsage)

        await usage.read()

        #expect(usage.lastThirtyDays == nil)
        #expect(usage.sync != .notRead)
        if case .failed = usage.sync { Issue.record("an empty account is not a failure") }
    }

    @Test func `should say it couldn't find the numbers when the monitor refuses the range`() async throws {
        let asked = Asked()
        let zai = try make(platform: "zhipu", body: #"{"code":500,"msg":"bad range","success":false}"#, asked: asked)
        let usage = try #require(zai.defaultAccount.accountUsage)

        await usage.read()

        guard case .failed(let error, _) = usage.sync else { Issue.record("not failed"); return }
        #expect(error.step == .mapping)
    }

    @Test func `should read the account's usage from Claude Code's host even when Platform is left at Z.ai`() async throws {
        let asked = Asked()
        let config = ["env": ["ANTHROPIC_AUTH_TOKEN": "from-config", "ANTHROPIC_BASE_URL": "https://open.bigmodel.cn/api/anthropic"]]
        let zai = try make(platform: "zai", config: config, vault: MemoryVault(), asked: asked)
        let usage = try #require(zai.defaultAccount.accountUsage)

        await usage.read()

        let request = try #require(asked.usage.first)
        #expect(request.url?.host == "open.bigmodel.cn")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer from-config")
        #expect(usage.calendar?.timeZone.identifier == "Asia/Shanghai")
        #expect(usage.sync != .notRead)
    }

}
