import Foundation
import Testing
@testable import Quotas

/// The kernel's two laws (CANONICAL_MODEL §5):
/// `left` is ONE OF TWO — a share, or money; a balance with no ceiling has NO
/// percentage. A window's length is the provider's word, never guessed.
@Suite
struct LeftAndWindowTests {
    // MARK: - Left

    @Test
    func `should show a balance with no ceiling as money, with no percentage and no pace`() {
        let balance = UsageQuota(
            percentRemaining: 100, quotaType: .timeLimit("AI Gateway Credits"), providerId: "vercel-gateway",
            dollarRemaining: 12.40, currency: "USD"
        )

        #expect(balance.left == .money(Money(12.40, currency: "USD"), of: nil))
        #expect(balance.percentLeft == nil)
        #expect(balance.status == .healthy)
        #expect(balance.pace == .unknown)
    }

    @Test
    func `should show an empty balance as depleted`() {
        let balance = UsageQuota(left: .money(Money(0, currency: "USD"), of: nil), quotaType: .timeLimit("Credits"), providerId: "x")

        #expect(balance.status == .depleted)
    }

    @Test
    func `should show money with a ceiling as the share of it left, 24.8 percent`() {
        let credits = UsageQuota(
            left: .money(Money(12.40, currency: "USD"), of: Money(50, currency: "USD")),
            quotaType: .timeLimit("Credits"), providerId: "openrouter"
        )

        #expect(credits.percentLeft == 24.8)
        #expect(credits.percentRemaining == 24.8)
        #expect(credits.dollarRemaining == 12.40)
        #expect(credits.dollarCap == 50)
        #expect(credits.status == .warning)
    }

    @Test
    func `should show nothing left of a zero limit as depleted, not as full`() {
        let paused = UsageQuota(
            left: .money(Money(0, currency: "USD"), of: Money(0, currency: "USD")),
            quotaType: .modelSpecific("Key monthly"), providerId: "x"
        )

        #expect(paused.percentLeft == 0)
        #expect(paused.percentRemaining == 0)
        #expect(paused.status(under: .absolute) == .depleted)
        #expect(paused.status(under: .paceAware) == .depleted)
    }

    @Test
    func `should show a share as its percentage left`() {
        let session = UsageQuota(percentRemaining: 62, quotaType: .session, providerId: "claude")

        #expect(session.left == .share(62))
        #expect(session.percentLeft == 62)
    }

    @Test
    func `should show a balance DeepSeek marks unavailable as depleted`() {
        // DeepSeek writes 0 with its balance when `is_available` is false.
        let unavailable = UsageQuota(percentRemaining: 0, quotaType: .modelSpecific("Balance"), providerId: "deepseek", dollarRemaining: 5)

        #expect(unavailable.left == .share(0))
        #expect(unavailable.status == .depleted)
    }

    @Test
    func `should never pick a balance as the lowest quota while a share exists`() {
        let usage = UsageSnapshot(providerId: "x", quotas: [
            UsageQuota(percentRemaining: 100, quotaType: .timeLimit("Credits"), providerId: "x", dollarRemaining: 1),
            UsageQuota(percentRemaining: 70, quotaType: .session, providerId: "x"),
        ], capturedAt: Date())

        #expect(usage.lowestQuota?.quotaType == .session)
    }

    // MARK: - Window

    @Test
    func `should show no pace for a window whose length the provider did not state`() {
        let unstated = UsageQuota(percentRemaining: 40, quotaType: .session, providerId: "x",
                                  resetsAt: Date().addingTimeInterval(3600))
        let stated = UsageQuota(percentRemaining: 40, quotaType: .session, providerId: "x",
                                resetsAt: Date().addingTimeInterval(3600), windowDuration: 5 * 3600)

        #expect(unstated.window?.length == nil)
        #expect(unstated.percentTimeElapsed == nil)
        #expect(unstated.pace == .unknown)
        #expect(stated.window?.length == 18_000)
        #expect(stated.percentTimeElapsed != nil)
    }

    @Test
    func `should know a session as five hours and a monthly limit as thirty days`() {
        #expect(QuotaType.session.conventionalWindow == .hours(5))
        #expect(QuotaType.timeLimit("Monthly").conventionalWindow == .days(30))
    }

    // MARK: - A window running

    private let now = Date(timeIntervalSince1970: 1_792_454_400)

    @Test
    func `should run a window from its reset less its length to its reset`() {
        let window = Window(length: 5 * 3600, resetsAt: now.addingTimeInterval(2 * 3600))

        #expect(window.running(at: now) == DateInterval(start: now.addingTimeInterval(-3 * 3600),
                                                        end: now.addingTimeInterval(2 * 3600)))
    }

    @Test
    func `should not run a window once its reset has passed`() {
        let window = Window(length: 5 * 3600, resetsAt: now.addingTimeInterval(-60))

        #expect(window.running(at: now) == nil)
    }

    @Test
    func `should not run a window that has not started yet`() {
        let window = Window(length: 5 * 3600, resetsAt: now.addingTimeInterval(6 * 3600))

        #expect(window.running(at: now) == nil)
    }

    @Test
    func `should not run a window whose length or reset is unknown`() {
        #expect(Window(length: nil, resetsAt: now.addingTimeInterval(3600)).running(at: now) == nil)
        #expect(Window(length: 5 * 3600, resetsAt: nil).running(at: now) == nil)
        #expect(Window(length: 0, resetsAt: now.addingTimeInterval(3600)).running(at: now) == nil)
    }
}
