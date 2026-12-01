import Foundation
import Mockable
import Providers
@testable import DataSources
import Quotas
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Antigravity as data: the running app's own server, found through its
/// process, or — with the app closed — Google's quota with the login it saved
/// in the Keychain. The old probe's fixtures, quota for quota.
@MainActor @Suite
struct AntigravityDefinitionTests {
    /// The app's language server as it runs: its path, the command line it
    /// was started with and the port it listens on.
    nonisolated static let app = RunningProgram(
        pid: 26416, path: "/Applications/Antigravity.app/Contents/Resources/app/extensions/antigravity/bin/language_server_macos_arm",
        commandLine: "/Applications/Antigravity.app/Contents/Resources/app/extensions/antigravity/bin/language_server_macos_arm --csrf_token 9f808dbe-cb96-4829 --extension_server_port 58445 --app_data_dir antigravity",
        ports: [42135])
    /// Real `agy -p /usage --output-format json` envelope, including Go's
    /// epoch-zero timestamp on unused 100% pools.
    nonisolated static let cliUsageJSON = #"{"conversation_id":"","status":"SUCCESS","response":"Gemini Models\tWeekly Limit Remaining\t86%\t2026-12-08T06:13:58Z\n","duration_seconds":0,"num_turns":0,"command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-weekly","window":"weekly","remaining_fraction":0.85,"reset_time":"2026-12-08T06:13:58Z"},{"id":"gemini-5h","window":"5h","remaining_fraction":0.42,"reset_time":"2026-12-01T11:13:58Z"}]},{"name":"Claude and GPT models","buckets":[{"id":"3p-weekly","window":"weekly","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"},{"id":"3p-5h","window":"5h","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"}]}]}}}"#
    /// `agy` process without `--csrf_token` (as started interactively).
    nonisolated static let agyProcess = RunningProgram(
        pid: 38485, path: "/Users/me/.local/bin/agy",
        commandLine: "agy",
        ports: [62552])
    /// Antigravity 2.36+ reads its host bridge token from stdin and no longer
    /// puts `--csrf_token` on the language server's command line.
    nonisolated static let appWithoutCSRF = RunningProgram(
        pid: 61206, path: "/Applications/Antigravity.app/Contents/Resources/bin/language_server",
        commandLine: "/Applications/Antigravity.app/Contents/Resources/bin/language_server --standalone --override_ide_name antigravity --subclient_type hub --override_ide_version 2.36.0 --app_data_dir antigravity --read_host_bridge_token_from_stdin",
        ports: [57464])
    /// The same on Windows, where its path is written with backslashes.
    nonisolated static let windowsApp = RunningProgram(
        pid: 37312, path: #"C:\Users\me\AppData\Local\Programs\Antigravity\resources\app\extensions\antigravity\bin\language_server_windows_x64.exe"#,
        commandLine: #"C:\Users\me\AppData\Local\Programs\Antigravity\resources\app\extensions\antigravity\bin\language_server_windows_x64.exe --csrf_token 9f808dbe-cb96-4829 --app_data_dir antigravity"#,
        ports: [42135])
    nonisolated static let summary = #"{"groups":[{"displayName":"Gemini","buckets":[{"bucketId":"gemini-5h","remainingFraction":0.8,"resetTime":"2025-01-01T05:00:00Z"},{"bucketId":"gemini-weekly","remainingFraction":0.6,"resetTime":"2025-01-07T00:00:00Z"}]},{"displayName":"Claude & others","buckets":[{"bucketId":"3p-5h","remainingFraction":0.4},{"bucketId":"3p-weekly","remainingFraction":0.2},{"bucketId":"gemini-image-5h","remainingFraction":1.0}]}]}"#
    nonisolated static let summaryWithArgon = #"{"groups":[{"displayName":"Gemini Models","buckets":[{"bucketId":"gemini-weekly","window":"weekly","remainingFraction":1,"resetTime":"2025-01-07T00:00:00Z"},{"bucketId":"gemini-5h","window":"5h","remainingFraction":1,"resetTime":"2025-01-01T05:00:00Z"}]},{"displayName":"Claude and GPT models","buckets":[{"bucketId":"3p-weekly","window":"weekly","remainingFraction":1,"resetTime":"2025-01-07T00:00:00Z"},{"bucketId":"3p-5h","window":"5h","remainingFraction":1,"resetTime":"2025-01-01T05:00:00Z"}]},{"displayName":"Gemini 4 Argon","buckets":[{"bucketId":"gemini-argon-wtu-weekly","window":"weekly","remainingFraction":0.95,"resetTime":"2025-01-07T00:00:00Z"}]}]}"#
    nonisolated static let userStatus = #"{"userStatus":{"email":"user@example.com","planStatus":{"planInfo":{"planName":"Pro"}},"cascadeModelConfigData":{"clientModelConfigs":[{"label":"Claude Sonnet","quotaInfo":{"remainingFraction":0.75,"resetTime":"2025-01-01T00:00:00Z"}},{"label":"Gemini Pro","quotaInfo":{"remainingFraction":0.5,"resetTime":"1735689600"}},{"label":"No Quota Model"}]}}}"#
    /// Google answers the summary with the Claude and GPT pool only; by 2026-10-31
    /// the Gemini pool is stated per model in the model list instead.
    nonisolated static let summaryWithoutGemini = #"{"groups":[{"displayName":"Claude and GPT models","buckets":[{"bucketId":"3p-weekly","window":"weekly","remainingFraction":0.4762284,"resetTime":"2026-11-07T07:55:38Z"},{"bucketId":"3p-5h","window":"5h","remainingFraction":0,"resetTime":"2026-10-31T12:55:38Z"}]}]}"#
    nonisolated static let models = #"{"models":{"gemini-3-flash":{"displayName":"Gemini 3 Flash","quotaInfo":{"remainingFraction":0.95313627,"resetTime":"2026-10-31T12:46:31Z"}},"gemini-3.5-flash-lite":{"displayName":"Gemini 3.5 Flash Lite","quotaInfo":{"remainingFraction":0.95313627,"resetTime":"2026-10-31T12:46:31Z"}},"claude-opus-5-5-low":{"displayName":"Claude Opus 5.5 (Low)","quotaInfo":{"resetTime":"2026-10-31T12:55:38Z"}},"chat_20706":{"isInternal":true,"quotaInfo":{"remainingFraction":1}}}}"#

    final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [URLRequest] = []
        private var storedCommands: [(binary: String, args: [String])] = []
        func add(_ request: URLRequest) { lock.withLock { stored.append(request) } }
        func addCommand(_ binary: String, _ args: [String]) { lock.withLock { storedCommands.append((binary, args)) } }
        var requests: [URLRequest] { lock.withLock { stored } }
        var commands: [(binary: String, args: [String])] { lock.withLock { storedCommands } }
    }

    /// The Keychain item `agy` keeps its login in; running `agy` renews it.
    final class Login: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: String?
        init(_ value: String?) { stored = value }
        var value: String? {
            get { lock.withLock { stored } }
            set { lock.withLock { stored = newValue } }
        }
    }

    /// `answers`: path suffix → (status, body); anything else is a 404.
    /// `renewed`: the login `agy` saves when `agy models` runs.
    /// `cliOutput`: stdout/stderr `agy -p /usage --output-format json` prints (non-nil means `agy` is installed).
    private func make(source: String? = nil, running: Bool = true, app: RunningProgram = Self.app, answers: [String: (Int, String)] = [:], keychain: String? = nil,
                      renewed: String? = nil, cliOutput: String? = nil, cliExitCode: Int32 = 0, seen: Seen = Seen()) throws -> Provider {
        let login = Login(keychain)
        let agyInstalled = renewed != nil || cliOutput != nil
        let commands = MockCLIExecutor()
        given(commands).locate(.any).willProduce { @Sendable binary in
            binary == "agy" && agyInstalled ? "/Users/me/.local/bin/agy" : nil
        }
        given(commands).execute(binary: .any, args: .any, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willProduce { @Sendable binary, args, _, _, _, _ in
                seen.addCommand(binary, args)
                if args == ["models"], let renewed { login.value = renewed }
                return CLIResult(output: cliOutput ?? "", exitCode: cliExitCode)
            }
        let network = MockNetworkClient()
        given(network).request(.any).willProduce { @Sendable request in
            seen.add(request)
            let path = request.url?.path ?? ""
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer ya29.stale" { return (Data(), StubbedProvider.response(401)) }
            guard let answer = answers.first(where: { path.hasSuffix($0.key) })?.value else { return (Data(), StubbedProvider.response(404)) }
            return (Data(answer.1.utf8), StubbedProvider.response(answer.0))
        }
        let definition = try ProviderFactory.builtIn("antigravity")
        let provider = Provider(definition: definition, settings: InMemoryProviderSettings(), makeDataSource: { source, _ in
            DataSources.make(source, providerId: definition.id, cliExecutor: commands, network: network,
                             makeTransport: { _, _, _, _ in MockRPCTransport() },
                             keychain: StubKeychain { service, account in
                                 guard let keychain = login.value, service == "gemini", account == "antigravity" else { return nil }
                                 return "go-keyring-base64:" + Data(keychain.utf8).base64EncodedString()
                             },
                             scripts: ProviderFactory.builtInScripts, environment: { _ in nil },
                             homeDirectory: FileManager.default.temporaryDirectory,
                             running: running ? [app] : [],
                             now: { Date() })
        })
        if let source { provider.configuration.use(source) }
        return provider
    }

    @Test func `should offer App, Cloud, and CLI as separate data sources with App as default`() throws {
        let definition = try ProviderFactory.builtIn("antigravity")
        #expect(definition.defaultDataSource == "local")
        #expect(definition.dataSources.map(\.kind) == ["local", "cloud", "cli"])
        #expect(definition.dataSources.map(\.label) == ["App", "Cloud", "CLI"])
        #expect(definition.dataSources.allSatisfy { $0.fallback == nil && $0.fallbackOn.isEmpty })
    }

    @Test func `should keep Antigravity's name, on by default, with no dashboard and no account form`() throws {
        let provider = try make()
        #expect(provider.name == "Antigravity")
        #expect(!provider.defaultAccount.isPaused)
        #expect(provider.plainDashboardURL == nil)
        #expect(provider.accounts.form.isEmpty)
    }

    // MARK: - The running app

    @Test func `should show the running app's shared pools with their stated windows`() async throws {
        let seen = Seen()
        let provider = try make(source: "local", answers: ["RetrieveUserQuotaSummary": (200, #"{"response":\#(Self.summary)}"#)], seen: seen)
        let quotas = try await provider.refreshPlain().quotas
        #expect(quotas.map(\.quotaType) == [.session, .weekly, .modelSpecific("Claude 5h"), .modelSpecific("Claude 7d")])
        #expect(quotas.map(\.percentRemaining) == [80, 60, 40, 20])
        // A 5-hour bucket is 5 hours — the probe called the 3p one a week.
        #expect(quotas.map { $0.window?.length } == [18000, 604800, 18000, 604800])
        let request = try #require(seen.requests.first)
        #expect(request.url?.absoluteString == "https://127.0.0.1:42135/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary")
        #expect(request.value(forHTTPHeaderField: "X-Codeium-Csrf-Token") == "9f808dbe-cb96-4829")
    }

    @Test func `should show the separately reported weekly model pool`() async throws {
        let provider = try make(source: "local", answers: ["RetrieveUserQuotaSummary": (200, #"{"response":\#(Self.summaryWithArgon)}"#)])
        let quotas = try await provider.refreshPlain().quotas
        #expect(quotas.map(\.quotaType) == [.session, .weekly, .modelSpecific("Claude 5h"), .modelSpecific("Claude 7d"), .modelSpecific("Argon Weekly")])
        #expect(quotas.map(\.percentRemaining) == [100, 100, 100, 100, 95])
        #expect(quotas.map { $0.window?.length } == [18000, 604800, 18000, 604800, 604800])
    }

    @Test func `should show a quota per model with the plan and email when an older app answers`() async throws {
        let snapshot = try await make(source: "local", answers: ["GetUserStatus": (200, Self.userStatus)]).refreshPlain()
        #expect(snapshot.quotas.map(\.quotaType) == [.modelSpecific("Claude Sonnet"), .modelSpecific("Gemini Pro")])
        #expect(snapshot.quotas.map(\.percentRemaining) == [75, 50])
        #expect(snapshot.quotas[1].resetsAt == Date(timeIntervalSince1970: 1735689600))
        #expect(snapshot.accountEmail == "user@example.com")
        #expect(snapshot.accountTier == .custom("PRO"))
    }

    // MARK: - The agy CLI

    @Test func `should read shared quota pools from agy CLI without the desktop app or Keychain`() async throws {
        let seen = Seen()
        let provider = try make(source: "cli", running: false, cliOutput: Self.cliUsageJSON, seen: seen)
        let quotas = try await provider.refreshPlain().quotas
        #expect(quotas.map(\.quotaType) == [.session, .weekly, .modelSpecific("Claude 5h"), .modelSpecific("Claude 7d")])
        #expect(quotas.map { Int($0.percentRemaining.rounded()) } == [42, 85, 100, 100])
        #expect(quotas.map { $0.window?.length } == [18000, 604800, 18000, 604800])
        #expect(quotas[0].resetsAt != nil)
        #expect(quotas[1].resetsAt != nil)
        // Epoch-zero reset_time ("1970-01-01T00:00:00Z") means unused 100% pool, not a reset in 1970.
        #expect(quotas[2].resetsAt == nil)
        #expect(quotas[3].resetsAt == nil)
        let call = try #require(seen.commands.first)
        #expect(call.args == ["-p", "/usage", "--output-format", "json"])
    }

    @Test func `should skip disabled buckets and ignore stderr lines around agy CLI JSON`() async throws {
        let output = """
        [agy] notice: checking update
        {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini","buckets":[{"id":"gemini-5h","remaining_fraction":0.7,"reset_time":"2026-12-01T11:13:58Z"},{"id":"gemini-weekly","remaining_fraction":0,"disabled":true}]}]}}}
        """
        let provider = try make(source: "cli", running: false, cliOutput: output)
        let quotas = try await provider.refreshPlain().quotas
        #expect(quotas.map(\.quotaType) == [.session])
        #expect(Int(quotas[0].percentRemaining.rounded()) == 70)
    }

    @Test func `should ask for sign-in when agy exits zero with a sign-in error`() async throws {
        let output = #"{"status":"ERROR","error":"You are currently not signed in."}"#
        let provider = try make(source: "cli", running: false, cliOutput: output)
        await #expect(throws: UsageError.authenticationRequired) {
            try await provider.refreshPlain()
        }
    }

    @Test(arguments: ["You are currently not signed in.", "The request timed out."])
    func `should report the exit code when agy exits nonzero with a JSON error`(message: String) async throws {
        let output = #"{"status":"ERROR","error":"\#(message)"}"#
        let provider = try make(source: "cli", running: false, cliOutput: output, cliExitCode: 1)
        await #expect(throws: UsageError.executionFailed("`agy` exited with code 1")) {
            try await provider.refreshPlain()
        }
    }

    @Test func `should report CLI not found when CLI is selected and agy isn't installed`() async throws {
        let provider = try make(source: "cli", running: false)
        #expect(await provider.isPlainAvailable() == false)
        await #expect(throws: UsageError.cliNotFound("agy")) {
            try await provider.refreshPlain()
        }
    }

    @Test func `should be available when CLI is selected and agy is installed even with no desktop app`() async throws {
        let provider = try make(source: "cli", running: false, cliOutput: Self.cliUsageJSON)
        #expect(await provider.isPlainAvailable())
    }

    @Test func `should ignore the agy process when App is selected`() async throws {
        let provider = try make(source: "local", app: Self.agyProcess)
        #expect(await provider.isPlainAvailable() == false)
    }

    // MARK: - Cloud: Google, with its saved login

    @Test func `should show Google's quota with the saved login when Cloud is selected`() async throws {
        let seen = Seen()
        let provider = try make(source: "cloud", running: false, answers: [
            "retrieveUserQuotaSummary": (200, Self.summary),
            "loadCodeAssist": (200, #"{"paidTier":{"name":"Ultra"}}"#),
        ], keychain: #"{"token":{"access_token":"ya29.valid","refresh_token":"1//r","expiry":"2030-01-01T00:00:00Z"}}"#, seen: seen)
        let snapshot = try await provider.refreshPlain()
        #expect(snapshot.quotas.count == 4)
        #expect(snapshot.accountTier == .custom("ULTRA"))
        let first = try #require(seen.requests.first)
        #expect(first.url?.host == "daily-cloudcode-pa.googleapis.com")
        #expect(first.value(forHTTPHeaderField: "Authorization") == "Bearer ya29.valid")
    }

    @Test func `should show Gemini's pool from the model list when Google's summary leaves it out`() async throws {
        let provider = try make(source: "cloud", running: false, answers: [
            "retrieveUserQuotaSummary": (200, Self.summaryWithoutGemini),
            "fetchAvailableModels": (200, Self.models),
        ], keychain: #"{"token":{"access_token":"ya29.valid","refresh_token":"1//r"}}"#)
        let quotas = try await provider.refreshPlain().quotas
        #expect(quotas.map(\.quotaType) == [.modelSpecific("Claude 5h"), .modelSpecific("Claude 7d"), .modelSpecific("Gemini 5h")])
        #expect(quotas.map { Int($0.percentRemaining.rounded()) } == [0, 48, 95])
    }

    @Test func `should fetch missing 5h quotas from model list when summary only has weekly buckets`() async throws {
        let partialSummary = #"{"groups":[{"displayName":"Gemini Models","buckets":[{"bucketId":"gemini-weekly","window":"weekly","remainingFraction":0.8,"resetTime":"2025-01-07T00:00:00Z"},{"bucketId":"gemini-argon-wtu-weekly","window":"weekly","remainingFraction":0.9,"resetTime":"2025-01-07T00:00:00Z"}]}]}"#
        let modelsWithArgon = #"{"models":{"gemini-3-flash":{"displayName":"Gemini 3 Flash","quotaInfo":{"remainingFraction":0.75,"resetTime":"2026-10-31T12:46:31Z"}},"gemini-argon":{"displayName":"Argon","quotaInfo":{"remainingFraction":0.5,"resetTime":"2026-10-31T12:46:31Z"}}}}"#
        let provider = try make(source: "cloud", running: false, answers: [
            "retrieveUserQuotaSummary": (200, partialSummary),
            "fetchAvailableModels": (200, modelsWithArgon),
        ], keychain: #"{"token":{"access_token":"ya29.valid","refresh_token":"1//r"}}"#)
        let quotas = try await provider.refreshPlain().quotas
        #expect(quotas.map(\.quotaType) == [.weekly, .modelSpecific("Argon Weekly"), .modelSpecific("Gemini 5h"), .modelSpecific("Argon 5h")])
        #expect(quotas.map { Int($0.percentRemaining.rounded()) } == [80, 90, 75, 50])
    }

    @Test func `should extract Argon 5h from model list when summary has Gemini 5h`() async throws {
        let summaryWithGemini = #"{"groups":[{"displayName":"Gemini","buckets":[{"bucketId":"gemini-5h","remainingFraction":0.8,"resetTime":"2025-01-01T05:00:00Z"},{"bucketId":"gemini-weekly","remainingFraction":0.6,"resetTime":"2025-01-07T00:00:00Z"}]}]}"#
        let modelsWithArgon = #"{"models":{"gemini-3-flash":{"displayName":"Gemini 3 Flash","quotaInfo":{"remainingFraction":0.75,"resetTime":"2026-10-31T12:46:31Z"}},"gemini-argon":{"displayName":"Argon","quotaInfo":{"remainingFraction":0.5,"resetTime":"2026-10-31T12:46:31Z"}}}}"#
        let provider = try make(source: "cloud", running: false, answers: [
            "retrieveUserQuotaSummary": (200, summaryWithGemini),
            "fetchAvailableModels": (200, modelsWithArgon),
        ], keychain: #"{"token":{"access_token":"ya29.valid","refresh_token":"1//r"}}"#)
        let quotas = try await provider.refreshPlain().quotas
        #expect(quotas.map(\.quotaType) == [.session, .weekly, .modelSpecific("Argon 5h")])
        #expect(quotas.map { Int($0.percentRemaining.rounded()) } == [80, 60, 50])
    }

    @Test func `should ask to sign in when the saved login is refused and agy isn't there to renew it`() async throws {
        let provider = try make(source: "cloud", running: false, answers: ["retrieveUserQuotaSummary": (401, "")],
                                keychain: #"{"token":{"access_token":"ya29.stale"}}"#)
        await #expect(throws: UsageError.authenticationRequired) {
            try await provider.refreshPlain()
        }
    }

    @Test func `should run agy to renew a saved login Google refuses, then show the quota`() async throws {
        let seen = Seen()
        let provider = try make(source: "cloud", running: false, answers: ["retrieveUserQuotaSummary": (200, Self.summary)],
                                keychain: #"{"token":{"access_token":"ya29.stale","refresh_token":"1//r"}}"#,
                                renewed: #"{"token":{"access_token":"ya29.fresh","refresh_token":"1//r"}}"#, seen: seen)
        let snapshot = try await provider.refreshPlain()
        #expect(snapshot.quotas.count == 4)
        #expect(seen.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer ya29.fresh")
    }

    @Test func `should ask to sign in again when agy's renewed login is refused too`() async throws {
        let provider = try make(source: "cloud", running: false, answers: ["retrieveUserQuotaSummary": (401, "")],
                                keychain: #"{"token":{"access_token":"ya29.stale"}}"#,
                                renewed: #"{"token":{"access_token":"ya29.revoked"}}"#)
        await #expect(throws: UsageError.sessionExpired(hint: "Sign in to Antigravity or run `agy` again.")) {
            try await provider.refreshPlain()
        }
    }

    @Test func `should be unavailable when the app is neither running nor signed in`() async throws {
        #expect(try await make(running: false).isPlainAvailable() == false)
    }

    @Test func `should be available when the app is running without a saved login`() async throws {
        #expect(try await make().isPlainAvailable())
    }

    @Test func `should read Google's quota when Cloud is selected and Antigravity 2.36 runs without a CSRF token`() async throws {
        let seen = Seen()
        let provider = try make(source: "cloud", running: true, app: Self.appWithoutCSRF, answers: [
            "retrieveUserQuotaSummary": (200, Self.summary),
            "loadCodeAssist": (200, #"{"paidTier":{"name":"Ultra"}}"#),
        ], keychain: #"{"token":{"access_token":"ya29.valid","refresh_token":"1//r","expiry":"2030-01-01T00:00:00Z"}}"#, seen: seen)
        let snapshot = try await provider.refreshPlain()
        #expect(snapshot.quotas.count == 4)
        #expect(snapshot.accountTier == .custom("ULTRA"))
        let first = try #require(seen.requests.first)
        #expect(first.url?.host == "daily-cloudcode-pa.googleapis.com")
    }

    @Test func `should not fall back to Cloud when App is active by default and the app has no CSRF token`() async throws {
        let provider = try make(running: true, app: Self.appWithoutCSRF, answers: [
            "retrieveUserQuotaSummary": (200, Self.summary),
        ], keychain: #"{"token":{"access_token":"ya29.valid"}}"#)
        await #expect(throws: UsageError.authenticationRequired) {
            try await provider.refreshPlain()
        }
    }

    @Test func `should run the chosen agy CLI for both CLI quota reads and Cloud token renewal`() throws {
        let definition = try ProviderFactory.builtIn("antigravity").runningCLI("/opt/tools/bin/agy")
        #expect(definition.cli == "/opt/tools/bin/agy")
        guard case .command(let command) = definition.dataSource("cli")?.fetch else {
            Issue.record("Expected a CLI command fetch")
            return
        }
        #expect(command.cli == "/opt/tools/bin/agy")
        #expect(command.args == ["-p", "/usage", "--output-format", "json"])
        guard case .refreshing(_, .cli(let refresh)) = definition.dataSource("cloud")?.credential else {
            Issue.record("Expected a CLI credential refresh")
            return
        }
        #expect(refresh.cli == "/opt/tools/bin/agy")
        #expect(refresh.args == ["models"])
    }

    @Test func `should find agy in ~/.local/bin when it isn't on the PATH`() throws {
        let stub = try StubbedProvider(providerId: "antigravity")
        defer { stub.cleanUp() }
        let path = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/agy").path
        #if os(Windows)
        let localBin = path.replacingOccurrences(of: "\\", with: "/")
        #else
        let localBin = path
        #endif
        let provider = try stub.makeProvider("antigravity", isExecutable: { $0 == localBin }, locate: { _ in nil })

        guard case .command(let command) = provider.configuration.definitionAsRun.dataSource("cli")?.fetch else {
            Issue.record("Expected a CLI command fetch")
            return
        }
        #expect(command.cli == localBin)
        guard case .refreshing(_, .cli(let refresh)) = provider.configuration.definitionAsRun.dataSource("cloud")?.credential else {
            Issue.record("Expected a CLI credential refresh")
            return
        }
        #expect(refresh.cli == localBin)
        #expect(provider.configuration.cliPath == nil)
    }

    @Test func `should be available when the app runs on Windows, its path written with backslashes`() async throws {
        #expect(try await make(source: "local", app: Self.windowsApp).isPlainAvailable())
    }
}
