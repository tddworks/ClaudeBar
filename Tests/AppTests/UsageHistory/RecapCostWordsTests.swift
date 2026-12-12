import Testing
import Foundation
import Quotas
@testable import ClaudeBar

/// The money line's words: who was counted, and who the card can't count —
/// written once, beside the sum the kernel holds.
@Suite
struct RecapCostWordsTests {
    /// A money line over a mixed range: Claude priced, OpenCode Go on a plan.
    private let mixed = Recap.Cost(value: 186.42, pricedBy: ["claude"], unpricedBy: ["opencode-go"], change: 0.09)

    private let names = ["claude": "Claude", "opencode-go": "OpenCode Go", "deepseek": "DeepSeek"]

    @Test func `should name who was counted and who the card cannot count`() {
        #expect(mixed.caption { names[$0] ?? $0 } == "via Claude — OpenCode Go unpriced")
    }

    @Test func `should name every counted provider when several were priced`() {
        let cost = Recap.Cost(value: 214.80, pricedBy: ["claude", "deepseek"],
                              unpricedBy: ["opencode-go"], change: nil)

        #expect(cost.caption { names[$0] ?? $0 } == "via Claude, DeepSeek — OpenCode Go unpriced")
    }

    @Test func `should say only who was counted when everything used was priced`() {
        let cost = Recap.Cost(value: 12, pricedBy: ["claude"], unpricedBy: [], change: nil)

        #expect(cost.caption { names[$0] ?? $0 } == "via Claude")
    }
}
