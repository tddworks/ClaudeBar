import DataSources
import Foundation
import Mockable
import Providers
import Quotas
import Testing

/// Impact Relay as data: the balance new requests can use is money with no ceiling,
/// the key and its environment variable are settings.
@MainActor @Suite
struct ImpactRelayDefinitionTests {
    private func make(body: String = #"{"currency":"USD","account":{"id":"00000000-0000-0000-0000-000000000000","email":"someone@example.com","name":"Someone"},"plan_type":"unknown","plan_credits":null,"credits":{"has_credits":true,"unlimited":false,"balance":"12.658417","reserved":"0.428919","total":"13.087336"},"rate_limit":{"allowed":true,"limit_reached":false,"primary_window":{"used_percent":1,"limit_window_seconds":2592000,"reset_at":1798761600},"secondary_window":null},"rate_limit_name":"Impact USD"}"#,
                      status: Int = 200, environment: [String: String] = [:],
                      vault: MemoryVault = MemoryVault(["impact-relay.apiKey": "personal"]),
                      settings: InMemoryProviderSettings = InMemoryProviderSettings(), replies: [String: String]? = nil) throws -> Provider {
        let definition = try ProviderFactory.builtIn("impact-relay")
        let network = MockNetworkClient()
        given(network).request(.any).willProduce { @Sendable request in
            guard request.url?.absoluteString == "https://api.impact-relay.com/v1/usage", request.timeoutInterval == 30,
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

    private func credits(_ balance: String) -> String { "{\"currency\":\"USD\",\"credits\":{\"balance\":\(balance)}}" }

    @Test func `should show Impact Relay with its dashboard, off until turned on, sending its key only to the Impact Relay API`() throws {
        let provider = try make()
        #expect(provider.id == "impact-relay")
        #expect(provider.name == "Impact Relay")
        #expect(!provider.plainIsInLineup)
        #expect(provider.definition.profile.links.dashboard == URL(string: "https://impact-relay.com/billing"))
        #expect(provider.definition.profile.look.icon == "ImpactRelayIcon")
        #expect(provider.definition.accounts?.ways == [.form])
        #expect(provider.definition.keyDestinations == ["api.impact-relay.com"])
    }

    @Test func `should show what new requests can use, not the total, from the response Impact Relay really sends`() async throws {
        let usage = try await make().refreshPlain()
        #expect(usage.quotas.first?.left == .money(Money(Decimal(string: "12.658417")!, currency: "USD"), of: nil))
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

    @Test(arguments: ["not JSON", "{}", #"{"credits":{}}"#, #"{"credits":{"balance":"abc"}}"#, #"{"credits":{"balance":"0x10"}}"#,
                      #"{"credits":{"balance":null}}"#, #"{"credits":{"balance":true}}"#, #"{"balance":5}"#, #"{"credits":{"total":"5","reserved":"0"}}"#])
    func `should fail at reading the answer when Impact Relay reports no readable balance`(_ body: String) async throws {
        let product = try make(body: body)
        let account = product.defaultAccount
        await #expect(throws: UsageError.self) { try await product.refresh(account) }
        #expect(account.lastFailedStep == .mapping)
    }

    @Test(arguments: [401, 403]) func `should ask to sign in again when Impact Relay refuses the key`(_ status: Int) async throws {
        await #expect(throws: UsageError.authenticationRequired) { try await make(status: status).refreshPlain() }
    }

    @Test(arguments: [429, 500]) func `should fail at fetching when Impact Relay is rate-limiting or down`(_ status: Int) async throws {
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
        let vault = MemoryVault(["impact-relay.apiKey": "personal"])
        let settings = InMemoryProviderSettings()
        let provider = try make(environment: ["IMPACT_API_KEY": "environment"], vault: vault, settings: settings,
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
        settings.setValue("MY_IMPACT_KEY", "authEnvVar", forProvider: "impact-relay")
        let provider = try make(environment: ["MY_IMPACT_KEY": "named"], vault: MemoryVault(), settings: settings,
                                replies: ["Bearer named": credits("3")])
        #expect(try await provider.refreshPlain().quotas.first?.dollarRemaining == 3)
    }

    @Test func `should use the saved key when the environment key is blank`() async throws {
        let provider = try make(environment: ["IMPACT_API_KEY": " \n "], replies: ["Bearer personal": credits("10")])
        #expect(try await provider.refreshPlain().quotas.first?.dollarRemaining == 10)
    }
}
