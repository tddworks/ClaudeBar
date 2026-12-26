import Crypto
import DataSources
import Quotas
import Foundation
import Mockable
import Providers
import Testing

/// Claude's added accounts, all from `claude.json`: a second login lives in
/// its own config folder (`CLAUDE_CONFIG_DIR`), runs the same data sources
/// filled with that folder, and is told apart by the email its `.claude.json`
/// holds. The default login is untouched.
@MainActor
@Suite
struct ClaudeAccountsTests {
    private static let api = InMemoryProviderSettings(dataSourceKinds: ["claude": "api"])

    private func config(_ id: String, folder: URL, email: String) -> ProviderAccountConfig {
        ProviderAccountConfig(
            accountId: id, label: "", email: email,
            probeConfig: ["folder": folder.path, "accountId": email]
        )
    }

    /// Answers the usage API by bearer token: each login sees its own numbers.
    private func answerByToken(_ claude: ClaudeHarness, _ used: [String: Int]) {
        given(claude.network).request(.any).willProduce { @Sendable request in
            let token = request.value(forHTTPHeaderField: "Authorization")?.replacingOccurrences(of: "Bearer ", with: "") ?? ""
            let body = #"{ "five_hour": { "utilization": \#(used[token] ?? 0) } }"#
            return (Data(body.utf8), ClaudeHarness.response(200))
        }
    }

    // MARK: - Each login reads its own folder

    @Test
    func `should show an added login the usage of its own key and its own email`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        try claude.writeCredentials(accessToken: "default-token")
        try claude.writeClaudeConfig(email: "me@example.com")
        let work = try claude.writeLogin(in: "work", email: "work@example.com", token: "work-token")
        answerByToken(claude, ["default-token": 20, "work-token": 70])
        let provider = try claude.provider(settings: Self.api, accounts: [config("w", folder: work, email: "work@example.com")])
        let (me, added) = (provider.accounts[0], provider.accounts[1])

        let mine = try await provider.refresh(me)
        let theirs = try await provider.refresh(added)

        #expect(added.id == "claude.w")
        #expect(mine.sessionQuota?.percentRemaining == 80)
        #expect(theirs.sessionQuota?.percentRemaining == 30)
        #expect(theirs.accountEmail == "work@example.com")
        #expect(theirs.providerId == "claude.w")
    }

    @Test
    func `should fail closed for a folder now signed in to someone else while the others keep their usage`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        try claude.writeCredentials(accessToken: "default-token")
        let work = try claude.writeLogin(in: "work", email: "someone-else@example.com", token: "work-token")
        answerByToken(claude, ["default-token": 20, "work-token": 70])
        let provider = try claude.provider(settings: Self.api, accounts: [config("w", folder: work, email: "work@example.com")])
        let (me, added) = (provider.accounts[0], provider.accounts[1])

        try await provider.refresh(me)
        await #expect(throws: UsageError.self) { try await provider.refresh(added) }

        #expect(added.snapshot == nil)
        #expect(added.lastError?.localizedDescription.contains("signed in to a different account") == true)
        #expect(me.snapshot?.sessionQuota?.percentRemaining == 80)
    }

    @Test
    func `should run the CLI for an added login in its own folder without the default login's keys`() throws {
        let sources = try ProviderFactory.builtIn("claude").dataSources(forAccount: [
            "folder": "/Users/me/claude-work", "accountId": "work@example.com",
        ])

        for kind in ["cli", "cliCost"] {
            let source = try #require(sources.first { $0.kind == kind })
            guard case .cli(let call) = source.fetch else { Issue.record("\(kind) is not a CLI"); continue }
            #expect(call.environment.set["CLAUDE_CONFIG_DIR"] == "/Users/me/claude-work")
            #expect(source.loginShell.isEmpty)
            #expect(call.environment.unset.contains("ANTHROPIC_API_KEY"))
            #expect(call.environment.unset.contains("CLAUDE_CODE_OAUTH_TOKEN"))
            #expect(source.context["signedInAs"]?.path == "/Users/me/claude-work/.claude.json")
            #expect(source.identity == Identity(person: "work@example.com"))
        }
    }

    @Test
    func `should grant folder trust in the added login's own config`() throws {
        let sources = try ProviderFactory.builtIn("claude").dataSources(forAccount: [
            "folder": "/Users/me/claude-work", "accountId": "work@example.com",
        ])
        let cli = try #require(sources.first { $0.kind == "cli" })

        guard case .patchJSONFile(let path, _, _)? = cli.recover["folderTrustRequired"] else {
            Issue.record("no folder-trust recovery"); return
        }
        #expect(path == "/Users/me/claude-work/.claude.json")
    }

    @Test
    func `should leave the default login as it was when accounts are added`() throws {
        let definition = try ProviderFactory.builtIn("claude")
        let cli = try #require(try definition.asDefaultAccount("cli"))

        #expect(cli.identity == nil)
        #expect(cli.context["signedInAs"]?.path == ["${CLAUDE_CONFIG_DIR:-~/.claude}/.claude.json", "${CLAUDE_CONFIG_DIR:-~}/.claude.json"])
    }

    @Test
    func `should check a folder-hashed Keychain item before the plain one for the default login`() throws {
        let definition = try ProviderFactory.builtIn("claude")
        let api = try #require(try definition.asDefaultAccount("api"))

        #expect(api.credential?.lookupOrder == [
            "${CLAUDE_CONFIG_DIR:-~/.claude}/.credentials.json",
            "Keychain “Claude Code-credentials-${CLAUDE_CONFIG_DIR#sha256.8}”",
            "Keychain “Claude Code-credentials”",
            "$CLAUDE_CODE_OAUTH_TOKEN",
        ])
    }

    @Test
    func `should read the default login's folder from the login shell in every data source`() throws {
        let definition = try ProviderFactory.builtIn("claude")
        for kind in ["cli", "cliCost", "api"] {
            #expect(try definition.asDefaultAccount(kind)?.loginShell == ["CLAUDE_CONFIG_DIR"])
        }
    }

    @Test
    func `should look up the Keychain item Claude Code names after an added login's folder`() throws {
        let sources = try ProviderFactory.builtIn("claude").dataSources(forAccount: [
            "folder": "/Users/me/work-claude", "accountId": "work@example.com",
        ])
        let api = try #require(sources.first { $0.kind == "api" })

        #expect(api.credential?.lookupOrder == [
            "/Users/me/work-claude/.credentials.json",
            "Keychain “Claude Code-credentials-91eb4f94”",
        ])
    }

    // MARK: - Guest passes are the default login's

    @Test
    func `should give guest passes to the default login only`() throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        let work = try claude.writeLogin(in: "work", email: "work@example.com", token: "work-token")
        let provider = try claude.provider(
            settings: Self.api,
            accounts: [config("w", folder: work, email: "work@example.com")],
            guestPasses: GuestPasses(source: MockGuestPassSource(), plans: ["claudeMax"])
        )

        #expect(provider.accounts[1].guestPasses == nil)
        #expect(provider.defaultAccount.guestPasses != nil)
    }

    // MARK: - Add Account: choosing a signed-in folder

    @Test
    func `should save the folder and who is signed in to it when the person chooses a signed-in folder`() throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        let settings = InMemoryProviderSettings()
        let work = try claude.writeLogin(in: "work", email: "work@example.com")
        let provider = try claude.provider(settings: settings)

        let added = try provider.accounts.add(signedInAt: work)

        #expect(added.email == "work@example.com")
        #expect(added.values == ["folder": work.resolvingSymlinksInPath().path, "accountId": "work@example.com"])
        #expect(settings.accounts(forProvider: "claude").map(\.accountId) == [added.accountId])
    }

    @Test
    func `should not add the same login twice`() throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        let work = try claude.writeLogin(in: "work", email: "work@example.com")
        let again = try claude.writeLogin(in: "work-again", email: "work@example.com")
        let provider = try claude.provider()
        try provider.accounts.add(signedInAt: work)

        #expect(throws: UsageError.self) { try provider.accounts.add(signedInAt: work) }
        #expect(throws: UsageError.self) { try provider.accounts.add(signedInAt: again) }
        #expect(provider.accounts.count == 2)
    }

    @Test
    func `should refuse a folder with an email but no key as a login`() throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        let folder = try claude.writeLogin(in: "half", email: "half@example.com")
        try FileManager.default.removeItem(at: folder.appendingPathComponent(".credentials.json"))
        let provider = try claude.provider()

        #expect(throws: UsageError.self) { try provider.accounts.add(signedInAt: folder) }
    }

    @Test
    func `should not add the default login again from another folder`() throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        try claude.writeClaudeConfig(email: "me@example.com")
        let copy = try claude.writeLogin(in: "copy", email: "me@example.com")
        let provider = try claude.provider()

        #expect(throws: UsageError.self) { try provider.accounts.add(signedInAt: copy) }
    }

    // MARK: - One email, several organizations (#722)

    @Test
    func `should show each organization's own limits when one email is in two`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        try claude.writeCredentials(accessToken: "acme-token")
        try claude.writeClaudeConfig(email: "me@example.com", organization: "Acme")
        let personal = try claude.writeLogin(in: "personal", email: "me@example.com", organization: "Home", token: "home-token")
        answerByToken(claude, ["acme-token": 20, "home-token": 70])
        let provider = try claude.provider(settings: InMemoryProviderSettings(dataSourceKinds: ["claude": "api"]))

        let added = try provider.accounts.add(signedInAt: personal)

        #expect(try await provider.refresh(provider.defaultAccount).sessionQuota?.percentRemaining == 80)
        #expect(try await provider.refresh(added).sessionQuota?.percentRemaining == 30)
    }

    @Test
    func `should name a login after its organization when its email is already listed`() throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        try claude.writeClaudeConfig(email: "me@example.com", organization: "Acme")
        let home = try claude.writeLogin(in: "home", email: "me@example.com", organization: "Home")
        let other = try claude.writeLogin(in: "other", email: "other@example.com", organization: "Acme")
        let provider = try claude.provider()

        #expect(try provider.accounts.add(signedInAt: home).displayName == "Home")
        #expect(try provider.accounts.add(signedInAt: other).displayName == "other@example.com")
    }

    @Test
    func `should call a login Personal when its organization's name only repeats the email already listed`() throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        try claude.writeClaudeConfig(email: "me@example.com", organization: "Acme")
        let own = try claude.writeLogin(in: "own", email: "me@example.com", organization: "Me@example.com's Organization")
        let provider = try claude.provider()

        #expect(try provider.accounts.add(signedInAt: own).displayName == "Personal")
    }

    @Test
    func `should keep who an added login is, and bind the default login to no one`() throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        let settings = InMemoryProviderSettings()
        try claude.writeClaudeConfig(email: "me@example.com", organization: "Acme")
        let home = try claude.writeLogin(in: "home", email: "me@example.com", organization: "Home")
        try claude.provider(settings: settings).accounts.add(signedInAt: home)

        let relaunched = try claude.provider(settings: settings, accounts: settings.accounts(forProvider: "claude"))

        #expect(relaunched.accounts[1].identity == Identity(person: "me@example.com", organization: "org-Home"))
        #expect(relaunched.defaultAccount.identity == nil)
    }

    @Test
    func `should not add the same email and organization twice`() throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        try claude.writeClaudeConfig(email: "me@example.com", organization: "Acme")
        let plainAgain = try claude.writeLogin(in: "acme", email: "me@example.com", organization: "Acme")
        let home = try claude.writeLogin(in: "home", email: "me@example.com", organization: "Home")
        let homeAgain = try claude.writeLogin(in: "home-again", email: "me@example.com", organization: "Home")
        let provider = try claude.provider()
        try provider.accounts.add(signedInAt: home)

        #expect(throws: UsageError.self) { try provider.accounts.add(signedInAt: plainAgain) }
        #expect(throws: UsageError.self) { try provider.accounts.add(signedInAt: homeAgain) }
        #expect(provider.accounts.count == 2)
    }

    @Test
    func `should show no usage when an added login's folder moved to another organization before a relaunch`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        let settings = InMemoryProviderSettings(dataSourceKinds: ["claude": "api"])
        let folder = try claude.writeLogin(in: "work", email: "me@example.com", organization: "Acme")
        answerByToken(claude, ["token": 70])
        try claude.provider(settings: settings).accounts.add(signedInAt: folder)
        _ = try claude.writeLogin(in: "work", email: "me@example.com", organization: "Home")
        let relaunched = try claude.provider(settings: settings, accounts: settings.accounts(forProvider: "claude"))
        let login = relaunched.accounts[1]

        await #expect(throws: UsageError.self) { try await relaunched.refresh(login) }

        #expect(login.snapshot == nil)
        #expect(login.lastError?.localizedDescription.contains("signed in to a different account") == true)
    }

    @Test
    func `should keep reading a login saved before its organization was, and add the email's other organization`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        let acme = try claude.writeLogin(in: "acme", email: "me@example.com", organization: "Acme")
        let acmeAgain = try claude.writeLogin(in: "acme-again", email: "me@example.com", organization: "Acme")
        let home = try claude.writeLogin(in: "home", email: "me@example.com", organization: "Home")
        answerByToken(claude, ["token": 70])
        let provider = try claude.provider(settings: InMemoryProviderSettings(dataSourceKinds: ["claude": "api"]),
                                           accounts: [config("a", folder: acme, email: "me@example.com")])

        #expect(try await provider.refresh(provider.accounts[1]).sessionQuota?.percentRemaining == 30)
        #expect(throws: UsageError.self) { try provider.accounts.add(signedInAt: acmeAgain) }
        #expect(try provider.accounts.add(signedInAt: home).displayName == "Home")
    }

    // MARK: - Default login with CLAUDE_CONFIG_DIR (#784)

    /// In-memory Keychain keyed by service name that records reads and writes.
    private final class ServiceKeychain: KeychainItems, @unchecked Sendable {
        private let lock = NSLock()
        private var items: [String: String]
        private var savedServices: [String] = []
        private var queriedServices: [String] = []

        init(_ items: [String: String]) { self.items = items }

        var saves: [String] { lock.withLock { savedServices } }
        var queries: [String] { lock.withLock { queriedServices } }
        func value(for service: String) -> String? { lock.withLock { items[service] } }

        func password(service: String, account: String?) -> String? {
            lock.withLock {
                queriedServices.append(service)
                return items[service]
            }
        }

        func save(_ password: String, service: String, account: String?) -> Bool {
            lock.withLock {
                savedServices.append(service)
                items[service] = password
                return true
            }
        }
    }

    private static func folderHash(_ path: String) -> String {
        String(SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined().prefix(8))
    }

    private static func keychainPayload(token: String, refreshToken: String? = nil, expiresAt: Double? = nil) -> String {
        var oauth: [String: Any] = ["accessToken": token, "subscriptionType": "pro"]
        if let refreshToken { oauth["refreshToken"] = refreshToken }
        if let expiresAt { oauth["expiresAt"] = expiresAt }
        let data = try! JSONSerialization.data(withJSONObject: ["claudeAiOauth": oauth])
        return String(decoding: data, as: UTF8.self)
    }

    @Test
    func `should read the folder-hashed Keychain item for the default login when CLAUDE_CONFIG_DIR is set in the shell`() async throws {
        var claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        // Exact #784 setup: ~/.zshenv exports CLAUDE_CONFIG_DIR="$HOME/.claude" (the default folder),
        // leaving an older plain item beside the newly created suffixed item.
        let configDir = claude.home.appendingPathComponent(".claude").path
        let suffixedService = "Claude Code-credentials-\(Self.folderHash(configDir))"
        let keychain = ServiceKeychain([
            "Claude Code-credentials": Self.keychainPayload(token: "stale-plain-token"),
            suffixedService: Self.keychainPayload(token: "fresh-shell-token"),
        ])
        claude.keychain = keychain
        claude.loginShell = ShellEnvironment(process: [:], asking: { $0 == "CLAUDE_CONFIG_DIR" ? configDir : nil })
        given(claude.network).request(.any).willProduce { @Sendable request in
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer fresh-shell-token" {
                return (Data(#"{"five_hour":{"utilization":30}}"#.utf8), ClaudeHarness.response(200))
            }
            return (Data(), ClaudeHarness.response(401))
        }
        let provider = try claude.provider(settings: InMemoryProviderSettings(
            dataSourceKinds: ["claude": "api"],
            flags: ["claude.cliFallbackEnabled": false]
        ))

        let usage = try await provider.refreshPlain()

        #expect(usage.sessionQuota?.percentRemaining == 70)
        #expect(provider.defaultAccount.answeredBy == "api")
    }

    @Test
    func `should save a renewed OAuth token back to the resolved folder-hashed Keychain item`() async throws {
        var claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        let configDir = claude.home.appendingPathComponent("custom-claude").path
        let suffixedService = "Claude Code-credentials-\(Self.folderHash(configDir))"
        let expiredMs = claude.now.addingTimeInterval(-600).timeIntervalSince1970 * 1000
        let keychain = ServiceKeychain([
            suffixedService: Self.keychainPayload(token: "expired-token", refreshToken: "refresh-1", expiresAt: expiredMs),
        ])
        claude.keychain = keychain
        claude.environment = ["CLAUDE_CONFIG_DIR": configDir]
        given(claude.network).request(.any).willProduce { @Sendable request in
            if request.url?.path.contains("/oauth/token") == true {
                let body = #"{"access_token":"renewed-token","refresh_token":"refresh-2","expires_in":3600}"#
                return (Data(body.utf8), ClaudeHarness.response(200))
            }
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer renewed-token" {
                return (Data(#"{"five_hour":{"utilization":25}}"#.utf8), ClaudeHarness.response(200))
            }
            return (Data(), ClaudeHarness.response(401))
        }
        let provider = try claude.provider(settings: InMemoryProviderSettings(
            dataSourceKinds: ["claude": "api"],
            flags: ["claude.cliFallbackEnabled": false]
        ))

        let usage = try await provider.refreshPlain()

        #expect(usage.sessionQuota?.percentRemaining == 75)
        #expect(keychain.saves == [suffixedService])
        #expect(keychain.value(for: suffixedService)?.contains("renewed-token") == true)
    }

    @Test
    func `should fall back to the plain Keychain item when CLAUDE_CONFIG_DIR is unset or has no suffixed item`() async throws {
        var unsetClaude = try ClaudeHarness()
        defer { unsetClaude.cleanUp() }
        let unsetKeychain = ServiceKeychain([
            "Claude Code-credentials": Self.keychainPayload(token: "plain-token"),
        ])
        unsetClaude.keychain = unsetKeychain
        unsetClaude.loginShell = ShellEnvironment(process: [:], asking: { _ in nil })
        answerByToken(unsetClaude, ["plain-token": 20])
        let unsetProvider = try unsetClaude.provider(settings: Self.api)

        let unsetUsage = try await unsetProvider.refreshPlain()
        #expect(unsetUsage.sessionQuota?.percentRemaining == 80)
        #expect(unsetKeychain.queries == ["Claude Code-credentials"])

        var workaroundClaude = try ClaudeHarness()
        defer { workaroundClaude.cleanUp() }
        let configDir = workaroundClaude.home.appendingPathComponent(".claude").path
        let workaroundKeychain = ServiceKeychain([
            "Claude Code-credentials": Self.keychainPayload(token: "plain-token"),
        ])
        workaroundClaude.keychain = workaroundKeychain
        workaroundClaude.loginShell = ShellEnvironment(process: [:], asking: { $0 == "CLAUDE_CONFIG_DIR" ? configDir : nil })
        answerByToken(workaroundClaude, ["plain-token": 40])
        let workaroundProvider = try workaroundClaude.provider(settings: Self.api)

        let workaroundUsage = try await workaroundProvider.refreshPlain()
        #expect(workaroundUsage.sessionQuota?.percentRemaining == 60)
    }

    /// This Mac's `~/.claude.json` holds Ann; the folder only the login shell
    /// names holds Ben, signed in through his credentials file.
    private func benInTheShellsFolder() throws -> (claude: ClaudeHarness, folder: URL) {
        var claude = try ClaudeHarness()
        try claude.writeClaudeConfig(email: "ann@example.com", organization: "Ann")
        let folder = try claude.writeLogin(in: "work", email: "ben@example.com", organization: "Ben")
        let path = folder.path
        claude.loginShell = ShellEnvironment(process: [:], asking: { $0 == "CLAUDE_CONFIG_DIR" ? path : nil })
        answerByToken(claude, ["token": 30])
        return (claude, folder)
    }

    @Test
    func `should show the email of the login whose usage it shows when only the login shell names the folder`() async throws {
        let (claude, _) = try benInTheShellsFolder()
        defer { claude.cleanUp() }
        let provider = try claude.provider(settings: Self.api)

        let usage = try await provider.refreshPlain()

        #expect(usage.sessionQuota?.percentRemaining == 70)
        #expect(usage.accountEmail == "ben@example.com")
    }

    @Test
    func `should refuse to add the default login a second time when only the login shell names its folder`() async throws {
        let (claude, folder) = try benInTheShellsFolder()
        defer { claude.cleanUp() }
        let provider = try claude.provider(settings: Self.api)
        try await provider.refreshPlain()

        #expect(throws: UsageError.self) { try provider.accounts.add(signedInAt: folder) }
    }
}
