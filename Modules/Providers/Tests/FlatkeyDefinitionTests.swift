import DataSources
import Foundation
import Mockable
import Providers
import Quotas
import Testing

/// Flatkey as data: what the account can still spend is money with no ceiling,
/// the key and its environment variable are settings.
@MainActor @Suite
struct FlatkeyDefinitionTests {
    private func make(body: String = #"{"remaining":34.18,"used":185.13}"#,
                      status: Int = 200, environment: [String: String] = [:],
                      vault: MemoryVault = MemoryVault(["flatkey.apiKey": "personal"]),
                      settings: InMemoryProviderSettings = InMemoryProviderSettings(), replies: [String: String]? = nil) throws -> Provider {
        let definition = try ProviderFactory.builtIn("flatkey")
        let network = MockNetworkClient()
        given(network).request(.any).willProduce { @Sendable request in
            guard request.url?.absoluteString == "https://router.flatkey.ai/v1/credits", request.timeoutInterval == 30,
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
                             makeTransport: { _, _, _, _ in MockRPCTransport() }, secrets: vault.scoped(to: login),
                             environment: { environment[$0] }, homeDirectory: FileManager.default.temporaryDirectory, now: { Date() })
        }, vault: vault)
    }

    private func credits(_ balance: String) -> String { "{\"remaining\":\(balance),\"used\":1}" }

    @Test func `should show Flatkey with its dashboard, off until turned on, sending its key only to the Flatkey API`() throws {
        let provider = try make()
        #expect(provider.id == "flatkey")
        #expect(provider.name == "Flatkey")
        #expect(!provider.plainIsInLineup)
        #expect(provider.definition.profile.links.dashboard == URL(string: "https://console.flatkey.ai/wallet"))
        #expect(provider.definition.profile.look.icon == "FlatkeyIcon")
        #expect(provider.definition.accounts?.ways == [.form])
        #expect(provider.definition.keyDestinations == ["router.flatkey.ai"])
    }

    @Test func `should show what is left, not what was spent, from the response Flatkey documents`() async throws {
        let usage = try await make().refreshPlain()
        #expect(usage.quotas.first?.left == .money(Money(Decimal(string: "34.18")!, currency: "USD"), of: nil))
    }

    @Test func `should show the wallet and the plan together when the account has a monthly plan`() async throws {
        let body = #"{"remaining":44.18,"used":185.13,"wallet":34.18,"plan":{"remaining":10,"total":30}}"#
        let usage = try await make(body: body).refreshPlain()
        #expect(usage.quotas.count == 1)
        #expect(usage.quotas.first?.left == .money(Money(Decimal(string: "44.18")!, currency: "USD"), of: nil))
    }

    @Test(arguments: ["95.50", "0", "1245.67", "-1.25", "0.123456789"])
    func `should show the credit balance as exact dollars, with no ceiling, no percentage and no window`(_ amount: String) async throws {
        for value in [amount, "\"\(amount)\""] {
            let usage = try await make(body: credits(value)).refreshPlain()
            let quota = try #require(usage.quotas.first)
            #expect(quota.quotaType == .modelSpecific("Credits"))
            #expect(quota.left == .money(Money(Decimal(string: amount)!, currency: "USD"), of: nil))
            #expect(quota.percentLeft == nil)
            #expect(quota.window == nil)
        }
    }

    @Test(arguments: ["not JSON", "{}", #"{"remaining":"abc"}"#, #"{"remaining":"0x10"}"#, #"{"remaining":null}"#, #"{"remaining":true}"#,
                      #"{"balance":5}"#, #"{"used":5,"wallet":5}"#])
    func `should fail at reading the answer when Flatkey reports no readable balance`(_ body: String) async throws {
        let product = try make(body: body)
        let account = product.defaultAccount
        await #expect(throws: UsageError.self) { try await product.refresh(account) }
        #expect(account.lastFailedStep == .mapping)
    }

    @Test(arguments: [401, 403]) func `should ask to sign in again when Flatkey refuses the key`(_ status: Int) async throws {
        await #expect(throws: UsageError.authenticationRequired) { try await make(status: status).refreshPlain() }
    }

    @Test(arguments: [429, 500]) func `should fail at fetching when Flatkey is rate-limiting or down`(_ status: Int) async throws {
        let product = try make(status: status)
        let account = product.defaultAccount
        await #expect(throws: UsageError.self) { try await product.refresh(account) }
        #expect(account.lastFailedStep == .fetch)
    }

    @Test func `should be unavailable and ask for a key when none is saved or set`() async throws {
        let product = try make(vault: MemoryVault())
        let account = product.defaultAccount
        #expect(await product.isAvailable(account) == false)
        await #expect(throws: UsageError.authenticationRequired) { try await product.refresh(account) }
    }

    @Test func `should use the environment key for the default login and each added login's own saved key`() async throws {
        let vault = MemoryVault(["flatkey.apiKey": "personal"])
        let settings = InMemoryProviderSettings()
        let provider = try make(environment: ["FLATKEY_API_KEY": "environment"], vault: vault, settings: settings,
                                replies: ["Bearer environment": credits("40"), "Bearer work": credits("\"7.50\"")])
        let work = try provider.accounts.add(filling: ["apiKey": "work"])
        #expect(!work.isPaused)
        #expect(try await provider.refreshPlain().quotas.first?.dollarRemaining == 40)
        #expect(try await provider.refresh(work).quotas.first?.dollarRemaining == Decimal(string: "7.50"))
        #expect(settings.accounts(forProvider: provider.id).first?.probeConfig["apiKey"] == nil)
        vault.secrets["\(work.id).apiKey"] = nil
        await #expect(throws: UsageError.authenticationRequired) { try await provider.refresh(work) }
    }

    @Test func `should use the key from the environment variable the person named`() async throws {
        let settings = InMemoryProviderSettings()
        settings.setValue("MY_FLATKEY_KEY", "authEnvVar", forProvider: "flatkey")
        let provider = try make(environment: ["MY_FLATKEY_KEY": "named"], vault: MemoryVault(), settings: settings,
                                replies: ["Bearer named": credits("3")])
        #expect(try await provider.refreshPlain().quotas.first?.dollarRemaining == 3)
    }

    @Test func `should use the saved key when the environment key is blank`() async throws {
        let provider = try make(environment: ["FLATKEY_API_KEY": " \n "], replies: ["Bearer personal": credits("10")])
        #expect(try await provider.refreshPlain().quotas.first?.dollarRemaining == 10)
    }
}
