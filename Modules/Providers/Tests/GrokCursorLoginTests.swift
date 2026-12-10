import DataSources
import Foundation
import Mockable
import Providers
import Quotas
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A login `grok` 2.x made: issued by Cursor, read by asking `grok` itself (#748).
/// The answer's shape is the one reported from CLI 2.0.6; the values are made up.
@MainActor @Suite
struct GrokCursorLoginTests {
    private static let answer = #"{"status":"ok","plan":"Premium","period":"weekly","usedPercent":26,"resetsAt":"2026-12-06T14:10:02Z","payAsYouGo":{"mode":"unlimited","usedCents":0},"partialFailure":null}"#
    private nonisolated static let billing = Data(#"{"config":{"currentPeriod":{"type":"USAGE_PERIOD_TYPE_WEEKLY"},"creditUsagePercent":96}}"#.utf8)

    private static let cursorLogin: [String: Any] = [
        "key": "cursor-token", "refresh_token": "cursor-refresh", "auth_mode": "oidc",
        "oidc_issuer": "https://cursor.com", "expires_at": "2099-01-01T00:00:00Z", "email": NSNull(),
    ]
    private static func xaiLogin(expiresAt: String) -> [String: Any] {
        ["key": "xai-token", "refresh_token": "xai-refresh", "oidc_issuer": "https://auth.x.ai",
         "oidc_client_id": "client", "expires_at": expiresAt, "email": "user@example.com"]
    }

    private func home(_ logins: [String: [String: Any]]) throws -> URL {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("grok-cursor-\(UUID().uuidString)")
        let folder = home.appendingPathComponent(".grok")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: logins).write(to: folder.appendingPathComponent("auth.json"))
        return home
    }

    /// Grok with `grok` answering `output`. The network answers xAI's billing
    /// to xAI's token only, so a Cursor token sent there fails the refresh.
    private func make(home: URL, output: String = answer, exitCode: Int32 = 0, installed: Bool = true) throws -> Provider {
        let cli = MockCLIExecutor()
        given(cli).locate(.any).willReturn(installed ? "/usr/local/bin/grok" : nil)
        given(cli).execute(binary: .any, args: .any, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willProduce { @Sendable _, args, _, _, _, _ in
                guard args == ["usage", "--json"] else { throw UsageError.executionFailed("Unexpected grok command") }
                return CLIResult(output: output, exitCode: exitCode)
            }
        let network = MockNetworkClient()
        given(network).request(.any).willProduce { @Sendable request in
            let isXAI = request.value(forHTTPHeaderField: "Authorization") == "Bearer xai-token"
            if !isXAI { Issue.record("A Cursor login was sent to \(request.url?.host ?? "?")") }
            return (Self.billing, HTTPURLResponse(url: request.url!, statusCode: isXAI ? 200 : 401, httpVersion: nil, headerFields: nil)!)
        }
        return Provider(definition: try ProviderFactory.builtIn("grok"), settings: InMemoryProviderSettings(), makeDataSource: { source, _ in
            DataSources.make(source, providerId: "grok", cliExecutor: cli, network: network,
                             makeTransport: { _, _, _, _ in MockRPCTransport() }, scripts: ProviderFactory.builtInScripts,
                             environment: { _ in nil }, homeDirectory: home, now: { Date() })
        })
    }

    @Test func `should show the plan and what is left of the week when Grok was signed in through Cursor`() async throws {
        let home = try home(["cursor::session": Self.cursorLogin])
        defer { try? FileManager.default.removeItem(at: home) }
        let grok = try make(home: home)

        #expect(await grok.isPlainAvailable())
        let usage = try await grok.refreshPlain()

        #expect(usage.quotas.count == 1)
        let week = try #require(usage.quota(for: .weekly))
        #expect(week.percentRemaining == 74)
        #expect(week.resetsAt == ISO8601DateFormatter().date(from: "2026-12-06T14:10:02Z"))
        #expect(week.windowDuration == 604_800)
        #expect(usage.accountTier == .custom("Premium"))
        #expect(grok.defaultAccount.lastError == nil)
    }

    @Test func `should pass Test Connection when Grok was signed in through Cursor`() async throws {
        let home = try home(["cursor::session": Self.cursorLogin])
        defer { try? FileManager.default.removeItem(at: home) }

        #expect(try await make(home: home).testConnection().get().text == Self.answer)
    }

    @Test func `should ask grok when an expired xAI login is left beside the Cursor one`() async throws {
        let home = try home(["cursor::session": Self.cursorLogin, "https://auth.x.ai::client": Self.xaiLogin(expiresAt: "2026-12-04T00:00:00Z")])
        defer { try? FileManager.default.removeItem(at: home) }

        #expect(try await make(home: home).refreshPlain().quota(for: .weekly)?.percentRemaining == 74)
    }

    @Test func `should keep asking xAI, without grok installed, for a login xAI issued`() async throws {
        let home = try home(["https://auth.x.ai::client": Self.xaiLogin(expiresAt: "2099-01-01T00:00:00Z")])
        defer { try? FileManager.default.removeItem(at: home) }

        #expect(try await make(home: home, installed: false).refreshPlain().quota(for: .weekly)?.percentRemaining == 4)
    }

    @Test func `should ask to sign in, never starting grok, when there is no login`() async throws {
        let home = try home([:])
        defer { try? FileManager.default.removeItem(at: home) }
        let grok = try make(home: home)

        #expect(await grok.isPlainAvailable() == false)
        await #expect(throws: UsageError.authenticationRequired) { try await grok.refreshPlain() }
    }

    @Test func `should say grok is missing when a Cursor login has no grok to ask`() async throws {
        let home = try home(["cursor::session": Self.cursorLogin])
        defer { try? FileManager.default.removeItem(at: home) }

        await #expect(throws: UsageError.cliNotFound("grok")) { try await make(home: home, installed: false).refreshPlain() }
    }

    @Test func `should name a monthly limit without guessing the month's length`() async throws {
        let home = try home(["cursor::session": Self.cursorLogin])
        defer { try? FileManager.default.removeItem(at: home) }

        let usage = try await make(home: home, output: #"{"status":"ok","period":"monthly","usedPercent":10}"#).refreshPlain()

        #expect(usage.quotas.first?.quotaType.displayName == "Monthly")
        #expect(usage.quotas.first?.percentRemaining == 90)
        #expect(usage.quotas.first?.windowDuration == nil)
    }

    @Test func `should read the usage when grok prints a notice around it`() async throws {
        let home = try home(["cursor::session": Self.cursorLogin])
        defer { try? FileManager.default.removeItem(at: home) }

        let usage = try await make(home: home, output: "Starting the background service\n\(Self.answer)\nUpdate available\n").refreshPlain()

        #expect(usage.quota(for: .weekly)?.percentRemaining == 74)
    }

    @Test(arguments: [#"{"status":"ok","period":"weekly","usedPercent":null}"#, #"{"status":"unavailable"}"#, "no usage"])
    func `should fail rather than show a full allowance when grok reports no percentage`(_ output: String) async throws {
        let home = try home(["cursor::session": Self.cursorLogin])
        defer { try? FileManager.default.removeItem(at: home) }

        await #expect(throws: UsageError.self) { try await make(home: home, output: output).refreshPlain() }
    }

    @Test func `should ask to run grok login when grok says it isn't signed in`() async throws {
        let home = try home(["cursor::session": Self.cursorLogin])
        defer { try? FileManager.default.removeItem(at: home) }

        await #expect(throws: UsageError.sessionExpired(hint: "Run `grok login` in terminal to log in again.")) {
            try await make(home: home, output: "Not signed in. To authenticate without a browser, run: grok login --device-code").refreshPlain()
        }
    }

    @Test func `should say where to look when grok usage fails`() async throws {
        let home = try home(["cursor::session": Self.cursorLogin])
        defer { try? FileManager.default.removeItem(at: home) }

        await #expect(throws: UsageError.executionFailed("`grok usage` failed. Run it in terminal to see why.")) {
            try await make(home: home, output: "", exitCode: 1).refreshPlain()
        }
    }

    @Test func `should run grok in an added login's own folder, without this Mac's API key`() throws {
        let sources = try ProviderFactory.builtIn("grok").dataSources(forAccount: ["directory": "/logins/work"])

        guard case .command(let call)? = sources.first(where: { $0.kind == "cli" })?.fetch else {
            Issue.record("An added login has no grok to ask")
            return
        }
        #expect(call.environment.set["GROK_HOME"] == "/logins/work")
        #expect(call.environment.unset.contains("XAI_API_KEY"))
    }
}
