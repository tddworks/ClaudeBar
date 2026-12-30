@testable import DataSources
import Foundation
import Providers
import Quotas
import Testing

/// Claude's usage history as data: `claude.json`'s `usageHistory` and
/// `claude-prices.json`, run on the old analyzer's fixtures — the same
/// numbers *TODAY'S USAGE* showed before (#190, #207).
@MainActor
@Suite
struct ClaudeUsageHistoryTests {
    private let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private func history() throws -> UsageHistory {
        let definition = try #require(try ProviderFactory.builtIn("claude").defaultAccountHistory)
        return UsageHistory(log: DataSources.makeUsageLog(definition, scripts: ProviderFactory.builtInScripts,
                                                          environment: { _ in nil }, homeDirectory: home))
    }

    private func report() async throws -> DailyUsageReport {
        let history = try history()
        await history.read()
        return try #require(history.report)
    }

    private func write(_ jsonl: String, to name: String = "test-session.jsonl") throws {
        let dir = home.appendingPathComponent(".claude/projects/test-project")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try jsonl.write(to: dir.appendingPathComponent(name), atomically: false, encoding: .utf8)
    }

    /// Claude Code's own config, where its route is.
    private func route(_ json: String) throws {
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try json.write(to: home.appendingPathComponent(".claude.json"), atomically: false, encoding: .utf8)
    }

    private static func stamp(_ date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    private static var yesterdayNoon: Date {
        let calendar = DataSources.calendar()
        return calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: Date()))!.addingTimeInterval(43_200)
    }

    private static func line(_ model: String = "claude-sonnet-4-6", input: Int = 1000, output: Int = 500, cacheWrite: Int = 0,
                             cacheRead: Int = 0, message: String? = nil, request: String? = nil, at: Date = Date(),
                             cwd: String? = nil) -> String {
        let requestId = request.map { #""requestId":"\#($0)","# } ?? ""
        let messageId = message.map { #""id":"\#($0)","# } ?? ""
        let directory = cwd.map { #""cwd":"\#($0)","# } ?? ""
        return #"{"type":"assistant",\#(requestId)"message":{\#(messageId)"model":"\#(model)","usage":{"input_tokens":\#(input),"output_tokens":\#(output),"cache_creation_input_tokens":\#(cacheWrite),"cache_read_input_tokens":\#(cacheRead)}},\#(directory)"timestamp":"\#(stamp(at))"}"#
    }

    @Test func `should show today's tokens and cost from Claude Code's session logs`() async throws {
        try write(Self.line())
        let report = try await report()
        #expect(report.today.totalTokens == 1500)
        #expect(report.today.totalCost == Decimal(string: "0.0105"))
        #expect(report.previous.isEmpty)
    }

    @Test func `should show no usage history when there are no session logs`() async throws {
        let history = try history()
        await history.read()
        #expect(history.report == nil)
    }

    @Test func `should count yesterday's usage apart from today's`() async throws {
        try write([Self.line(), Self.line(input: 2000, output: 1000, at: Self.yesterdayNoon)].joined(separator: "\n"))
        let report = try await report()
        #expect(report.today.totalTokens == 1500)
        #expect(report.previous.totalTokens == 3000)
    }

    @Test func `should show cache tokens, cache savings and the hit rate`() async throws {
        try write(Self.line(cacheWrite: 2000, cacheRead: 1_000_000))
        let today = try await report().today
        #expect([today.inputTokens, today.outputTokens, today.cacheCreationTokens, today.cacheReadTokens] == [1000, 500, 2000, 1_000_000] as [Int])
        #expect(today.cachedSavings == Decimal(string: "2.7"))
        #expect(today.cacheHitRate > 0.99)
    }

    // MARK: - Streamed and copied messages count once (#207)

    @Test func `should count a message once when it is repeated across content blocks (#207)`() async throws {
        let line = Self.line(message: "msg_A", request: "req_1")
        try write([line, line, line].joined(separator: "\n"))
        #expect(try await report().today.totalTokens == 1500)
    }

    @Test func `should count a streamed message at its final size (#207)`() async throws {
        try write([Self.line(output: 1, message: "msg_A", request: "req_1"),
                   Self.line(output: 1, message: "msg_A", request: "req_1", at: Date().addingTimeInterval(0.1)),
                   Self.line(output: 500, message: "msg_A", request: "req_1", at: Date().addingTimeInterval(0.9))].joined(separator: "\n"))
        let today = try await report().today
        #expect(today.outputTokens == 500)
        #expect(today.totalTokens == 1500)
    }

    @Test func `should count a response once when a resumed session copies it into another file (#207)`() async throws {
        let line = Self.line(message: "msg_A", request: "req_1")
        try write(line, to: "session-1.jsonl")
        try write(line, to: "session-2.jsonl")
        #expect(try await report().today.totalTokens == 1500)
    }

    @Test func `should count every line that has no message or request id`() async throws {
        let line = Self.line()
        try write([line, line].joined(separator: "\n"))
        #expect(try await report().today.totalTokens == 3000)
    }

    // MARK: - Quota by project (the record's cwd)

    @Test func `should attribute today's records to the projects they were spent in`() async throws {
        try write([Self.line(message: "a", request: "1", cwd: "/Users/me/workspaces/ClaudeBar/marron"),
                   Self.line(message: "b", request: "2", cwd: "/Users/me/workspaces/api"),
                   Self.line(message: "c", request: "3")].joined(separator: "\n"))
        let today = try await report().today

        #expect(today.projectSplit.map(\.project) == ["api", "marron", ""])
        #expect(today.projectSplit.reduce(0) { $0 + $1.spend.totalTokens } == today.totalTokens)
    }

    // MARK: - Prices from claude-prices.json

    @Test func `should price models as Anthropic lists them, estimating unknown ones at the newest of their family`() async throws {
        // 1M in / 100K out / 1M cache write / 1M cache read each.
        try write([Self.line("claude-sonnet-4-6", input: 1_000_000, output: 100_000, cacheWrite: 1_000_000, cacheRead: 1_000_000, message: "a", request: "1"),
                   Self.line("claude-opus-4-99-20260101", input: 1_000_000, output: 0, message: "b", request: "2"),
                   Self.line("claude-sonnet-6", input: 1_000_000, output: 0, message: "d", request: "4"),
                   Self.line("glm-4.6", input: 1_000_000, output: 0, message: "c", request: "3")].joined(separator: "\n"))
        // Sonnet $8.55, an unknown Opus at Opus 5.6's $4 input, an unknown Sonnet at Sonnet 5.6's $2,
        // a paid gateway's model at the Sonnet estimate $3.
        #expect(try await report().today.totalCost == Decimal(string: "17.55"))
    }

    @Test func `should price Opus 5.6 and Sonnet 5.6 at their own prices, never as Opus 5 and Sonnet 5`() async throws {
        // 1M in / 1M out / 5M cache writes / 100M cache reads each.
        try write([Self.line("claude-opus-5-6", input: 1_000_000, output: 1_000_000, cacheWrite: 5_000_000, cacheRead: 100_000_000, message: "a", request: "1"),
                   Self.line("claude-sonnet-5-6", input: 1_000_000, output: 1_000_000, cacheWrite: 5_000_000, cacheRead: 100_000_000, message: "b", request: "2"),
                   Self.line("claude-opus-5-20260901", input: 1_000_000, output: 0, message: "c", request: "3")]
            .joined(separator: "\n"))
        let today = try await report().today
        let cost = Dictionary(uniqueKeysWithValues: today.lines.map { ($0.model, $0.spend.cost) })
        // $4 + $20 + 5 × $5 + 100 × $0.20.
        #expect(cost["claude-opus-5-6"] == 69)
        // $2 + $10 + 5 × $2.50 + 100 × $0.10.
        #expect(cost["claude-sonnet-5-6"] == Decimal(string: "34.5"))
        // Opus 5 itself, dated, keeps its own $5.
        #expect(cost["claude-opus-5-20260901"] == 5)
        // 100 × ($4 − $0.20) + 100 × ($2 − $0.10).
        #expect(today.cachedSavings == 570)
    }

    @Test(arguments: ["claude-fable-5-2", "claude-mythos-5-2", "claude-fable-5-3", "claude-mythos-5-3"])
    func `should price Fable 5.2 and Mythos 5.2 at their own prices, and an unlisted newer one like them`(model: String) async throws {
        // 1M in / 1M out / 5M cache writes / 100M cache reads.
        try write(Self.line(model, input: 1_000_000, output: 1_000_000, cacheWrite: 5_000_000, cacheRead: 100_000_000))
        // $8 + $40 + 5 × $10 + 100 × $0.20.
        #expect(try await report().today.totalCost == 118)
    }

    @Test func `should price the current models at today's list prices`() async throws {
        try write([Self.line("claude-opus-5-5", input: 1_000_000, output: 100_000, message: "a", request: "1"),
                   Self.line("claude-haiku-4-5-20251001", input: 1_000_000, output: 0, cacheRead: 1_000_000, message: "b", request: "2")]
            .joined(separator: "\n"))
        // Opus 5.5: $4 + $2; Haiku 4.5, dated: $1 + $0.10 of cache reads.
        #expect(try await report().today.totalCost == Decimal(string: "7.1"))
    }

    @Test func `should price Sonnet 5.5 cache reads, a short Haiku 5.5 prompt, and a newer Haiku as the current one`() async throws {
        try write([Self.line("claude-sonnet-5-5", input: 0, output: 0, cacheRead: 1_000_000, message: "a", request: "1"),
                   Self.line("claude-haiku-5-5", input: 50_000, output: 1_000_000, cacheRead: 50_000, message: "b", request: "2"),
                   Self.line("claude-haiku-6", input: 1_000_000, output: 0, message: "c", request: "3")]
            .joined(separator: "\n"))
        // Sonnet 5.5 reads at 0.05× input: $0.10. Haiku 5.5's 100,000-token prompt at its
        // up-to-100K prices: $0.005 + $0.50 + $0.0005. An unlisted Haiku as Haiku 5.5:
        // its 1M-token prompt at the over-100K $0.50.
        #expect(try await report().today.totalCost == Decimal(string: "1.1055"))
    }

    @Test func `should price a Haiku 5.5 request over 100,000 prompt tokens at the higher prices, cache reads and writes included`() async throws {
        try write([Self.line("claude-haiku-5-5", input: 100_000, output: 1_000_000, message: "a", request: "1"),
                   Self.line("claude-haiku-5-5", input: 1_000, output: 0, cacheRead: 100_000, message: "b", request: "2"),
                   Self.line("claude-haiku-5-5", input: 0, output: 1_000_000, cacheWrite: 200_000, message: "c", request: "3")]
            .joined(separator: "\n"))
        // Exactly 100,000: $0.01 + $0.50. Each other request on its own, over: 1,000 in at $0.50
        // and 100,000 reads at $0.05 = $0.0055; 200,000 five-minute writes at $0.625 and 1M out
        // at $2.50 = $2.625.
        #expect(try await report().today.totalCost == Decimal(string: "3.1405"))
    }

    @Test func `should charge the one-hour price for cache writes kept an hour`() async throws {
        let line = #"{"type":"assistant","message":{"model":"claude-opus-5-5","usage":{"input_tokens":1000,"output_tokens":500,"cache_creation_input_tokens":1000000,"cache_read_input_tokens":0,"cache_creation":{"ephemeral_5m_input_tokens":100000,"ephemeral_1h_input_tokens":900000}}},"timestamp":"\#(Self.stamp())"}"#
        try write(line)
        let today = try await report().today
        // Opus 5.5: 0.1M × $5 + 0.9M × $8 of writes, $0.004 in, $0.01 out.
        #expect(today.totalCost == Decimal(string: "7.714"))
        #expect(today.cacheCreationTokens == 1_000_000)
    }

    // MARK: - Local inference costs nothing (#190)

    @Test func `should cost nothing and save nothing when the model is open-weight (#190)`() async throws {
        try write(Self.line("qwen3-coder:30b", cacheRead: 1_000_000))
        let today = try await report().today
        #expect(today.totalCost == 0)
        #expect(today.cachedSavings == 0)
        #expect(today.cacheReadTokens == 1_000_000)
        #expect(today.totalTokens == 1500)
    }

    @Test func `should cost nothing when an unpriced model runs while Claude Code is routed at this Mac (#190)`() async throws {
        try route(#"{"env":{"ANTHROPIC_BASE_URL":"http://localhost:11434"}}"#)
        try write(Self.line("acme-internal-7b", cacheRead: 1_000_000))
        let today = try await report().today
        #expect(today.totalCost == 0)
        #expect(today.cachedSavings == 0)
    }

    @Test func `should treat Claude Code as local when only its providers list a local route (#190)`() async throws {
        try route(#"{"providers":[{"base_url":"https://api.anthropic.com"},{"env":{"ANTHROPIC_BASE_URL":"http://[::1]:11434"}}]}"#)
        try write(Self.line("some-unknown-model"))
        #expect(try await report().today.totalCost == 0)
    }

    @Test func `should keep the estimate when a remote route outranks a local provider entry`() async throws {
        try route(#"{"env":{"ANTHROPIC_BASE_URL":"https://api.z.ai/api/anthropic"},"providers":[{"base_url":"http://localhost:11434"}]}"#)
        try write(Self.line("some-unknown-model"))
        #expect(try await report().today.totalCost == Decimal(string: "0.0105"))
    }

    @Test func `should keep a known Anthropic model's list price on a local route`() async throws {
        try route(#"{"env":{"ANTHROPIC_BASE_URL":"http://127.0.0.1:1234"}}"#)
        try write(Self.line())
        #expect(try await report().today.totalCost == Decimal(string: "0.0105"))
    }

    @Test func `should keep yesterday's estimate when Claude Code is routed locally only now`() async throws {
        try route(#"{"env":{"ANTHROPIC_BASE_URL":"http://localhost:11434"}}"#)
        try write(Self.line("some-unknown-model", at: Self.yesterdayNoon))
        let report = try await report()
        #expect(report.today.isEmpty)
        #expect(report.previous.totalCost == Decimal(string: "0.0105"))
        #expect(report.previous.totalTokens == 1500)
    }

    // MARK: - Each login reads its own folder

    /// Claude with one added login in `work`, every history over `home`.
    private func provider(work: URL) throws -> Provider {
        let definition = try ProviderFactory.builtIn("claude")
        let make = { (history: UsageLog.Definition) in
            UsageHistory(log: DataSources.makeUsageLog(history, scripts: ProviderFactory.builtInScripts,
                                                       environment: { _ in nil }, homeDirectory: self.home))
        }
        return Provider(
            definition: definition, settings: InMemoryProviderSettings(),
            accounts: [ProviderAccountConfig(accountId: "work", label: "", email: "work@example.com",
                                             probeConfig: ["folder": work.path, "accountId": "work@example.com", "credentialService": "fixture-work"])],
            makeDataSource: { source, _ in DataSources.make(source, providerId: "claude") },
            usageHistory: definition.defaultAccountHistory.map(make),
            makeUsageHistory: { history, _ in make(history) }
        )
    }

    @Test func `should show an added login the usage from its own config folder, never the default's`() async throws {
        let work = home.appendingPathComponent("work-claude")
        try FileManager.default.createDirectory(at: work.appendingPathComponent("projects/p"), withIntermediateDirectories: true)
        try Self.line(input: 2000, output: 1000).write(to: work.appendingPathComponent("projects/p/s.jsonl"), atomically: false, encoding: .utf8)
        try write(Self.line())
        let provider = try provider(work: work)
        let added = try #require(provider.accounts.first { !$0.isDefault })

        await provider.defaultAccount.usageHistory?.read()
        await added.usageHistory?.read()

        #expect(provider.defaultAccount.usageHistory?.report?.today.totalTokens == 1500)
        #expect(added.usageHistory?.report?.today.totalTokens == 3000)
        #expect(added.usageHistory !== provider.defaultAccount.usageHistory)
    }

    @Test func `should cost nothing when an added login's own folder routes Claude Code at this Mac`() async throws {
        let work = home.appendingPathComponent("work-claude")
        try FileManager.default.createDirectory(at: work.appendingPathComponent("projects/p"), withIntermediateDirectories: true)
        try Self.line("acme-internal-7b").write(to: work.appendingPathComponent("projects/p/s.jsonl"), atomically: false, encoding: .utf8)
        try #"{"env":{"ANTHROPIC_BASE_URL":"http://localhost:11434"}}"#.write(to: work.appendingPathComponent(".claude.json"), atomically: false, encoding: .utf8)
        let added = try #require(try provider(work: work).accounts.first { !$0.isDefault })

        await added.usageHistory?.read()

        #expect(added.usageHistory?.report?.today.totalCost == 0)
    }

    @Test func `should drop an added login's usage history when the login is removed`() throws {
        let provider = try provider(work: home.appendingPathComponent("work-claude"))
        let added = try #require(provider.accounts.first { !$0.isDefault })
        #expect(added.usageHistory != nil)

        provider.accounts.remove(added)

        #expect(added.usageHistory == nil)
    }

    @Test func `should read an added login's logs and route from its config folder, and have no history without one`() throws {
        let own = try #require(try ProviderFactory.builtIn("claude").usageHistory(forAccount: ["folder": "/tmp/work"]))
        #expect(own.records.source == .files(glob: "/tmp/work/projects/**/*.jsonl", format: .jsonLines))
        #expect(own.freeWhen?.localEndpoint?.file == "/tmp/work/.claude.json")
        #expect(own.freeWhen?.localEndpoint?.url.count == 2)
        #expect(try ProviderFactory.builtIn("claude").usageHistory(forAccount: [:]) == nil)
    }

    @Test func `should leave the Mac's other apps out of an added login's history`() throws {
        #expect(try ProviderFactory.builtIn("claude").usageHistory?.otherApps?.map(\.label) == ["Claude Desktop"])
        #expect(try ProviderFactory.builtIn("claude").usageHistory(forAccount: ["folder": "/tmp/work"])?.otherApps == nil)
    }

    // MARK: - Claude Desktop's buddy-tokens.json (#198)

    private func desktop() async throws -> UsageHistory {
        let definition = try #require(try ProviderFactory.builtIn("claude").defaultAccountHistory)
        var platform = Platform.current
        platform.applicationData = { home, _ in home.appendingPathComponent("Library/Application Support") }
        let fixturePlatform = platform
        let history = UsageHistory(definition, login: "claude", log: {
            DataSources.makeUsageLog($0, platform: fixturePlatform, scripts: ProviderFactory.builtInScripts,
                                    environment: { _ in nil }, homeDirectory: home)
        })
        await history.read()
        return try #require(history.otherApps.first)
    }

    private func buddyTokens(_ body: String) throws {
        let dir = home.appendingPathComponent("Library/Application Support/Claude")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try body.write(to: dir.appendingPathComponent("buddy-tokens.json"), atomically: false, encoding: .utf8)
    }

    private static func day(daysAgo: Int = 0) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = DataSources.timeZone()
        return formatter.string(from: DataSources.calendar().date(byAdding: .day, value: -daysAgo, to: Date())!)
    }

    @Test func `should show Claude Desktop's tokens today as their own history, with no cost (#198)`() async throws {
        try write(Self.line())
        try buddyTokens(#"{"tokens-today": {"date": "\#(Self.day())", "tokens": 74422}}"#)

        let desktop = try await desktop()

        #expect(desktop.label == "Claude Desktop")
        #expect(desktop.report?.today.totalTokens == 74_422)
        #expect(desktop.knowsCost == false)
    }

    @Test func `should count Claude Desktop's tokens as yesterday's, with nothing today yet, when it wrote them yesterday`() async throws {
        try buddyTokens(#"{"tokens-today": {"date": "\#(Self.day(daysAgo: 1))", "tokens": 61210}}"#)

        let report = try #require(try await desktop().report)

        #expect(report.previous.totalTokens == 61_210)
        #expect(report.today.isEmpty)
    }

    @Test(arguments: [
        "{ nope",
        #"{"something-else": {}}"#,
        #"{"tokens-today": {"tokens": 100}}"#,
        #"{"tokens-today": {"date": "May 28 2026", "tokens": 100}}"#,
        #"{"tokens-today": {"date": "2026-02-30", "tokens": 100}}"#,
        #"{"tokens-today": {"date": "2099-12-31", "tokens": 100}}"#,
    ])
    func `should show nothing for Claude Desktop when its tokens file changes shape`(body: String) async throws {
        try buddyTokens(body)
        #expect(try await desktop().report == nil)
    }

    @Test(arguments: ["-5", "74422.5"])
    func `should show nothing for Claude Desktop when its token count is negative or fractional`(count: String) async throws {
        try buddyTokens(#"{"tokens-today": {"date": "\#(Self.day())", "tokens": \#(count)}}"#)
        #expect(try await desktop().report == nil)
    }

    @Test func `should show nothing for Claude Desktop when it isn't on this Mac`() async throws {
        #expect(try await desktop().report == nil)
    }

    @Test
    func `should count Claude Desktop tokens from the app data folder supplied to the factory`() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        let appData = home.appendingPathComponent("Controlled App Data")
        let file = appData.appendingPathComponent("Claude/buddy-tokens.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"tokens-today":{"date":"2026-10-13","tokens":74422}}"#.utf8).write(to: file)
        // The old Mac location contains a different total, so choosing it is observable.
        try buddyTokens(#"{"tokens-today":{"date":"2026-10-13","tokens":123}}"#)
        var platform = Platform.current
        platform.applicationData = { _, _ in appData }
        let definition = try #require(try ProviderFactory.builtIn("claude").usageHistory?.otherApps?.first).definition
        let calendar = DataSources.calendar()
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 13, hour: 12)))
        // Log discovery filters by modification date; the date-only record is parsed in the person's zone.
        for fixture in [file, home.appendingPathComponent("Library/Application Support/Claude/buddy-tokens.json")] {
            try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: fixture.path)
        }
        let log = DataSources.makeUsageLog(definition, platform: platform, environment: { _ in nil },
                                          homeDirectory: home, now: { now })

        let today = try #require(await log.days(last: 1).first)
        #expect(today.totalTokens == 74_422)
        #expect(today.totalCost == 0)
        #expect(!log.knowsCost)
    }

    #if os(Windows)
    @Test(arguments: [nil, "", "redirected"] as [String?])
    func `should count Claude Desktop tokens from Windows app data including redirected APPDATA`(_ appDataValue: String?) async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        let appData = appDataValue == "redirected"
            ? home.appendingPathComponent("Redirected App Data")
            : home.appendingPathComponent("AppData/Roaming")
        let file = appData.appendingPathComponent("Claude/buddy-tokens.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"tokens-today":{"date":"2026-10-13","tokens":61210}}"#.utf8).write(to: file)
        try buddyTokens(#"{"tokens-today":{"date":"2026-10-13","tokens":123}}"#)
        let environment: @Sendable (String) -> String? = { name in
            guard name == "APPDATA" else { return nil }
            return appDataValue == "redirected" ? appData.path : appDataValue
        }
        let definition = try #require(try ProviderFactory.builtIn("claude").usageHistory?.otherApps?.first).definition
        let calendar = DataSources.calendar()
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 13, hour: 12)))
        for fixture in [file, home.appendingPathComponent("Library/Application Support/Claude/buddy-tokens.json")] {
            try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: fixture.path)
        }
        let log = DataSources.makeUsageLog(definition, platform: .current, environment: environment,
                                          homeDirectory: home, now: { now })

        let today = try #require(await log.days(last: 1).first)
        #expect(today.totalTokens == 61_210)
        #expect(today.totalCost == 0)
    }
    #endif
}
