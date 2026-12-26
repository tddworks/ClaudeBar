import DataSources
import Foundation
import Mockable
import Providers
import Quotas
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// THE lifecycle, once for every provider — pinned on a provider no vendor
/// ships: "Acme", whose `api` falls back to a `backup` the person can switch
/// off. Every rule here holds for Claude, Codex and any provider someone adds.
@MainActor
@Suite
struct ProviderTests {
    // MARK: - Acme, as data

    private static func source(_ json: String) -> DataSourceDefinition {
        try! JSONDecoder().decode(DataSourceDefinition.self, from: Data(json.utf8))
    }

    /// Each login asks with its own `login` value; the default login's is
    /// `me`. `thisMacOnly`: the API's key is an environment variable, so only
    /// the default login reaches it.
    private static func acme(verifyBeforeBackground: Bool = false, sameLogin: Bool = false, thisMacOnly: Bool = false) -> ProviderDefinition {
        ProviderDefinition(
            profile: ProviderProfile(id: "acme", name: "Acme"),
            dataSources: [
                source("""
                { "kind": "api", "label": "API",
                  \(thisMacOnly ? #""credential": { "environment": "ACME_KEY" },"# : "")
                  "fetch": { "http": { "url": "https://api.acme.test/usage?login={{account.login}}" } },
                  "mapping": { "json": { "quotas": [ { "kind": "session", "at": "$", "usedPercent": "used" } ] } },
                  "cache": { "ttl": 600 },
                  "verifyBeforeBackground": \(verifyBeforeBackground),
                  "fallback": { "to": "backup", "enabledBySetting": "backupEnabled", "sameLogin": \(sameLogin) } }
                """),
                source("""
                { "kind": "backup", "label": "Backup",
                  "fetch": { "http": { "url": "https://backup.acme.test/usage?login={{account.login}}" } },
                  "mapping": { "json": { "quotas": [ { "kind": "session", "at": "$", "usedPercent": "used" } ] } } }
                """),
            ],
            defaultDataSource: "api",
            settings: [Setting(id: "login", label: "Login", scope: .account, default: "me")]
        )
    }

    /// The network Acme talks to: each host answers what it was told, and
    /// every request is remembered — a fake, so an answer can be held back.
    private final class AcmeNetwork: NetworkClient, @unchecked Sendable {
        private let lock = NSLock()
        private var answers: [String: (status: Int, body: String)] = [:]
        private var asked: [String] = []
        /// Hold every answer until `release()` — to overlap two refreshes.
        var held = false
        private var waiters: [CheckedContinuation<Void, Never>] = []

        func request(_ request: URLRequest) async throws -> (Data, URLResponse) {
            let host = request.url?.host ?? ""
            let login = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "login" }?.value ?? ""
            lock.withLock { asked.append(host) }
            await waitIfHeld()
            let answer: (status: Int, body: String) = lock.withLock { answers["\(host)/\(login)"] ?? answers[host] } ?? (500, "{}")
            let headers = answer.status == 429 ? ["Retry-After": "60"] : [:]
            return (Data(answer.body.utf8),
                    HTTPURLResponse(url: request.url!, statusCode: answer.status, httpVersion: nil, headerFields: headers)!)
        }

        func answer(_ host: String, login: String? = nil, used: Int) {
            answer(host, login: login, body: #"{"used":\#(used)}"#)
        }

        func answer(_ host: String, login: String? = nil, body: String) {
            lock.withLock { answers[login.map { "\(host)/\($0)" } ?? host] = (200, body) }
        }

        func fail(_ host: String, status: Int = 500) {
            lock.withLock { answers[host] = (status, "{}") }
        }

        func requests(to host: String) -> Int { lock.withLock { asked.filter { $0 == host }.count } }

        private func waitIfHeld() async {
            guard lock.withLock({ held }) else { return }
            await withCheckedContinuation { continuation in lock.withLock { waiters.append(continuation) } }
        }

        func release() {
            let waiting = lock.withLock { held = false; defer { waiters = [] }; return waiters }
            waiting.forEach { $0.resume() }
        }
    }

    private static let api = "api.acme.test"
    private static let backup = "backup.acme.test"

    private func acme(
        _ network: AcmeNetwork,
        settings: InMemoryProviderSettings = InMemoryProviderSettings(),
        definition: ProviderDefinition = ProviderTests.acme(),
        logins: [String] = []
    ) -> Provider {
        Provider(
            definition: definition,
            settings: settings,
            accounts: logins.map { ProviderAccountConfig(accountId: $0, label: "", probeConfig: ["login": $0]) },
            makeDataSource: {
                DataSources.make($0, providerId: "acme", cliExecutor: MockCLIExecutor(), network: network,
                                 makeTransport: { _, _, _, _ in MockRPCTransport() },
                                 environment: { _ in nil }, homeDirectory: FileManager.default.temporaryDirectory, now: { Date() })
            }
        )
    }

    // MARK: - Refresh

    @Test
    func `should show a login's usage under its own id and say which data source answered`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.api, used: 30)
        let acme = acme(network, logins: ["work"])
        let work = acme.accounts[1]

        let usage = try await acme.refresh(work)

        #expect(usage.providerId == "acme.work")
        #expect(work.snapshot?.sessionQuota?.percentRemaining == 70)
        #expect(work.answeredBy == "api")
        #expect(work.lastError == nil)
    }

    @Test
    func `should keep the last usage and say which step failed when a refresh fails`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.backup, used: 30)
        let acme = acme(network)
        acme.configuration.use("backup")
        try await acme.refreshPlain()
        network.fail(Self.backup)

        await #expect(throws: (any Error).self) { try await acme.refreshPlain() }

        #expect(acme.defaultAccount.snapshot?.sessionQuota?.percentRemaining == 70)
        #expect(acme.defaultAccount.lastError != nil)
        #expect(acme.defaultAccount.lastFailedStep == .fetch)
    }

    @Test
    func `should leave another login's usage alone when one login fails`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.api, login: "home", used: 10)
        network.fail(Self.backup)
        let acme = acme(network, logins: ["home", "work"])

        try await acme.refresh(acme.accounts[1])
        await #expect(throws: (any Error).self) { try await acme.refresh(acme.accounts[2]) }

        #expect(acme.accounts[1].snapshot?.sessionQuota?.percentRemaining == 90)
        #expect(acme.accounts[1].lastError == nil)
        #expect(acme.accounts[2].snapshot == nil)
    }

    @Test
    func `should ask the provider once when one login is refreshed twice at the same time`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.api, used: 30)
        network.held = true
        let acme = acme(network)

        async let first = acme.refreshPlain()
        async let second = acme.refreshPlain()
        try await Task.sleep(for: .milliseconds(50))
        network.release()
        _ = try await (first, second)

        #expect(network.requests(to: Self.api) == 1)
    }

    @Test
    func `should refuse to fetch a login the person paused, and say so`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.backup, used: 30)
        let acme = acme(network)
        acme.configuration.use("backup")
        try await acme.refreshPlain()
        acme.defaultAccount.pause()
        network.answer(Self.backup, used: 90)

        await #expect { try await acme.refreshPlain() } throws: { ($0 as? UsageError) == .paused }

        // The numbers it last showed, and no second request: a refusal is not
        // an empty snapshot.
        #expect(acme.defaultAccount.snapshot?.sessionQuota?.percentRemaining == 70)
        #expect(network.requests(to: Self.backup) == 1)
    }

    @Test
    func `should keep the numbers it last showed when a login is paused while its fetch is in flight`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.backup, used: 30)
        let acme = acme(network)
        acme.configuration.use("backup")
        try await acme.refreshPlain()
        network.answer(Self.backup, used: 90)
        network.held = true

        let inFlight = Task { try await acme.refreshPlain() }
        try await Task.sleep(for: .milliseconds(50))
        acme.defaultAccount.pause()
        network.release()
        await #expect { try await inFlight.value } throws: { ($0 as? UsageError) == .paused }

        // The fetch really answered 10; a paused login keeps its 70.
        #expect(acme.defaultAccount.snapshot?.sessionQuota?.percentRemaining == 70)
    }

    @Test
    func `should keep the numbers it last showed when a login is paused while its fetch fails`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.backup, used: 30)
        let acme = acme(network, logins: ["work"])
        acme.configuration.use("backup")
        let work = acme.accounts[1]
        try await acme.refresh(work)
        #expect(work.snapshot?.sessionQuota?.percentRemaining == 70)
        network.fail(Self.backup, status: 401)
        network.held = true

        // The fetch lands after the pause, and a 401 would otherwise clear an
        // added login's usage as signed out.
        let inFlight = Task { try await acme.refresh(work) }
        try await Task.sleep(for: .milliseconds(50))
        work.pause()
        network.release()
        await #expect(throws: (any Error).self) { try await inFlight.value }

        #expect(work.snapshot?.sessionQuota?.percentRemaining == 70)
        #expect(work.lastError == nil)
    }

    @Test
    func `should fetch again as soon as the person resumes a login`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.backup, used: 30)
        let acme = acme(network)
        acme.configuration.use("backup")
        try await acme.refreshPlain()
        acme.defaultAccount.pause()
        network.answer(Self.backup, used: 90)

        acme.defaultAccount.resume()
        let usage = try await acme.refreshPlain()

        #expect(usage.sessionQuota?.percentRemaining == 10)
        #expect(acme.defaultAccount.snapshot?.sessionQuota?.percentRemaining == 10)
    }

    // MARK: - Fallback

    @Test
    func `should show the fallback's usage, and say it answered, when the chosen data source fails`() async throws {
        let network = AcmeNetwork()
        network.fail(Self.api)
        network.answer(Self.backup, used: 40)
        let acme = acme(network)

        let usage = try await acme.refreshPlain()

        #expect(usage.sessionQuota?.percentRemaining == 60)
        #expect(acme.defaultAccount.answeredBy == "backup")
    }

    @Test
    func `should report the chosen data source's failure when every data source fails`() async throws {
        let network = AcmeNetwork()
        network.fail(Self.api, status: 401)
        network.fail(Self.backup, status: 500)
        let acme = acme(network)

        await #expect(throws: (any Error).self) { try await acme.refreshPlain() }

        #expect((acme.defaultAccount.lastError as? UsageError)?.tag == "authenticationRequired")
    }

    @Test
    func `should not ask the fallback when the person switched it off`() async throws {
        let network = AcmeNetwork()
        network.fail(Self.api)
        network.answer(Self.backup, used: 40)
        let acme = acme(network)
        acme.configuration.setFallbackEnabled(false, from: "api")

        await #expect(throws: (any Error).self) { try await acme.refreshPlain() }

        #expect(network.requests(to: Self.backup) == 0)
    }

    @Test
    func `should not ask the fallback when the chosen data source is rate-limited`() async throws {
        let network = AcmeNetwork()
        network.fail(Self.api, status: 429)
        network.answer(Self.backup, used: 40)
        let acme = acme(network)

        await #expect(throws: (any Error).self) { try await acme.refreshPlain() }

        #expect(network.requests(to: Self.backup) == 0)
    }

    @Test
    func `should not ask the fallback when the login is signed out and the fallback reads the same login (#525)`() async throws {
        let network = AcmeNetwork()
        network.fail(Self.api, status: 401)
        network.answer(Self.backup, used: 40)
        let acme = acme(network, definition: Self.acme(sameLogin: true))

        await #expect(throws: (any Error).self) { try await acme.refreshPlain() }
        #expect(network.requests(to: Self.backup) == 0)

        network.fail(Self.api, status: 500)
        try await acme.refreshPlain()
        #expect(acme.defaultAccount.answeredBy == "backup")
    }

    @Test
    func `should use the next data source on the fallback chain when a login cannot use the chosen one`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.backup, used: 25)
        let acme = acme(network, definition: Self.acme(thisMacOnly: true), logins: ["work"])

        let usage = try await acme.refresh(acme.accounts[1])

        #expect(usage.sessionQuota?.percentRemaining == 75)
        #expect(acme.accounts[1].answeredBy == "backup")
        #expect(network.requests(to: Self.api) == 0)
    }

    // MARK: - The data source choice — one for every login

    @Test
    func `should save the chosen data source and refuse one the provider does not have`() {
        let settings = InMemoryProviderSettings()
        let acme = acme(AcmeNetwork(), settings: settings)

        #expect(acme.configuration.use("backup"))
        #expect(acme.configuration.use("tty") == false)

        #expect(acme.configuration.activeKind == "backup")
        #expect(settings.dataSourceKind(forProvider: "acme") == "backup")
    }

    @Test
    func `should ask in the background no more often than the chosen data source's cache allows`() {
        let acme = acme(AcmeNetwork())

        #expect(acme.backgroundRefreshFloor == .seconds(600))
        acme.configuration.use("backup")
        #expect(acme.backgroundRefreshFloor == nil)
    }

    // MARK: - Held back until checked (#216)

    @Test
    func `should not ask in the background until the person has refreshed once, when the data source must be checked first (#216)`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.api, used: 30)
        let acme = acme(network, definition: Self.acme(verifyBeforeBackground: true))

        await #expect(throws: (any Error).self) { try await acme.refreshPlain(.background) }
        #expect(network.requests(to: Self.api) == 0)

        try await acme.refreshPlain(.interactive)
        try await acme.refreshPlain(.background)
        #expect(network.requests(to: Self.api) == 1)
    }

    @Test
    func `should hold background refreshes again once the login is signed out, until the person refreshes (#525)`() async throws {
        let network = AcmeNetwork()
        network.fail(Self.api)
        network.answer(Self.backup, used: 40)
        let acme = acme(network, definition: Self.acme(verifyBeforeBackground: true))
        try await acme.refreshPlain(.interactive)
        network.fail(Self.api, status: 401)
        network.fail(Self.backup)

        await #expect(throws: (any Error).self) { try await acme.refreshPlain(.background) }
        network.answer(Self.api, used: 30)
        _ = try? await acme.refreshPlain(.background)
        #expect(network.requests(to: Self.api) == 2)

        try await acme.refreshPlain(.interactive)
        #expect(network.requests(to: Self.api) == 3)
        await #expect(throws: Never.self) { try await acme.refreshPlain(.background) }
    }

    // MARK: - Status across logins

    @Test
    func `should keep room while one login has it, because a product's logins are interchangeable`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.api, used: 40)
        network.answer(Self.api, login: "low", used: 100)
        network.answer(Self.api, login: "high", used: 10)
        let acme = acme(network, logins: ["low", "high"])
        for account in acme.accounts { try await acme.refresh(account) }

        #expect(acme.accounts[1].status == .depleted)
        #expect(acme.status == .healthy)
        #expect(acme.accounts.best?.accountId == "high")
    }

    @Test
    func `should read depleted only when every login is empty`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.api, used: 100)
        network.answer(Self.api, login: "low", used: 100)
        let acme = acme(network, logins: ["low"])
        for account in acme.accounts { try await acme.refresh(account) }

        #expect(acme.status == .depleted)
    }

    @Test
    func `should leave a paused login out of the product's status`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.api, used: 90)
        network.answer(Self.api, login: "high", used: 10)
        let acme = acme(network, logins: ["high"])
        for account in acme.accounts { try await acme.refresh(account) }
        #expect(acme.status == .healthy)

        acme.accounts[1].isPaused = true

        #expect(acme.status == .critical)
    }

    @Test
    func `should never let a login with no usage yet stand for the product`() async throws {
        let network = AcmeNetwork()
        network.answer(Self.api, used: 90)
        let acme = acme(network, logins: ["new"])
        try await acme.refresh(acme.accounts[0])

        #expect(acme.status == .critical)
        #expect(acme.accounts.best === acme.accounts[0])
    }

    @Test
    func `should never pick a balance-only login over one with a quota, or any login before usage arrives`() async throws {
        let definition = ProviderDefinition(
            profile: ProviderProfile(id: "acme", name: "Acme"),
            dataSources: [
                Self.source("""
                { "kind": "api", "label": "API",
                  "fetch": { "http": { "url": "https://api.acme.test/usage?login={{account.login}}" } },
                  "mapping": { "json": { "quotas": [
                    { "kind": "session", "at": "$", "usedPercent": "used" },
                    { "kind": "model", "name": "Credits", "left": { "money": "$.balance", "currency": "USD" } }
                  ] } } }
                """),
            ],
            defaultDataSource: "api",
            settings: [Setting(id: "login", label: "Login", scope: .account, default: "me")]
        )
        let network = AcmeNetwork()
        network.answer(Self.api, login: "me", body: #"{"used":20}"#)
        network.answer(Self.api, login: "credits", body: #"{"balance":"12"}"#)
        let provider = acme(network, definition: definition, logins: ["credits"])

        #expect(provider.accounts.best == nil)

        try await provider.refresh(provider.accounts[0])
        try await provider.refresh(provider.accounts[1])

        #expect(provider.accounts.best === provider.accounts[0])
    }
}
