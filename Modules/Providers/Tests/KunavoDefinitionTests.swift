import DataSources
import Foundation
import Mockable
import Providers
import Quotas
import Testing

/// A wallet and three spending ceilings have different owners. The answers are
/// reduced to the relevant fields from the balance route on a local test database.
@MainActor @Suite
struct KunavoDefinitionTests {
    private func make(body: String = #"{"object":"balance","available_usd":12.5}"#,
                      status: Int = 200, environment: [String: String] = [:],
                      vault: MemoryVault = MemoryVault(["kunavo.apiKey": "personal"]),
                      settings: InMemoryProviderSettings = InMemoryProviderSettings(), replies: [String: String]? = nil) throws -> Provider {
        let definition = try ProviderFactory.builtIn("kunavo")
        let network = MockNetworkClient()
        given(network).request(.any).willProduce { @Sendable request in
            guard request.httpMethod == "GET", request.url?.absoluteString == "https://api.kunavo.com/v1/balance", request.timeoutInterval == 30,
                  request.value(forHTTPHeaderField: "Accept") == "application/json" else { return (Data(), StubbedProvider.response(400)) }
            if let replies {
                guard let response = replies[request.value(forHTTPHeaderField: "Authorization") ?? ""] else {
                    return (Data(), StubbedProvider.response(401))
                }
                return (Data(response.utf8), StubbedProvider.response(200))
            }
            return (Data(body.utf8), StubbedProvider.response(status))
        }
        return Provider(definition: definition, settings: settings, accounts: settings.accounts(forProvider: definition.id),
                        makeDataSource: { source, login in
            DataSources.make(source, providerId: definition.id, cliExecutor: MockCLIExecutor(), network: network,
                             makeTransport: { _, _, _, _ in MockRPCTransport() }, scripts: ProviderFactory.builtInScripts,
                             secrets: vault.scoped(to: login),
                             environment: { environment[$0] }, homeDirectory: FileManager.default.temporaryDirectory, now: { Date() })
        }, vault: vault)
    }

    @Test func `should show Kunavo with its dashboard, off until turned on, sending its key only to the Kunavo API`() throws {
        let provider = try make()
        #expect(provider.id == "kunavo")
        #expect(provider.name == "Kunavo")
        #expect(!provider.plainIsInLineup)
        #expect(provider.definition.profile.links.dashboard == URL(string: "https://kunavo.com/app/billing"))
        #expect(provider.definition.profile.look.icon == "KunavoIcon")
        #expect(provider.definition.accounts?.ways == [.form])
        #expect(provider.definition.keyDestinations == ["api.kunavo.com"])
    }

    @Test func `should show the wallet after holds without inventing a monthly ceiling`() async throws {
        let body = #"{"object":"balance","balance_usd":5,"reserved_usd":3.52,"available_usd":1.48,"api_key":{"monthly_limit":null,"group_monthly_limit":null},"account":{"monthly_cap":null}}"#
        let usage = try await make(body: body).refreshPlain()
        #expect(usage.quotas.count == 1)
        let wallet = try #require(usage.quotas.first)
        #expect(wallet.quotaType == .modelSpecific("Available"))
        #expect(wallet.left == .money(Money(Decimal(string: "1.48")!, currency: "USD"), of: nil))
        #expect(wallet.percentLeft == nil)
        #expect(wallet.resetsAt == nil)
    }

    @Test func `should keep key, group and account limits separate from the wallet`() async throws {
        let body = """
        {
          "object":"balance","balance_usd":8.5,"reserved_usd":1.25,"available_usd":7.25,
          "api_key":{
            "monthly_limit":{"limit_usd":5,"spent_usd":0,"remaining_usd":5,"resets_at":"2027-01-01T00:00:00.000Z"},
            "group_monthly_limit":{"limit_usd":2,"spent_usd":0,"remaining_usd":2,"resets_at":"2027-01-01T00:00:00.000Z"}
          },
          "account":{"monthly_cap":{"limit_usd":18,"spent_usd":0,"remaining_usd":18,"resets_at":"2027-01-01T00:00:00.000Z"}}
        }
        """
        let usage = try await make(body: body).refreshPlain()
        #expect(usage.quotas.map(\.quotaType) == [.modelSpecific("Available"), .modelSpecific("Key monthly"),
                                                 .modelSpecific("Group monthly"), .modelSpecific("Account monthly")])
        #expect(usage.quotas.first?.dollarRemaining == Decimal(string: "7.25"))
        #expect(usage.quotas.dropFirst().compactMap(\.dollarCap) == [5, 2, 18])
        #expect(usage.quotas.dropFirst().compactMap(\.dollarRemaining) == [5, 2, 18])
        #expect(usage.quotas.dropFirst().allSatisfy { $0.resetsAt == Date(timeIntervalSince1970: 1798761600) })
    }

    @Test func `should use what remains of a partially used monthly cap`() async throws {
        let body = #"{"object":"balance","available_usd":500,"account":{"monthly_cap":{"limit_usd":200,"spent_usd":150,"remaining_usd":50}}}"#
        let usage = try await make(body: body).refreshPlain()
        #expect(usage.quotas.count == 2)
        #expect(usage.quotas.last?.left == .money(Money(50, currency: "USD"), of: Money(200, currency: "USD")))
    }

    @Test func `should show a key with a zero limit as depleted even with a funded wallet`() async throws {
        let body = #"{"object":"balance","available_usd":100,"api_key":{"monthly_limit":{"limit_usd":0,"spent_usd":0,"remaining_usd":0}}}"#
        let usage = try await make(body: body).refreshPlain()
        #expect(usage.quotas.count == 2)
        #expect(usage.quotas.last?.dollarRemaining == 0)
        let paused = try #require(usage.quotas.last)
        #expect(paused.quotaType == .modelSpecific("Key monthly"))
        #expect(paused.left == .money(Money(0, currency: "USD"), of: Money(0, currency: "USD")))
        #expect(paused.percentLeft == 0)
        #expect(usage.lowestQuota == paused)
        #expect(paused.status(under: .absolute) == .depleted)
        #expect(paused.status(under: .paceAware) == .depleted)
    }

    @Test(arguments: ["", #""available_usd":null,"#, #""available_usd":"invalid","#, #""available_usd":false,"#])
    func `should reject a budget without a readable wallet`(_ field: String) async throws {
        let body = #"{"object":"balance",\#(field)"account":{"monthly_cap":{"limit_usd":9,"remaining_usd":7}}}"#
        let provider = try make(body: body)
        await #expect(throws: UsageError.self) { try await provider.refreshPlain() }
        #expect(provider.defaultAccount.lastFailedStep == .mapping)
    }

    @Test(arguments: [#"{"limit_usd":1,"remaining_usd":2}"#, #"{"limit_usd":2,"remaining_usd":null}"#,
                      #"{"limit_usd":2,"remaining_usd":1,"resets_at":"bad"}"#])
    func `should reject malformed monthly limits`(_ cap: String) async throws {
        let body = #"{"object":"balance","available_usd":8,"account":{"monthly_cap":\#(cap)}}"#
        let provider = try make(body: body)
        await #expect(throws: UsageError.self) { try await provider.refreshPlain() }
        #expect(provider.defaultAccount.lastFailedStep == .mapping)
    }

    @Test func `should keep the wallet at zero when overdrawn`() async throws {
        let usage = try await make(body: #"{"object":"balance","balance_usd":-1,"available_usd":0}"#).refreshPlain()
        #expect(usage.quotas.first?.dollarRemaining == 0)
    }

    @Test(arguments: ["not JSON", "{}", #"{"balance_usd":10}"#, #"{"available_usd":null}"#, #"{"available_usd":true}"#])
    func `should refuse an unreadable balance instead of falling back to the gross amount`(_ body: String) async throws {
        let provider = try make(body: body)
        await #expect(throws: UsageError.self) { try await provider.refreshPlain() }
        #expect(provider.defaultAccount.lastFailedStep == .mapping)
    }

    @Test func `should ask for a key when it has been revoked`() async throws {
        await #expect(throws: UsageError.authenticationRequired) { try await make(status: 401).refreshPlain() }
    }

    @Test func `should distinguish an IP restriction from a bad key`() async throws {
        await #expect(throws: UsageError.executionFailed("Access denied. Check the key’s IP allowlist in Kunavo.")) {
            try await make(status: 403).refreshPlain()
        }
    }

    @Test func `should surface a failed wallet lookup as a fetch error`() async throws {
        let provider = try make(status: 500)
        await #expect(throws: UsageError.self) { try await provider.refreshPlain() }
        #expect(provider.defaultAccount.lastFailedStep == .fetch)
    }

    private func wallet(_ available: Int) -> String { #"{"object":"balance","available_usd":\#(available)}"# }

    @Test func `should be unavailable and ask for a key when none is saved or set`() async throws {
        let product = try make(vault: MemoryVault())
        let account = product.defaultAccount
        #expect(await product.isAvailable(account) == false)
        await #expect(throws: UsageError.authenticationRequired) { try await product.refresh(account) }
    }

    @Test func `should use the environment key for the default login and each added login's own saved key`() async throws {
        let vault = MemoryVault(["kunavo.apiKey": "personal"])
        let settings = InMemoryProviderSettings()
        let provider = try make(environment: ["KUNAVO_API_KEY": "environment"], vault: vault, settings: settings,
                                replies: ["Bearer environment": wallet(40), "Bearer work": wallet(7)])
        let work = try provider.accounts.add(filling: ["apiKey": "work"])
        #expect(!work.isPaused)
        #expect(try await provider.refreshPlain().quotas.first?.dollarRemaining == 40)
        #expect(try await provider.refresh(work).quotas.first?.dollarRemaining == 7)
        #expect(settings.accounts(forProvider: provider.id).first?.probeConfig["apiKey"] == nil)
        vault.secrets["\(work.id).apiKey"] = nil
        await #expect(throws: UsageError.authenticationRequired) { try await provider.refresh(work) }
    }

    @Test func `should use the key from the environment variable the person named`() async throws {
        let settings = InMemoryProviderSettings()
        settings.setValue("MY_KUNAVO_KEY", "authEnvVar", forProvider: "kunavo")
        let provider = try make(environment: ["MY_KUNAVO_KEY": "named"], vault: MemoryVault(), settings: settings,
                                replies: ["Bearer named": wallet(3)])
        #expect(try await provider.refreshPlain().quotas.first?.dollarRemaining == 3)
    }

    @Test func `should use the saved key when the environment key is blank`() async throws {
        let provider = try make(environment: ["KUNAVO_API_KEY": " \n "], replies: ["Bearer personal": wallet(10)])
        #expect(try await provider.refreshPlain().quotas.first?.dollarRemaining == 10)
    }
}
