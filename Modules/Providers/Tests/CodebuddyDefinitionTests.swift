import Testing
import Foundation
import Mockable
import Providers
import DataSources
import Quotas
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// CodeBuddy as data: the CLI's login-state file holds the token and its site,
/// and one read-only POST to the site's "packages & credits" page answers the
/// balance. `codebuddy-credits.js` sums the packages.
@MainActor @Suite
struct CodebuddyDefinitionTests {

    /// Real response shape from `POST /billing/meter/get-user-resource-summary`.
    static let sample = """
    {
      "code": 0,
      "msg": "OK",
      "data": {
        "Packages": [
          { "PackageCode": "TCACA_code_007_nzdH5h4Nl0", "CycleTotalCapacity": "100",
            "CycleRemainCapacity": "100", "CycleUsedCapacity": "0", "CapacityUnit": "credits" },
          { "PackageCode": "TCACA_code_008_cfWoLwvjU4", "CycleTotalCapacity": "500",
            "CycleRemainCapacity": "498.15", "CycleUsedCapacity": "1.85", "CapacityUnit": "credits" }
        ],
        "TotalCredits": "598.15",
        "SubscriptionPackageName": "体验版",
        "IsPaidUser": false,
        "CreditGroups": [
          { "Kind": "plan_base", "CycleTotalCapacity": "500", "CycleRemainCapacity": "498.15",
            "CycleUsedCapacity": "1.85", "CapacityUnit": "credits" }
        ]
      }
    }
    """

    private func writeLogin(_ stub: StubbedProvider, token: String = "test-token",
                            domain: String = "www.codebuddy.cn") throws {
        let directory = stub.home
            .appendingPathComponent("Library/Application Support/CodeBuddyExtension/Data/Public/auth", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let login = """
        {"auth":{"accessToken":"\(token)","domain":"\(domain)","tokenType":"Bearer"},"account":{"uid":"u1","nickname":"tester"}}
        """
        try Data(login.utf8).write(to: directory.appendingPathComponent("Tencent-Cloud.coding-copilot.info"))
    }

    private func answer(_ stub: StubbedProvider, body: String = sample, status: Int = 200,
                        inspect: (@Sendable (URLRequest) -> Void)? = nil) {
        given(stub.network).request(.any).willProduce { @Sendable request in
            inspect?(request)
            return (Data(body.utf8), StubbedProvider.response(status))
        }
    }

    /// `StubbedProvider` doesn't wire a script source; a script-mapped
    /// definition needs the built-in one, as the app supplies.
    private func make(_ stub: StubbedProvider) throws -> Provider {
        let definition = try ProviderFactory.builtIn("codebuddy")
        return Provider(definition: definition, settings: stub.settings,
            makeDataSource: { source, _ in
                DataSources.make(source, providerId: definition.id, cliExecutor: stub.cli, network: stub.network,
                    makeTransport: { _, _, _, _ in stub.transport }, scripts: ProviderFactory.builtInScripts,
                    environment: { stub.environment[$0] }, homeDirectory: stub.home, now: { Date() })
            }, vault: MemoryVault())
    }

    @Test
    func `should read CodeBuddy credits from the CLI login file by default`() async throws {
        let stub = try StubbedProvider(providerId: "codebuddy")
        defer { stub.cleanUp() }
        try writeLogin(stub)
        answer(stub)

        let snapshot = try await make(stub).refreshPlain()

        #expect(snapshot.providerId == "codebuddy")
        #expect(snapshot.quotas.count == 1)
        #expect(snapshot.quota(for: .timeLimit("Credits")) != nil)
    }

    @Test
    func `should show the credits left out of the cycle's total`() async throws {
        let stub = try StubbedProvider(providerId: "codebuddy")
        defer { stub.cleanUp() }
        try writeLogin(stub)
        answer(stub)

        let credits = try #require(try await make(stub).refreshPlain().quota(for: .timeLimit("Credits")))

        #expect(credits.left == .money(Money(Decimal(string: "598.15")!, currency: "credits"),
                                       of: Money(600, currency: "credits")))
        #expect(abs(credits.percentRemaining - 99.69166666666667) < 0.01)
        #expect(credits.dollarRemaining == 598.15)
        #expect(credits.dollarCap == 600)
    }

    @Test
    func `should send the token only to the site that issued it`() async throws {
        let stub = try StubbedProvider(providerId: "codebuddy")
        defer { stub.cleanUp() }
        try writeLogin(stub, domain: "www.workbuddy.ai")
        answer(stub) { request in
            #expect(request.url?.host == "www.workbuddy.ai")
            #expect(request.url?.path == "/billing/meter/get-user-resource-summary")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            #expect(request.value(forHTTPHeaderField: "User-Agent") == "ClaudeBar")
        }

        #expect(try await make(stub).refreshPlain().quotas.count == 1)
    }

    @Test
    func `should read the token from the environment when there is no login file`() async throws {
        var stub = try StubbedProvider(providerId: "codebuddy")
        defer { stub.cleanUp() }
        stub.environment = ["CODEBUDDY_AUTH_TOKEN": "env-token"]
        stub.settings.setValue("global", "site", forProvider: "codebuddy")
        answer(stub) { request in
            #expect(request.url?.host == "www.workbuddy.ai")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer env-token")
        }

        #expect(try await make(stub).refreshPlain().quotas.count == 1)
    }

    @Test
    func `should show no data when the account has no packages or credits`() async throws {
        let stub = try StubbedProvider(providerId: "codebuddy")
        defer { stub.cleanUp() }
        try writeLogin(stub)
        answer(stub, body: #"{"code":0,"msg":"OK","data":{"Packages":[]}}"#)

        let snapshot = try await make(stub).refreshPlain()

        #expect(snapshot.quotas.isEmpty)
    }

    @Test
    func `should show zero credits as a depleted balance`() async throws {
        let stub = try StubbedProvider(providerId: "codebuddy")
        defer { stub.cleanUp() }
        try writeLogin(stub)
        answer(stub, body: #"{"code":0,"data":{"Packages":[],"TotalCredits":"0"}}"#)

        let credits = try #require(try await make(stub).refreshPlain().quota(for: .timeLimit("Credits")))

        #expect(credits.left == .money(Money(0, currency: "credits"), of: nil))
        #expect(credits.percentLeft == nil)
    }

    @Test
    func `should fail when the service reports an error code`() async throws {
        let stub = try StubbedProvider(providerId: "codebuddy")
        defer { stub.cleanUp() }
        try? writeLogin(stub)
        answer(stub, body: #"{"code":10001,"msg":"token expired","data":null}"#)

        await #expect(throws: UsageError.self) { try await make(stub).refreshPlain() }
    }

    @Test(arguments: [401, 403])
    func `should ask to sign in again when the token is refused`(_ status: Int) async throws {
        for domain in ["www.codebuddy.cn", "www.workbuddy.ai"] {
            let stub = try StubbedProvider(providerId: "codebuddy")
            defer { stub.cleanUp() }
            try writeLogin(stub, domain: domain)
            answer(stub, body: "{}", status: status)

            await #expect { try await make(stub).refreshPlain() } throws: {
                ($0 as? UsageError)?.tag == "sessionExpired"
            }
        }
    }

    @Test
    func `should be rate limited when the service answers 429`() async throws {
        let stub = try StubbedProvider(providerId: "codebuddy")
        defer { stub.cleanUp() }
        try writeLogin(stub)
        answer(stub, body: "{}", status: 429)

        await #expect { try await make(stub).refreshPlain() } throws: {
            ($0 as? UsageError)?.tag == "rateLimited"
        }
    }

    @Test
    func `should not read a login whose site is not one CodeBuddy uses`() async throws {
        let stub = try StubbedProvider(providerId: "codebuddy")
        defer { stub.cleanUp() }
        try writeLogin(stub, domain: "evil.example.com")
        answer(stub)

        await #expect(throws: UsageError.authenticationRequired) { try await make(stub).refreshPlain() }
    }

    @Test
    func `should start as CodeBuddy, on by default, with its dashboard and nothing read yet`() throws {
        let stub = try StubbedProvider(providerId: "codebuddy")
        defer { stub.cleanUp() }
        let product = try make(stub)
        let account = product.defaultAccount

        #expect(account.id == "codebuddy")
        #expect(product.lineupName(of: account) == "CodeBuddy")
        #expect(product.dashboardURL(of: account)?.absoluteString == "https://www.codebuddy.cn")
        #expect(!account.isPaused)
        #expect(account.snapshot == nil)
        #expect(account.lastError == nil)
    }
}
