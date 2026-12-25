import DataSources
import Quotas
import Foundation
import Mockable
import Providers
import Testing

/// `codex.json`, run through the real `Provider` and `DataSource` over stubbed
/// connections. The fixtures are the ones today's `CodexUsageProbe`,
/// `CodexAPIUsageProbe` and `DefaultCodexRPCClient` tests use: the definition
/// must give the same usage they gave before those types can be deleted.
@MainActor
@Suite
struct CodexDefinitionTests {

    // MARK: - The definition

    @Test
    func `should offer Codex over RPC first, then the API, with a hidden terminal fallback and OpenAI's usage dashboard`() throws {
        let codex = try ProviderFactory.builtIn("codex")

        #expect(codex.id == "codex")
        #expect(codex.profile.name == "Codex")
        #expect(codex.cli == "codex")
        #expect(codex.dataSources.map(\.kind) == ["rpc", "api", "tty"])
        #expect(codex.defaultDataSource == "rpc")
        #expect(codex.dataSource("rpc")?.fallback?.to == "tty")
        #expect(codex.dataSource("tty")?.hidden == true)
        #expect(codex.profile.links.dashboard == URL(string: "https://platform.openai.com/usage"))
    }

    @Test
    func `should read Codex over RPC until the person picks the API`() throws {
        let rpc = try StubbedProvider(providerId: "codex")
        let api = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { rpc.cleanUp(); api.cleanUp() }

        #expect(try rpc.makeProvider("codex").configuration.activeKind == "rpc")
        #expect(try api.makeProvider("codex").configuration.activeKind == "api")
    }

    // MARK: - RPC

    @Test
    func `should show the session and weekly windows with their resets when Codex answers over RPC`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"planType":"pro","primary":{"usedPercent":30,"resetsAt":1735000000,"windowDurationMins":300},"secondary":{"usedPercent":50,"resetsAt":1735500000}}}}"#)
        let codex = try stub.make("codex")

        let usage = try await codex.refreshPlain()

        #expect(usage.providerId == "codex")
        #expect(usage.quota(for: .session)?.percentRemaining == 70)
        #expect(usage.quota(for: .session)?.resetsAt == Date(timeIntervalSince1970: 1735000000))
        #expect(usage.quota(for: .session)?.windowDuration == TimeInterval(300 * 60))
        #expect(usage.quota(for: .weekly)?.percentRemaining == 50)
        #expect(codex.defaultAccount.answeredBy == "rpc")
        #expect(codex.defaultAccount.lastError == nil)
    }

    @Test
    func `should show Codex's usage over RPC when its login is kept in the Keychain, with no auth.json (#525)`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"planType":"pro","primary":{"usedPercent":30,"resetsAt":1735000000}}}}"#)
        given(stub.cli).locate(.any).willReturn("/usr/local/bin/codex")
        let codex = try stub.make("codex")

        #expect(await codex.isPlainAvailable())
        let usage = try await codex.refreshPlain()

        #expect(usage.quota(for: .session)?.percentRemaining == 70)
        #expect(codex.defaultAccount.answeredBy == "rpc")
    }

    @Test
    func `should show a free plan's session full, labelled Free plan`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"planType":"free"}}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.count == 1)
        #expect(usage.quota(for: .session)?.percentRemaining == 100)
        #expect(usage.quota(for: .session)?.resetText == "Free plan")
    }

    @Test
    func `should show Spark's windows after the session and weekly ones`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"planType":"pro","primary":{"usedPercent":30,"resetsAt":1735000000},"secondary":{"usedPercent":10}},"rateLimitsByLimitId":{"codex":{"limitId":"codex","primary":{"usedPercent":30,"resetsAt":1735000000}},"codex_spark":{"limitId":"codex_spark","limitName":"Codex Spark","primary":{"usedPercent":40,"resetsAt":1735100000},"secondary":{"usedPercent":20,"windowDurationMins":10080}}}}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.count == 4)
        #expect(usage.quotas[0].quotaType == .session)
        #expect(usage.quotas[2].quotaType == .timeLimit("Spark"))
        #expect(usage.quotas[2].percentRemaining == 60)
        #expect(usage.quotas[3].quotaType == .timeLimit("Spark 7d"))
        #expect(usage.quotas[3].percentRemaining == 80)
        #expect(usage.quotas[3].windowDuration == TimeInterval(10080 * 60))
    }

    @Test
    func `should show a Pro plan's only window, a week long, as Weekly, not Session, over RPC`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"limitId":"codex","planType":"pro","primary":{"usedPercent":32,"windowDurationMins":10080,"resetsAt":1793901579},"secondary":null}}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.map(\.quotaType) == [.weekly])
        #expect(usage.quota(for: .weekly)?.percentRemaining == 68)
        #expect(usage.quota(for: .weekly)?.windowDuration == TimeInterval(10080 * 60))
    }

    @Test
    func `should show the plan Codex reports over RPC`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"planType":"plus","primary":{"usedPercent":30,"windowDurationMins":300}}}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.accountTier == .custom("PLUS"))
    }

    @Test
    func `should show how many usage limit resets are available over RPC, none included`() async throws {
        for (count, shown) in [(1, "1"), (0, "0")] {
            let stub = try StubbedProvider(providerId: "codex")
            defer { stub.cleanUp() }
            stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"planType":"pro","primary":{"usedPercent":32,"windowDurationMins":10080}},"rateLimitResetCredits":{"availableCount":\#(count),"credits":null}}}"#)

            let usage = try await stub.make("codex").refreshPlain()

            #expect(usage.extensionMetrics == [ExtensionMetric(label: "Usage limit resets", value: shown, unit: "available")])
        }
    }

    @Test
    func `should show no usage limit resets when Codex doesn't say how many there are`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"planType":"plus","primary":{"usedPercent":30}},"rateLimitResetCredits":null}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.extensionMetrics == nil)
    }

    @Test
    func `should show the credits balance Codex reports over RPC, in credits with no limit`() async throws {
        let cases: [(credits: String, shown: [ExtensionMetric]?)] = [
            (#"{"hasCredits":true,"unlimited":false,"balance":"62500.0000000000"}"#, [ExtensionMetric(label: "Credits", value: "62,500", unit: "credits")]),
            (#"{"hasCredits":true,"unlimited":true,"balance":null}"#, [ExtensionMetric(label: "Credits", value: "Unlimited", unit: "")]),
            (#"{"hasCredits":false,"unlimited":false,"balance":"0"}"#, nil),
        ]
        for (credits, shown) in cases {
            let stub = try StubbedProvider(providerId: "codex")
            defer { stub.cleanUp() }
            stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"planType":"pro","primary":{"usedPercent":32,"windowDurationMins":10080},"credits":\#(credits)}}}"#)

            let usage = try await stub.make("codex").refreshPlain()

            #expect(usage.extensionMetrics == shown)
            #expect(usage.costUsage == nil)
        }
    }

    // https://github.com/tddworks/ClaudeBar/issues/783
    /// What `account/rateLimits/read` answered for a member of a Business
    /// workspace who had used all their credits, with the identifiers taken out.
    private static let memberLimitAnswer = #"""
    {"id":2,"result":{"rateLimits":{"limitId":"codex","primary":null,"secondary":null,"credits":{"hasCredits":true,"unlimited":false,"balance":null},"individualLimit":{"unit":"credit","limit":"14000","used":"14000.0","remainingPercent":0,"resetsAt":1799971200},"spendControlReached":true,"planType":"business","rateLimitReachedType":"workspace_member_usage_limit_reached"},"rateLimitResetCredits":{"availableCount":0,"credits":[]}}}
    """#

    @Test
    func `should show a workspace member's monthly credit limit and its reset when Codex reports no windows (#783)`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(Self.memberLimitAnswer)
        given(stub.cli).execute(binary: .any, args: .any, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willThrow(UsageError.executionFailed("TTY not available"))

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.map(\.quotaType) == [.timeLimit("Monthly")])
        #expect(usage.quotas.first?.percentRemaining == 0)
        #expect(usage.quotas.first?.resetsAt == Date(timeIntervalSince1970: 1799971200))
        #expect(usage.accountTier == .custom("BUSINESS"))
    }

    @Test
    func `should show how many credits a workspace member used of their monthly limit (#783)`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(Self.memberLimitAnswer)
        given(stub.cli).execute(binary: .any, args: .any, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willThrow(UsageError.executionFailed("TTY not available"))

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.extensionMetrics == [
            ExtensionMetric(label: "Usage limit resets", value: "0", unit: "available"),
            ExtensionMetric(label: "Monthly credits used", value: "14,000", unit: "credits"),
            ExtensionMetric(label: "Monthly credit limit", value: "14,000", unit: "credits"),
        ])
    }

    @Test
    func `should show a member's monthly limit after the session and weekly windows`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"planType":"business","primary":{"usedPercent":30,"windowDurationMins":300},"secondary":{"usedPercent":50,"windowDurationMins":10080},"individualLimit":{"unit":"credit","limit":"1000","used":"250","remainingPercent":75,"resetsAt":1799971200}}}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.map(\.quotaType) == [.session, .weekly, .timeLimit("Monthly")])
        #expect(usage.quotas.last?.percentRemaining == 75)
    }

    /// Codex sends `remainingPercent: 100` for a member with no cap, and says to ignore it.
    @Test
    func `should show no monthly limit when the member's credits are unlimited`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"planType":"business","primary":{"usedPercent":30,"windowDurationMins":300},"individualLimit":{"unit":"credit","limit":"unlimited","used":"250","remainingPercent":100,"resetsAt":1799971200}}}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.map(\.quotaType) == [.session])
        #expect(usage.extensionMetrics == [ExtensionMetric(label: "Monthly credits used", value: "250", unit: "credits")])
    }

    @Test
    func `should show neither the main bucket twice nor buckets that have no window`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(#"{"id":2,"result":{"rateLimits":{"planType":"pro","primary":{"usedPercent":30}},"rateLimitsByLimitId":{"codex":{"limitId":"codex","primary":{"usedPercent":30}},"codex_spark":{"limitId":"codex_spark","limitName":"Codex Spark"},"codex_other":{"limitId":"codex_other","limitName":"Other","primary":{"usedPercent":5}}}}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.map(\.quotaType) == [.session, .timeLimit("Other")])
        #expect(usage.quotas[1].percentRemaining == 95)
    }

    @Test
    func `should show the terminal's windows, answered by Terminal, when RPC fails`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerRPC(#"{"id":2,"error":{"message":"rate limits are unavailable"}}"#)
        stub.answerTerminal("""
        Account: someone@example.com
        5h limit:  [██████░░░░] 80% left (resets 14:00)
        Weekly limit: [███░░░░░░] 35% left
        """)
        let codex = try stub.make("codex")

        let usage = try await codex.refreshPlain()

        #expect(usage.quota(for: .session)?.percentRemaining == 80)
        #expect(usage.quota(for: .weekly)?.percentRemaining == 35)
        #expect(codex.defaultAccount.answeredBy == "tty")
        #expect(codex.defaultAccount.answeredByLabel == "Terminal")
    }

    @Test
    func `should show only the weekly window when the terminal shows a Pro plan's status`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "tty", providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerTerminal("""
        Account: someone@example.com (Pro)
        Weekly limit: [███░░░░░░] 68% left (resets 13:19 on 5 Nov)
        """)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.map(\.quotaType) == [.weekly])
        #expect(usage.quota(for: .weekly)?.percentRemaining == 68)
    }

    @Test
    func `should report the RPC failure and keep the last usage when RPC and the terminal both fail`() async throws {
        let stub = try StubbedProvider(providerId: "codex")
        defer { stub.cleanUp() }
        // First refresh: initialize, usage, the account. Second: initialize, then an RPC error.
        let answers = [
            #"{"id":1,"result":{}}"#,
            #"{"id":2,"result":{"rateLimits":{"planType":"pro","primary":{"usedPercent":30}}}}"#,
            #"{"id":3,"result":{"account":null}}"#,
            #"{"id":1,"result":{}}"#,
            #"{"id":2,"error":{"message":"rate limits are unavailable"}}"#,
        ]
        let received = Counter()
        given(stub.cli).locate(.any).willProduce { @Sendable name in name }
        given(stub.transport).send(.any).willReturn(())
        given(stub.transport).close().willReturn(())
        given(stub.transport).receive().willProduce { @Sendable in Data(answers[received.next() - 1].utf8) }
        given(stub.cli).execute(binary: .any, args: .any, input: .any, timeout: .any, workingDirectory: .any, autoResponses: .any)
            .willThrow(UsageError.executionFailed("TTY not available"))
        let codex = try stub.make("codex")
        let first = try await codex.refreshPlain()

        await #expect(throws: UsageError.self) { try await codex.refreshPlain() }

        #expect(codex.defaultAccount.lastError as? UsageError == .executionFailed("RPC error: rate limits are unavailable"))
        #expect(codex.defaultAccount.lastFailedStep == .fetch)
        #expect(codex.defaultAccount.snapshot == first)
    }

    // MARK: - Terminal

    @Test
    func `should ask to sign in when the terminal says Codex is not logged in`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "tty", providerId: "codex")
        defer { stub.cleanUp() }
        stub.answerTerminal("Error: Not logged in. Please log in with `codex login`.")
        let codex = try stub.make("codex")

        await #expect(throws: UsageError.authenticationRequired) { try await codex.refreshPlain() }
        #expect(codex.defaultAccount.lastFailedStep == .mapping)
    }

    // MARK: - API

    @Test
    func `should show the usage the API's headers report over its body`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP(#"{"rate_limit":{"primary_window":{"reset_after_seconds":3600}}}"#,
                        headers: ["x-codex-primary-used-percent": "25.5", "x-codex-secondary-used-percent": "40"])

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quota(for: .session)?.percentRemaining == 74.5)
        #expect(usage.quota(for: .weekly)?.percentRemaining == 60)
        #expect(usage.quota(for: .session)?.resetsAt != nil)
    }

    @Test
    func `should show the usage in the API's body when it sends no usage headers`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP(#"{"rate_limit":{"primary_window":{"used_percent":15.0,"reset_at":1735000000},"secondary_window":{"used_percent":45.0}}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quota(for: .session)?.percentRemaining == 85)
        #expect(usage.quota(for: .session)?.resetsAt == Date(timeIntervalSince1970: 1735000000))
        #expect(usage.quota(for: .weekly)?.percentRemaining == 55)
    }

    @Test
    func `should show Spark's windows after the session and weekly ones when read through the API`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP(#"{"rate_limit":{"primary_window":{"used_percent":10},"secondary_window":{"used_percent":20}},"additional_rate_limits":[{"limit_name":"codex_spark","rate_limit":{"primary_window":{"used_percent":30,"limit_window_seconds":18000},"secondary_window":{"used_percent":40}}}]}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.map(\.quotaType) == [.session, .weekly, .timeLimit("Spark"), .timeLimit("Spark 7d")])
        #expect(usage.quotas[2].percentRemaining == 70)
        #expect(usage.quotas[2].windowDuration == 18000)
        #expect(usage.quotas[3].percentRemaining == 60)
    }

    @Test
    func `should show the plan and the credits balance the headers report over the body's`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP(#"{"plan_type":"plus","rate_limit":{"primary_window":{"used_percent":10}},"credits":{"has_credits":true,"balance":"900"}}"#,
                        headers: ["x-codex-credits-balance": "750"])

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.accountTier == .custom("PLUS"))
        #expect(usage.extensionMetrics == [ExtensionMetric(label: "Credits", value: "750", unit: "credits")])
    }

    /// The shape `wham/usage` answered for a Pro login on 2026-10-31, with
    /// the identifiers taken out.
    private static let proAnswer = #"""
    {"plan_type":"pro","rate_limit":{"allowed":true,"limit_reached":false,"primary_window":{"used_percent":32,"limit_window_seconds":604800,"reset_after_seconds":511631,"reset_at":1793901579},"secondary_window":null},"code_review_rate_limit":null,"additional_rate_limits":null,"credits":{"has_credits":true,"unlimited":false,"overage_limit_reached":false,"balance":"62500.0000000000"},"spend_control":{"reached":false,"individual_limit":null},"rate_limit_reached_type":null,"promo":null,"rate_limit_reset_credits":{"available_count":1,"applicable_available_count":0}}
    """#

    @Test
    func `should show a Pro plan's only window, a week long, as Weekly, not Session, through the API`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP(Self.proAnswer)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.map(\.quotaType) == [.weekly])
        #expect(usage.quota(for: .weekly)?.percentRemaining == 68)
        #expect(usage.quota(for: .weekly)?.resetsAt == Date(timeIntervalSince1970: 1793901579))
        #expect(usage.quota(for: .weekly)?.windowDuration == 604800)
        #expect(usage.accountTier == .custom("PRO"))
    }

    @Test
    func `should show the usage limit resets and the credits balance, in credits with no limit, through the API`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP(Self.proAnswer)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.extensionMetrics == [
            ExtensionMetric(label: "Usage limit resets", value: "1", unit: "available"),
            ExtensionMetric(label: "Credits", value: "62,500", unit: "credits"),
        ])
        #expect(usage.costUsage == nil)
    }

    @Test
    func `should show unlimited credits as Unlimited through the API`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP(#"{"plan_type":"enterprise","rate_limit":{"primary_window":{"used_percent":0}},"credits":{"has_credits":true,"unlimited":true,"balance":null}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.extensionMetrics == [ExtensionMetric(label: "Credits", value: "Unlimited", unit: "")])
        #expect(usage.costUsage == nil)
    }

    @Test
    func `should show a Plus plan's five-hour window as Session and its week as Weekly through the API`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP(#"{"plan_type":"plus","rate_limit":{"primary_window":{"used_percent":10,"limit_window_seconds":18000},"secondary_window":{"used_percent":20,"limit_window_seconds":604800}}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.map(\.quotaType) == [.session, .weekly])
        #expect(usage.extensionMetrics == nil)
    }

    // https://github.com/tddworks/ClaudeBar/issues/444
    @Test
    func `should show no credits when the account has none (#444)`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP(#"{"plan_type":"plus","rate_limit":{"primary_window":{"used_percent":0,"limit_window_seconds":604800}},"credits":{"has_credits":false,"unlimited":false,"balance":"0"}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.costUsage == nil)
        #expect(usage.extensionMetrics == nil)
    }

    @Test
    func `should show a workspace member's monthly credit limit through the API (#783)`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP(#"{"plan_type":"business","rate_limit":null,"credits":{"has_credits":true,"unlimited":false,"balance":null},"spend_control":{"reached":false,"individual_limit":{"unit":"credit","limit":"14000","used":"3500.0","remaining":"10500.0","used_percent":25,"remaining_percent":75,"reset_after_seconds":3600,"reset_at":1799971200}}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.map(\.quotaType) == [.timeLimit("Monthly")])
        #expect(usage.quotas.first?.percentRemaining == 75)
        #expect(usage.quotas.first?.resetsAt == Date(timeIntervalSince1970: 1799971200))
        #expect(usage.extensionMetrics == [
            ExtensionMetric(label: "Monthly credits used", value: "3,500", unit: "credits"),
            ExtensionMetric(label: "Monthly credit limit", value: "14,000", unit: "credits"),
        ])
    }

    @Test
    func `should show no monthly limit when the member's credits are unlimited through the API`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP(#"{"plan_type":"business","rate_limit":{"primary_window":{"used_percent":10,"limit_window_seconds":18000}},"spend_control":{"reached":false,"individual_limit":{"unit":"credit","limit":"unlimited","used":"250","remaining_percent":100,"reset_at":1799971200}}}"#)

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.map(\.quotaType) == [.session])
    }

    @Test
    func `should show no quotas, not a failure, when the API reports nothing`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP("{}")

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quotas.isEmpty)
    }

    @Test
    func `should be unavailable and ask to sign in when there is no Codex login for the API`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        let codex = try stub.make("codex")

        #expect(await codex.isPlainAvailable() == false)
        await #expect(throws: UsageError.authenticationRequired) { try await codex.refreshPlain() }
        #expect(codex.defaultAccount.lastFailedStep == .lookup)
    }

    @Test
    func `should ask to sign in again when the API refuses the login`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth()
        stub.answerHTTP("", status: 401)
        let codex = try stub.make("codex")

        await #expect(throws: UsageError.sessionExpired()) { try await codex.refreshPlain() }
    }

    @Test
    func `should renew an old login and save the new tokens back to Codex's file`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth(token: "old-token", accountId: "acct-1", lastRefresh: Date().addingTimeInterval(-9 * 86400))
        given(stub.network).request(.any).willProduce { @Sendable request in
            if request.url?.absoluteString.contains("oauth/token") == true {
                return (Data(#"{"access_token":"new-token","refresh_token":"new-refresh-token"}"#.utf8), StubbedProvider.response(200))
            }
            let authorized = request.value(forHTTPHeaderField: "Authorization") == "Bearer new-token"
            return (Data(#"{"rate_limit":{"primary_window":{"used_percent":10.0}}}"#.utf8), StubbedProvider.response(authorized ? 200 : 401))
        }

        let usage = try await stub.make("codex").refreshPlain()

        #expect(usage.quota(for: .session)?.percentRemaining == 90)
        let tokens = try stub.readCodexAuth()["tokens"] as? [String: Any]
        #expect(tokens?["access_token"] as? String == "new-token")
        #expect(tokens?["refresh_token"] as? String == "new-refresh-token")
        #expect(tokens?["account_id"] as? String == "acct-1")
    }

    @Test
    func `should ask to sign in again when the saved login can no longer be renewed`() async throws {
        let stub = try StubbedProvider(dataSourceKind: "api", providerId: "codex")
        defer { stub.cleanUp() }
        try stub.writeCodexAuth(lastRefresh: Date().addingTimeInterval(-9 * 86400))
        stub.answerHTTP(#"{"error":{"code":"refresh_token_expired"}}"#, status: 400)
        let codex = try stub.make("codex")

        await #expect(throws: UsageError.sessionExpired()) { try await codex.refreshPlain() }
        #expect(codex.defaultAccount.lastFailedStep == .lookup)
    }
}
