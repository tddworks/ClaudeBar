import DataSources
import Foundation
import Mockable
import Providers
import Quotas
import Testing

/// Anubis Router as data: the wallet's balance is money with no ceiling, in the
/// currency the wallet names; the key and its environment variable are settings.
@MainActor @Suite
struct AnubisRouterDefinitionTests {
    private func make(body: String = #"{"wallet":{"currency":"USD","balance":"25.50","credits":"50.00","consumed":"24.50","reserved":"0","requests":312}}"#,
                      status: Int = 200, environment: [String: String] = [:],
                      vault: MemoryVault = MemoryVault(["anubis-router.apiKey": "personal"]),
                      settings: InMemoryProviderSettings = InMemoryProviderSettings(), replies: [String: String]? = nil) throws -> Provider {
        let definition = try ProviderFactory.builtIn("anubis-router")
        let network = MockNetworkClient()
        given(network).request(.any).willProduce { @Sendable request in
            guard request.url?.absoluteString == "https://api.anubisrouter.com/me/credits", request.timeoutInterval == 30,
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

    private func wallet(_ balance: String, currency: String = "USD") -> String {
        "{\"wallet\":{\"currency\":\"\(currency)\",\"balance\":\(balance)}}"
    }

    @Test func `should show Anubis Router with its console, off until turned on, sending its key only to the Anubis Router API`() throws {
        let provider = try make()
        #expect(provider.id == "anubis-router")
        #expect(provider.name == "Anubis Router")
        #expect(!provider.plainIsInLineup)
        #expect(provider.definition.profile.links.dashboard == URL(string: "https://anubisrouter.com/console"))
        #expect(provider.definition.profile.look.icon == "AnubisRouterIcon")
        #expect(provider.definition.accounts?.ways == [.form])
        #expect(provider.definition.keyDestinations == ["api.anubisrouter.com"])
    }

    @Test func `should show what is left in the wallet, not what was added or spent`() async throws {
        let usage = try await make().refreshPlain()
        #expect(usage.quotas.count == 1)
        #expect(usage.quotas.first?.left == .money(Money(Decimal(string: "25.50")!, currency: "USD"), of: nil))
    }

    @Test(arguments: ["95.50", "0", "1245.67", "-0.03", "0.123456789"])
    func `should show the balance as exact money, with no ceiling, no percentage and no window`(_ amount: String) async throws {
        for value in ["\"\(amount)\"", amount] {
            let usage = try await make(body: wallet(value)).refreshPlain()
            let quota = try #require(usage.quotas.first)
            #expect(quota.quotaType == .modelSpecific("Credits"))
            #expect(quota.left == .money(Money(Decimal(string: amount)!, currency: "USD"), of: nil))
            #expect(quota.percentLeft == nil)
            #expect(quota.window == nil)
        }
    }

    @Test func `should show the balance in the currency the wallet names`() async throws {
        let usage = try await make(body: wallet("\"12.50\"", currency: "EUR")).refreshPlain()
        #expect(usage.quotas.first?.left == .money(Money(Decimal(string: "12.50")!, currency: "EUR"), of: nil))
    }

    @Test func `should say there is no usage data, never a depleted balance, when the account has no wallet`() async throws {
        let product = try make(body: #"{"wallet":null}"#)
        let account = product.defaultAccount
        await #expect(throws: UsageError.noData) { try await product.refresh(account) }
        #expect(account.snapshot == nil)
    }

    @Test func `should show an empty wallet as depleted`() async throws {
        let usage = try await make(body: wallet("\"0\"")).refreshPlain()
        #expect(usage.quotas.first?.left == .money(Money(0, currency: "USD"), of: nil))
        #expect(usage.quotas.first?.status == .depleted)
    }

    @Test(arguments: ["not JSON", "[]", "{}", #"{"wallet":{}}"#, #"{"wallet":"25.50"}"#, #"{"wallet":{"currency":"USD"}}"#,
                      #"{"wallet":{"currency":"USD","balance":"abc"}}"#, #"{"wallet":{"currency":"USD","balance":"0x10"}}"#,
                      #"{"wallet":{"currency":"USD","balance":null}}"#, #"{"wallet":{"currency":"USD","balance":true}}"#,
                      #"{"wallet":{"balance":"5"}}"#, #"{"wallet":{"currency":" ","balance":"5"}}"#])
    func `should fail at reading the answer when Anubis Router reports no readable balance`(_ body: String) async throws {
        let product = try make(body: body)
        let account = product.defaultAccount
        await #expect(throws: UsageError.self) { try await product.refresh(account) }
        #expect(account.lastFailedStep == .mapping)
    }

    @Test(arguments: [401, 403]) func `should ask to sign in again when Anubis Router refuses the key`(_ status: Int) async throws {
        await #expect(throws: UsageError.authenticationRequired) { try await make(status: status).refreshPlain() }
    }

    @Test(arguments: [429, 500]) func `should fail at fetching when Anubis Router is rate-limiting or down`(_ status: Int) async throws {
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
        let vault = MemoryVault(["anubis-router.apiKey": "personal"])
        let settings = InMemoryProviderSettings()
        let provider = try make(environment: ["ANUBIS_API_KEY": "environment"], vault: vault, settings: settings,
                                replies: ["Bearer environment": wallet("\"40\""), "Bearer work": wallet("\"7.50\"")])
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
        settings.setValue("MY_ANUBIS_KEY", "authEnvVar", forProvider: "anubis-router")
        let provider = try make(environment: ["MY_ANUBIS_KEY": "named"], vault: MemoryVault(), settings: settings,
                                replies: ["Bearer named": wallet("\"3\"")])
        #expect(try await provider.refreshPlain().quotas.first?.dollarRemaining == 3)
    }

    @Test func `should use the saved key when the environment key is blank`() async throws {
        let provider = try make(environment: ["ANUBIS_API_KEY": " \n "], replies: ["Bearer personal": wallet("\"10\"")])
        #expect(try await provider.refreshPlain().quotas.first?.dollarRemaining == 10)
    }
}
