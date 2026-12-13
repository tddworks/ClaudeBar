import DataSources
import Foundation
import Mockable
import Providers
import Quotas
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// *REGION*, *API KEY*, *CLI DATA FOLDER* on a provider no vendor ships: one
/// form, two scopes, filled into each login's data sources.
@MainActor
@Suite
struct ProviderSettingsTests {
    private static let acme = """
    {"profile":{"id":"acme","name":"Acme","links":{"dashboard":"https://console.{{setting.region.site}}/usage"}},
     "settings":[
       {"id":"region","label":"Region","scope":"account","default":"china",
        "kind":{"choice":[{"id":"china","label":"China","site":"acme.cn"},
                          {"id":"international","label":"International","site":"acme.com"}]}},
       {"id":"apiKey","label":"API key","scope":"account","kind":"secret"},
       {"id":"home","label":"CLI data folder","scope":"account","default":"/Users/me/.acme","kind":{"path":{"mustExist":true}}}],
     "dataSources":[{"kind":"api","credential":{"setting":"apiKey"},
       "fetch":{"http":{"url":"https://api.{{setting.region.site}}/usage","headers":{"Authorization":"Bearer {{token}}"}}},
       "mapping":{"json":{"quotas":[{"kind":"weekly","usedPercent":"used"}]}}}],
     "defaultDataSource":"api"}
    """

    private let sent = Requests()
    private let settings = InMemoryProviderSettings()
    private let vault = MemoryVault()

    private func provider(paths: FakePaths = FakePaths(folders: ["/Users/me/.acme", "/Users/me/.acme-work"])) throws -> Provider {
        let definition = try ProviderDefinition.parse(Data(Self.acme.utf8))
        let network = MockNetworkClient()
        let sent = self.sent
        given(network).request(.any).willProduce { @Sendable request in
            sent.record(request)
            return (Data(#"{"used":10}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let vault = self.vault
        return Provider(
            definition: definition,
            settings: settings,
            accounts: settings.accounts(forProvider: "acme"),
            makeDataSource: { source, login in
                DataSources.make(source, providerId: "acme", cliExecutor: MockCLIExecutor(), network: network,
                                 makeTransport: { _, _, _, _ in MockRPCTransport() }, secrets: vault.scoped(to: login),
                                 environment: { _ in nil }, homeDirectory: FileManager.default.temporaryDirectory, now: { Date() })
            },
            vault: vault,
            paths: paths
        )
    }

    @Test
    func `should ask the default region when nothing is chosen`() async throws {
        let acme = try provider()
        try acme.configuration.set("apiKey", to: "sk-default")

        _ = try await acme.refresh(acme.defaultAccount)

        #expect(sent.hosts == ["api.acme.cn"])
    }

    @Test
    func `should ask the new region and open its dashboard once the region is changed`() async throws {
        let acme = try provider()
        try acme.configuration.set("apiKey", to: "sk-default")
        try acme.configuration.set("region", to: "international")

        _ = try await acme.refresh(acme.defaultAccount)

        #expect(sent.hosts == ["api.acme.com"])
        #expect(settings.value("region", forProvider: "acme") == "international")
        #expect(acme.plainDashboardURL == URL(string: "https://console.acme.com/usage"))
    }

    @Test
    func `should use an added login's own region and key over the provider's, never keeping the key in plain settings`() async throws {
        let acme = try provider()
        let work = try acme.accounts.add(filling: ["region": "international", "apiKey": "sk-work", "home": "/Users/me/.acme-work"])

        _ = try await acme.refresh(work)

        #expect(sent.hosts == ["api.acme.com"])
        #expect(sent.authorizations == ["Bearer sk-work"])
        #expect(acme.dashboardURL(of: work) == URL(string: "https://console.acme.com/usage"))
        #expect(work.values["apiKey"] == nil)
    }

    @Test
    func `should forget the default login's key when a provider without a CLI removes it`() async throws {
        let acme = try provider()
        try acme.configuration.set("apiKey", to: "sk-default")
        acme.accounts.rename(acme.defaultAccount, to: "Mine")
        _ = try await acme.refresh(acme.defaultAccount)

        #expect(acme.accounts.canRemove(acme.defaultAccount))

        acme.accounts.remove(acme.defaultAccount)

        #expect(acme.accounts.count == 1)
        #expect(acme.defaultAccount.isDefault)
        #expect(acme.defaultAccount.label.isEmpty)
        #expect(acme.defaultAccount.snapshot == nil)
        #expect(settings.defaultAccountLabel(forProvider: "acme") == nil)
        #expect(vault.secrets["acme.apiKey"] == nil)
        #expect(settings.value("apiKey", forProvider: "acme") == nil)
    }

    @Test
    func `should promote the first added login when a provider without a CLI removes its default beside others`() async throws {
        let acme = try provider()
        try acme.configuration.set("apiKey", to: "sk-default")
        let work = try acme.accounts.add(filling: ["region": "international", "apiKey": "sk-work", "home": "/Users/me/.acme-work"])
        acme.accounts.rename(work, to: "work")

        let promoted = acme.accounts.remove(acme.defaultAccount)

        // The added login becomes the product's own: one default login, the row gone.
        let takenOver = try #require(promoted)
        #expect(acme.accounts.count == 1)
        #expect(takenOver.isDefault)
        #expect(takenOver.id == "acme")
        #expect(takenOver.accountId == "default")
        #expect(takenOver.displayName == "work")
        #expect(settings.defaultAccountLabel(forProvider: "acme") == "work")
        // Its key is the product's key now; the old corners are gone. A
        // secret is never in the saved settings — only in the vault.
        #expect(settings.value("apiKey", forProvider: "acme") == nil)
        #expect(vault.secrets["acme.apiKey"] == "sk-work")
        #expect(vault.secrets["acme.\(work.accountId).apiKey"] == nil)
        #expect(settings.value("region", forProvider: "acme") == "international")

        // A refresh runs with the promoted key.
        sent.reset()
        _ = try await acme.refresh(takenOver)
        #expect(sent.authorizations == ["Bearer sk-work"])
    }

    @Test
    func `should keep the promoted login after a relaunch when a provider without a CLI removes its default`() async throws {
        let acme = try provider()
        try acme.configuration.set("apiKey", to: "sk-default")
        let work = try acme.accounts.add(filling: ["region": "china", "apiKey": "sk-work", "home": "/Users/me/.acme-work"])
        work.pause()

        _ = acme.accounts.remove(acme.defaultAccount)

        #expect(acme.accounts.plain.isPaused)
        #expect(settings.accounts(forProvider: "acme").isEmpty)

        let relaunched = try provider()
        #expect(relaunched.accounts.count == 1)
        #expect(relaunched.defaultAccount.isDefault)
        #expect(relaunched.defaultAccount.isPaused)
        #expect(relaunched.hasKey(for: "api"))
    }

    @Test
    func `should keep the promoted login's pause when it becomes the default`() async throws {
        let acme = try provider()
        let work = try acme.accounts.add(filling: ["region": "china", "apiKey": "sk-work", "home": "/Users/me/.acme-work"])
        work.pause()

        let promoted = try #require(acme.accounts.remove(acme.defaultAccount))

        #expect(promoted.isPaused)
    }

    @Test
    func `should tell a key is saved without ever showing it`() throws {
        let acme = try provider()
        let key = try #require(acme.definition.setting("apiKey"))
        #expect(acme.configuration.hasSaved(key, for: acme.defaultAccount) == false)

        try acme.configuration.set("apiKey", to: "sk-default")
        #expect(acme.configuration.hasSaved(key, for: acme.defaultAccount))
        #expect(acme.configuration.value(of: key, for: acme.defaultAccount) == nil)

        try acme.configuration.set("apiKey", to: nil)
        #expect(acme.configuration.hasSaved(key, for: acme.defaultAccount) == false)
    }

    @Test
    func `should refuse a region that is not one of its options`() throws {
        let acme = try provider()
        #expect(throws: UsageError.executionFailed("Choose a Region from the list.")) {
            try acme.accounts.add(filling: ["region": "mars", "apiKey": "sk", "home": "/Users/me/.acme-work"])
        }
        #expect(throws: UsageError.executionFailed("Choose a Region from the list.")) { try acme.configuration.set("region", to: "mars") }
    }

    @Test
    func `should refuse a folder another login already uses, the default login's included`() throws {
        let acme = try provider()
        #expect(throws: UsageError.self) {
            try acme.accounts.add(filling: ["apiKey": "sk", "home": "/Users/me/.acme"])
        }
        _ = try acme.accounts.add(filling: ["apiKey": "sk", "home": "/Users/me/.acme-work"])
        #expect(throws: UsageError.self) {
            try acme.accounts.add(filling: ["apiKey": "sk-2", "home": "/Users/me/.acme-work"])
        }
        #expect(acme.accounts.count == 2)
    }

    @Test
    func `should add no login when the Keychain does not keep its key`() throws {
        let acme = try providerWith(vault: RefusingVault())
        #expect(throws: UsageError.executionFailed("ClaudeBar couldn't keep this key securely. The account wasn't added.")) {
            try acme.accounts.add(filling: ["apiKey": "sk", "home": "/Users/me/.acme-work"])
        }
        #expect(acme.accounts.count == 1)
    }

    @Test
    func `should keep the old key when the Keychain will not replace it`() throws {
        let vault = ReplacementRefusingVault(["acme.apiKey": "sk-old"])
        let acme = try providerWith(vault: vault)

        #expect(throws: UsageError.self) { try acme.configuration.set("apiKey", to: "sk-new") }

        #expect(vault.secret("apiKey", provider: "acme") == "sk-old")
    }

    @Test
    func `should refuse a provider that declares a setting both for itself and in its login form`() {
        let json = Self.acme.replacingOccurrences(of: #""defaultDataSource":"api"}"#,
            with: #""defaultDataSource":"api","accounts":{"form":[{"id":"region","label":"Region","choices":["x"]}]}}"#)
        #expect(throws: DecodingError.self) { try ProviderDefinition.parse(Data(json.utf8)) }
    }

    private func providerWith(vault: any SecretVault) throws -> Provider {
        Provider(definition: try ProviderDefinition.parse(Data(Self.acme.utf8)), settings: settings,
                 makeDataSource: { source, _ in DataSources.make(source, providerId: "acme") },
                 vault: vault, paths: FakePaths(folders: ["/Users/me/.acme-work"]))
    }

    @Test
    func `should show in Settings the address the default login asks, in its chosen region`() throws {
        let acme = try provider()
        try acme.configuration.set("region", to: "international")

        guard case .http(let request)? = acme.configuration.definitionAsRun.dataSource("api")?.fetch else {
            Issue.record("Expected an http fetch")
            return
        }
        #expect(request.url == "https://api.acme.com/usage")
    }

    @Test
    func `should show in Settings only the settings the default login uses`() throws {
        let json = #"""
        {"profile":{"id":"tool","name":"Tool"},"cli":"tool","defaultDataSource":"cli",
         "settings":[{"id":"home","label":"Home","scope":"account","kind":"path"},
                     {"id":"envVar","label":"Env","default":"TOOL_KEY"}],
         "dataSources":[{"kind":"cli","credential":{"environment":"{{setting.envVar}}"},
           "fetch":{"command":{"cli":"tool"}},"mapping":{"json":{"quotas":[]}}}],
         "accounts":{"patch":{"cli":{"fetch":{"command":{"environment":{"set":{"HOME":"{{account.home}}"}}}}}}}}
        """#
        let definition = try ProviderDefinition.parse(Data(json.utf8))
        #expect(definition.defaultLoginSettings.map(\.id) == ["envVar"])
        #expect(try ProviderDefinition.parse(Data(Self.acme.utf8)).defaultLoginSettings.map(\.id) == ["region", "apiKey"])
    }

    @Test
    func `should list on import every host a key may be sent to, one per region`() throws {
        let definition = try ProviderDefinition.parse(Data(Self.acme.utf8))
        #expect(definition.keyDestinations == ["api.acme.cn", "api.acme.com"])
    }
}

/// A vault that seems to save and keeps nothing — an ad-hoc build's Keychain.
final class RefusingVault: SecretVault, @unchecked Sendable {
    func secret(_ name: String, provider: String) -> String? { nil }
    func save(_ value: String, _ name: String, provider: String) {}
    @discardableResult func delete(_ name: String, provider: String) -> Bool { false }
}

/// A Keychain that keeps a key once, then seems to take a new value but
/// overwrites it with garbage — a replacement that doesn't read back.
private final class ReplacementRefusingVault: SecretVault, @unchecked Sendable {
    var secrets: [String: String]
    init(_ secrets: [String: String]) { self.secrets = secrets }
    func secret(_ name: String, provider: String) -> String? { secrets["\(provider).\(name)"] }
    func save(_ value: String, _ name: String, provider: String) {
        let key = "\(provider).\(name)"
        secrets[key] = secrets[key] == nil ? value : "corrupted"
    }
    @discardableResult func delete(_ name: String, provider: String) -> Bool { secrets.removeValue(forKey: "\(provider).\(name)") != nil }
}

/// What a stubbed network was sent, in order.
private final class Requests: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URLRequest] = []

    func record(_ request: URLRequest) { lock.withLock { requests.append(request) } }
    var hosts: [String] { lock.withLock { requests.compactMap { $0.url?.host } } }
    var authorizations: [String] { lock.withLock { requests.compactMap { $0.value(forHTTPHeaderField: "Authorization") } } }
    func reset() { lock.withLock { requests.removeAll() } }
}
