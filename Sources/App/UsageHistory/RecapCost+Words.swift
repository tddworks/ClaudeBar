import Foundation
import Quotas

/// The money line's words: who was counted, and who the card can't count.
/// The kernel holds the sum and its people (`Recap.cost`); the card writes
/// them (recap design §3).
extension Recap.Cost {
    /// "via Claude — OpenCode Go unpriced" · "via Claude, DeepSeek — OpenCode
    /// Go unpriced" · "via Claude" when everything the range used was priced.
    func caption(_ name: (String) -> String) -> String {
        let counted = pricedBy.map(name).joined(separator: ", ")
        let rest = unpricedBy.map(name).joined(separator: ", ")
        return rest.isEmpty ? "via \(counted)" : "via \(counted) — \(rest) unpriced"
    }
}
