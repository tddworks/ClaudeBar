import DataSources
import Quotas
import Foundation
import Mockable
import Providers
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Runs `claude.json`'s real data sources — and the JavaScript its mappings
/// name — over stubbed connections and a temporary home directory. What the
/// old `ClaudeUsageProbe` / `ClaudeAPIUsageProbe` tests pinned is pinned here
/// against the definition and its scripts.
struct ClaudeHarness {
    let home: URL
    let network = MockNetworkClient()
    let cli = MockCLIExecutor()
    var environment: [String: String] = [:]
    var loginShell: (@Sendable (String) -> String?)?
    /// What `security find-generic-password … -w` answers, if anything.
    var keychainPassword: String?
    /// Optional custom Keychain store for tests that distinguish service names or check writes.
    var keychain: (any KeychainItems)?
    var now: Date = Date()
    /// For a test in which time passes; otherwise the clock stands at `now`.
    var clock: (@Sendable () -> Date)?

    init() throws {
        home = FileManager.default.temporaryDirectory
            .appendingPathComponent("claude-harness-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: home)
    }

    // MARK: - Data sources

    /// One of `claude.json`'s data sources: `cli`, `cliCost` or `api`.
    func dataSource(_ kind: String) throws -> DataSource {
        let definition = try ProviderFactory.builtIn("claude")
        guard let source = try definition.asDefaultAccount(kind) else { throw DefinitionError.unknownDataSource("claude", kind) }
        return make(source)
    }

    /// A `Provider` built from `claude.json` over these connections.
    @MainActor
    func provider(
        settings: any MultiAccountSettingsRepository = InMemoryProviderSettings(),
        accounts: [ProviderAccountConfig] = [],
        guestPasses: GuestPasses? = nil
    ) throws -> Provider {
        let definition = try ProviderFactory.builtIn("claude")
        return Provider(
            definition: definition,
            settings: settings,
            accounts: accounts,
            makeDataSource: make,
            guestPasses: guestPasses
        )
    }

    private func make(_ source: DataSourceDefinition) -> DataSource {
        let environment = self.environment
        let loginShell = self.loginShell
        let password = keychainPassword
        let keychain = self.keychain ?? StubKeychain { _, _ in password }
        let now = self.now
        let clock = self.clock ?? { now }
        return DataSources.make(
            source,
            providerId: "claude",
            cliExecutor: cli,
            network: network,
            makeTransport: { _, _, _, _ in MockRPCTransport() },
            keychain: keychain,
            scripts: ProviderFactory.builtInScripts,
            loginShell: loginShell,
            environment: { environment[$0] },
            homeDirectory: home,
            now: clock
        )
    }

    // MARK: - Reading screens and responses

    /// The `/usage` screen through `claude-usage-screen.js`. Throws the
    /// `UsageError` the screen means, as the old probe did.
    func readUsageScreen(_ screen: String) throws -> UsageSnapshot {
        try unwrapped { try dataSource("cli").read(Response(text: screen)) }
    }

    /// The `/cost` screen through `claude-cost-screen.js`.
    func readCostScreen(_ screen: String) throws -> UsageSnapshot {
        try unwrapped { try dataSource("cliCost").read(Response(text: screen)) }
    }

    /// A usage body read with a valid credentials file whose plan is
    /// `subscriptionType` (and `rateLimitTier`, which tells Ultra from Max),
    /// through claude.json's JSON mapping. Throws the `UsageError` the old probe threw.
    func readAPIResponse(_ json: String, subscriptionType: String? = nil, rateLimitTier: String? = nil) async throws -> UsageSnapshot {
        try writeCredentials(subscriptionType: subscriptionType, extra: rateLimitTier.map { ["rateLimitTier": $0] } ?? [:])
        let network = MockNetworkClient()
        given(network).request(.any).willReturn((Data(json.utf8), Self.response(200)))
        let definition = try ProviderFactory.builtIn("claude")
        let now = self.now
        let source = DataSources.make(
            try definition.asDefaultAccount("api")!,
            providerId: "claude",
            cliExecutor: cli,
            network: network,
            makeTransport: { _, _, _, _ in MockRPCTransport() },
            scripts: ProviderFactory.builtInScripts,
            environment: { _ in nil },
            homeDirectory: home,
            now: { now }
        )
        return try await fetchUsage(source)
    }

    /// `fetchUsage()`, throwing the `UsageError` inside a `DataSourceError`.
    func fetchUsage(_ source: DataSource) async throws -> UsageSnapshot {
        do {
            return try await source.fetchUsage()
        } catch let failure as DataSourceError {
            throw failure.reason
        }
    }

    private func unwrapped(_ read: () throws -> UsageSnapshot) throws -> UsageSnapshot {
        do {
            return try read()
        } catch let failure as DataSourceError {
            throw failure.reason
        }
    }

    // MARK: - Files

    /// `~/.claude.json` with the account fields the CLI data source reads.
    func writeClaudeConfig(email: String? = nil, organization: String? = nil, billingType: String? = nil, extra: [String: Any] = [:]) throws {
        var account: [String: Any] = [:]
        if let email { account["emailAddress"] = email }
        if let organization { account.merge(Self.organization(organization)) { _, new in new } }
        if let billingType { account["billingType"] = billingType }
        var config = extra
        if !account.isEmpty { config["oauthAccount"] = account }
        try JSONSerialization.data(withJSONObject: config).write(to: home.appendingPathComponent(".claude.json"))
    }

    func readClaudeConfig() throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(contentsOf: home.appendingPathComponent(".claude.json"))) as? [String: Any] ?? [:]
    }

    /// `~/.claude/.credentials.json`.
    func writeCredentials(
        accessToken: String = "test-access-token",
        refreshToken: String? = "test-refresh-token",
        expiresAt: Double? = Date().addingTimeInterval(3600).timeIntervalSince1970 * 1000,
        subscriptionType: String? = nil,
        extra: [String: Any] = [:]
    ) throws {
        let directory = home.appendingPathComponent(".claude", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var oauth: [String: Any] = extra
        oauth["accessToken"] = accessToken
        if let refreshToken { oauth["refreshToken"] = refreshToken }
        if let expiresAt { oauth["expiresAt"] = expiresAt }
        if let subscriptionType { oauth["subscriptionType"] = subscriptionType }
        try JSONSerialization.data(withJSONObject: ["claudeAiOauth": oauth])
            .write(to: directory.appendingPathComponent(".credentials.json"))
    }

    func readCredentials() throws -> [String: Any] {
        let url = home.appendingPathComponent(".claude/.credentials.json")
        let document = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return document?["claudeAiOauth"] as? [String: Any] ?? [:]
    }

    /// A separate Claude config folder (`CLAUDE_CONFIG_DIR`) signed in as
    /// `email`: its `.claude.json` and `.credentials.json`.
    @discardableResult
    func writeLogin(in name: String, email: String?, organization: String? = nil, token: String = "token") throws -> URL {
        let folder = home.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var account: [String: Any] = email.map { ["emailAddress": $0] } ?? [:]
        if let organization { account.merge(Self.organization(organization)) { _, new in new } }
        let config: [String: Any] = account.isEmpty ? [:] : ["oauthAccount": account]
        try JSONSerialization.data(withJSONObject: config).write(to: folder.appendingPathComponent(".claude.json"))
        let oauth: [String: Any] = [
            "accessToken": token, "subscriptionType": "pro",
            "expiresAt": Date().addingTimeInterval(3600).timeIntervalSince1970 * 1000,
        ]
        try JSONSerialization.data(withJSONObject: ["claudeAiOauth": oauth])
            .write(to: folder.appendingPathComponent(".credentials.json"))
        return folder
    }

    /// An organization as `.claude.json` names it: "Acme" has the id `org-Acme`.
    private static func organization(_ name: String) -> [String: Any] {
        ["organizationUuid": "org-\(name)", "organizationName": name]
    }

    static func response(_ status: Int, _ headers: [String: String] = [:]) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://api.anthropic.com")!, statusCode: status, httpVersion: nil, headerFields: headers)!
    }
}
