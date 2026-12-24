import DataSources
import Quotas
import Foundation
import Mockable
import Providers
import Testing

/// Claude as a `Provider` built from `claude.json`: the lifecycle the old
/// `ClaudeProvider` tests pinned — which data source runs, when it hands
/// over, which failure is reported, the API's background floor, today's
/// usage on interactive refreshes only, and guest passes.
@MainActor
@Suite
struct ClaudeProviderTests {
    static let usageScreen = """
    Current session
    ████████████████░░░░ 65% left
    Resets in 2h 15m

    Current week (all models)
    ██████████░░░░░░░░░░ 35% left
    """

    static let apiUsage = #"{"five_hour":{"utilization":45,"resets_at":"2099-01-01T00:00:00Z"}}"#

    // MARK: - Helpers

    /// A login whose person chose CLI mode; one that chose nothing reads from the API (#754).
    private func cliMode() -> InMemoryProviderSettings { InMemoryProviderSettings(dataSourceKinds: ["claude": "cli"]) }

    private func answerCLI(_ claude: ClaudeHarness, _ screen: String) {
        given(claude.cli).locate(.any).willReturn("/usr/local/bin/claude")
        given(claude.cli).execute(binary: .any, args: .any, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willReturn(CLIResult(output: screen))
    }

    private func failCLI(_ claude: ClaudeHarness, _ error: UsageError = .executionFailed("claude is not running")) {
        given(claude.cli).locate(.any).willReturn("/usr/local/bin/claude")
        given(claude.cli).execute(binary: .any, args: .any, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willThrow(error)
    }

    private func answerAPI(_ claude: ClaudeHarness, _ body: String = apiUsage, status: Int = 200, headers: [String: String] = [:]) throws {
        try claude.writeCredentials(subscriptionType: "claude_max")
        given(claude.network).request(.any).willReturn((Data(body.utf8), ClaudeHarness.response(status, headers)))
    }


    // MARK: - Identity

    @Test
    func `should be Claude, on by default, read from the usage API, with no usage or error yet`() throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        let provider = try claude.provider()

        #expect(provider.id == "claude")
        #expect(provider.lineupName(of: provider.defaultAccount) == "Claude")
        #expect(provider.defaultAccount.cliCommand == "claude")
        #expect(provider.plainDashboardURL == URL(string: "https://claude.ai/new#settings/usage"))
        #expect(provider.defaultAccount.statusPageURL == URL(string: "https://status.anthropic.com"))
        #expect(provider.isEnabled)
        #expect(provider.configuration.activeKind == "api")
        #expect(provider.defaultAccount.snapshot == nil)
        #expect(provider.defaultAccount.lastError == nil)
    }

    // MARK: - CLI mode

    @Test(.needsTerminal)
    func `should show the usage screen when Claude reads from the CLI`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        answerCLI(claude, Self.usageScreen)
        let provider = try claude.provider(settings: cliMode())

        let usage = try await provider.refreshPlain()

        #expect(usage.sessionQuota?.percentRemaining == 65)
        #expect(provider.defaultAccount.answeredBy == "cli")
        #expect(provider.defaultAccount.isSyncing == false)
    }

    @Test
    func `should show the usage API's quotas when the CLI fails`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        failCLI(claude)
        try answerAPI(claude)
        let provider = try claude.provider(settings: cliMode())

        let usage = try await provider.refreshPlain()

        #expect(usage.sessionQuota?.percentRemaining == 55)
        #expect(provider.defaultAccount.answeredBy == "api")
        #expect(provider.defaultAccount.lastError == nil)
    }

    @Test(.needsTerminal)
    func `should report the CLI's failure when the CLI and the API both fail`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        failCLI(claude, .executionFailed("claude is not running"))
        try answerAPI(claude, "", status: 500)
        let provider = try claude.provider(settings: cliMode())

        await #expect(throws: UsageError.executionFailed("claude is not running")) { try await provider.refreshPlain() }
        #expect(provider.defaultAccount.lastError as? UsageError == .executionFailed("claude is not running"))
    }

    @Test(.needsTerminal)
    func `should show the cost screen before trying the API when the account is billed by API`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        given(claude.cli).locate(.any).willReturn("/usr/local/bin/claude")
        given(claude.cli).execute(binary: .any, args: .matching { @Sendable args in args.first == "/usage" }, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willReturn(CLIResult(output: "/usage is only available for subscription plans."))
        given(claude.cli).execute(binary: .any, args: .matching { @Sendable args in args.first == "/cost" }, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willReturn(CLIResult(output: "Total cost:            $1.23\nTotal duration (API):  1m 30s"))
        let provider = try claude.provider(settings: cliMode())

        let usage = try await provider.refreshPlain()

        #expect(provider.defaultAccount.answeredBy == "cliCost")
        #expect(usage.accountTier == .claudeApi)
        #expect(usage.costUsage?.totalCost == Decimal(string: "1.23"))
        #expect(usage.costUsage?.apiDuration == 90)
    }

    @Test(.needsTerminal)
    func `should not start Claude Code again within fifteen minutes of its last reading`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        let runs = Runs()
        let screen = Self.usageScreen
        given(claude.cli).locate(.any).willReturn("/usr/local/bin/claude")
        // The CLI runs off the main actor: a closure that inherited this
        // suite's @MainActor isolation traps there, so it is @Sendable.
        given(claude.cli).execute(binary: .any, args: .any, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willProduce { @Sendable _, _, _, _, _, _ in
                guard runs.next() == 1 else { throw UsageError.executionFailed("Claude Code started a second time") }
                return CLIResult(output: screen)
            }
        let provider = try claude.provider(settings: cliMode())

        _ = try await provider.refreshPlain()
        let again = try await provider.refreshPlain()

        #expect(again.sessionQuota?.percentRemaining == 65)
        #expect(runs.count == 1)
    }

    @Test(.needsTerminal)
    func `should keep Fable from the last usage, and not ask the API, when Claude Code is still refreshing its numbers`() async throws {
        var claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        let runs = Runs()
        let complete = Self.usageScreen + "\n\nCurrent week (Fable)\n██████░░ 85% left"
        given(claude.cli).locate(.any).willReturn("/usr/local/bin/claude")
        given(claude.cli).execute(binary: .any, args: .any, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willProduce { @Sendable _, _, _, _, _, _ in
                guard runs.next() == 1 else { throw UsageError.unfinished }
                return CLIResult(output: complete)
            }
        try answerAPI(claude)
        // Each quarter hour that passes outlives the cached reading.
        let quarterHours = Runs()
        let start = Date()
        claude.clock = { start.addingTimeInterval(Double(quarterHours.count) * 16 * 60) }
        let provider = try claude.provider(settings: cliMode())
        _ = try await provider.refreshPlain()
        _ = quarterHours.next()

        await #expect(throws: UsageError.unfinished) { try await provider.refreshPlain() }

        let kept = provider.defaultAccount.snapshot
        #expect(kept?.quota(for: .modelSpecific("fable"))?.percentRemaining == 85)
        #expect(kept?.sessionQuota?.percentRemaining == 65)
        #expect(provider.defaultAccount.answeredBy == "cli")
        #expect(provider.defaultAccount.lastError as? UsageError == .unfinished)
    }

    // MARK: - API mode

    @Test(.needsTerminal)
    func `should read from the CLI when the person chose no mode and the API finds no Claude login`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        answerCLI(claude, Self.usageScreen)
        let provider = try claude.provider()

        let usage = try await provider.refreshPlain()

        #expect(usage.sessionQuota?.percentRemaining == 65)
        #expect(provider.defaultAccount.answeredBy == "cli")
    }

    @Test
    func `should say usage is still refreshing, not ask to sign in, when the API finds no login and Claude Code is mid-refresh`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        failCLI(claude, .unfinished)
        let provider = try claude.provider()

        await #expect(throws: UsageError.unfinished) { try await provider.refreshPlain() }
        #expect(provider.defaultAccount.lastError as? UsageError == .unfinished)
    }

    @Test(.needsTerminal)
    func `should fall back from the API to the CLI unless the person turns the fallback off`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        answerCLI(claude, Self.usageScreen)
        let allowed = InMemoryProviderSettings(dataSourceKinds: ["claude": "api"])
        let refused = InMemoryProviderSettings(dataSourceKinds: ["claude": "api"], flags: ["claude.cliFallbackEnabled": false])

        // No credentials: the api cannot answer.
        let withFallback = try claude.provider(settings: allowed)
        let withoutFallback = try claude.provider(settings: refused)

        #expect(await withFallback.isPlainAvailable())
        #expect(await withoutFallback.isPlainAvailable() == false)
        #expect(try await withFallback.refreshPlain().sessionQuota?.percentRemaining == 65)
        await #expect(throws: UsageError.authenticationRequired) { try await withoutFallback.refreshPlain() }
    }

    @Test
    func `should report the rate limit and not fall back to the CLI when the API is rate-limited`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        answerCLI(claude, Self.usageScreen)
        try answerAPI(claude, "", status: 429, headers: ["Retry-After": "120"])
        let provider = try claude.provider(settings: InMemoryProviderSettings(dataSourceKinds: ["claude": "api"]))

        await #expect(throws: UsageError.self) { try await provider.refreshPlain() }

        guard case .rateLimited? = provider.defaultAccount.lastError as? UsageError else {
            Issue.record("expected rateLimited, got \(String(describing: provider.defaultAccount.lastError))")
            return
        }
        #expect(provider.defaultAccount.snapshot == nil)
    }

    @Test
    func `should report the API's failure when the API and the CLI both fail`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        failCLI(claude)
        try answerAPI(claude, "", status: 500)
        let provider = try claude.provider(settings: InMemoryProviderSettings(dataSourceKinds: ["claude": "api"]))

        await #expect(throws: UsageError.executionFailed("HTTP error: 500")) { try await provider.refreshPlain() }
    }

    @Test
    func `should refresh in the background no more than every fifteen minutes, from the API or the CLI`() throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }

        #expect(try claude.provider().backgroundRefreshFloor == .seconds(900))
        #expect(try claude.provider(settings: cliMode()).backgroundRefreshFloor == .seconds(900))
    }

    // MARK: - Guest passes

    @Test
    func `should offer guest passes to Max and Ultra, not to Pro or API, nor before a refresh`() async throws {
        // support.claude.com/en/articles/13456702: Ultra (the old Max 20x) sends guest passes too.
        let plans = try #require(try ProviderFactory.builtIn("claude").guestPassPlans)
        let passes = GuestPasses(source: MockGuestPassSource(), plans: plans)
        func offered(_ plan: AccountTier) -> Bool {
            passes.isOffered(for: UsageSnapshot(providerId: "claude", quotas: [], capturedAt: Date(), accountTier: plan))
        }

        #expect(passes.isOffered(for: nil) == false)
        #expect(offered(.claudeMax))
        #expect(offered(.custom("ULTRA")))
        #expect(offered(.claudePro) == false)
        #expect(offered(.claudeApi) == false)
        #expect(offered(.custom("TEAM")) == false)
    }

    @Test
    func `should keep a guest pass once it is fetched`() async throws {
        let source = MockGuestPassSource()
        let pass = GuestPass(passesRemaining: 3, referralURL: URL(string: "https://claude.ai/referral/abc")!)
        given(source).fetch().willReturn(pass)
        let passes = GuestPasses(source: source, plans: ["claudeMax"])

        try await passes.fetch()

        #expect(passes.pass == pass)
        #expect(passes.error == nil)
        #expect(passes.isFetching == false)
    }

    @Test(.needsTerminal)
    func `should keep a failed guest pass fetch apart from usage and let it be dismissed`() async throws {
        let claude = try ClaudeHarness()
        defer { claude.cleanUp() }
        answerCLI(claude, Self.usageScreen)
        let source = MockGuestPassSource()
        given(source).fetch().willThrow(UsageError.parseFailed("Could not find referral URL"))
        let passes = GuestPasses(source: source, plans: ["claudeMax"])
        let provider = try claude.provider(guestPasses: passes)
        try await provider.refreshPlain()

        await #expect(throws: UsageError.self) { try await passes.fetch() }

        #expect(passes.error != nil)
        #expect(provider.defaultAccount.lastError == nil)
        #expect(provider.defaultAccount.guestPasses === passes)
        passes.clearError()
        #expect(passes.error == nil)
    }
}

/// How many times Claude Code was started.
private final class Runs: @unchecked Sendable {
    private let lock = NSLock()
    private var runs = 0
    var count: Int { lock.withLock { runs } }
    func next() -> Int { lock.withLock { runs += 1; return runs } }
}
