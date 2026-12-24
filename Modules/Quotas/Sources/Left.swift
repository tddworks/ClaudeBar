import Foundation

/// An amount of money in one currency. Two currencies are never added or compared.
public struct Money: Sendable, Equatable, Hashable {
    public let amount: Decimal
    /// ISO 4217 code — `USD`, `CNY`.
    public let currency: String

    public init(_ amount: Decimal, currency: String = "USD") {
        self.amount = amount
        self.currency = currency
    }
}

/// HOW MUCH IS LEFT — one of two, never both (CANONICAL_MODEL §5).
public enum Left: Sendable, Equatable, Hashable {
    /// "62% left".
    case share(Double)
    /// "$12.40 remaining", "of $50.00". A balance with no ceiling has NO
    /// percentage — writing 100% for it is the lie the status then believes.
    case money(Money, of: Money?)
}

/// WHEN IT REFILLS — the length is the provider's word, never guessed from a
/// quota's name; the Codex RPC's primary window can be the weekly one. A
/// prepaid balance has none.
public struct Window: Sendable, Equatable, Hashable {
    public let length: TimeInterval?
    public let resetsAt: Date?

    public init(length: TimeInterval?, resetsAt: Date?) {
        self.length = length
        self.resetsAt = resetsAt
    }
}

extension Window {
    /// How long until it refills, from `now`; zero once the reset has passed.
    public func untilReset(at now: Date) -> TimeInterval? {
        resetsAt.map { max(0, $0.timeIntervalSince(now)) }
    }

    /// "Resets in 2d 5h 30m", every part that isn't zero — "Resets soon"
    /// under a minute or once it has passed, `nil` when the reset is unknown.
    public func resetCountdown(at now: Date) -> String? {
        guard let untilReset = untilReset(at: now) else { return nil }
        let totalMinutes = Int(untilReset / 60)
        let parts = [(totalMinutes / (24 * 60), "d"), (totalMinutes % (24 * 60) / 60, "h"), (totalMinutes % 60, "m")]
            .filter { $0.0 > 0 }
            .map { "\($0.0)\($0.1)" }
        return parts.isEmpty ? "Resets soon" : "Resets in \(parts.joined(separator: " "))"
    }

    /// How much of this cycle has gone by `now`, from its length and its
    /// reset; `nil` when either is unknown.
    public func elapsed(at now: Date) -> TimeInterval? {
        guard let length, length > 0, let untilReset = untilReset(at: now) else { return nil }
        return min(length, max(0, length - untilReset))
    }

    /// The cycle running at `now`, from its reset less its length to its
    /// reset — `nil` before it starts, once it has reset, or when its length
    /// or reset is unknown.
    public func running(at now: Date) -> DateInterval? {
        guard let length, length > 0, let resetsAt, resetsAt > now else { return nil }
        let start = resetsAt.addingTimeInterval(-length)
        guard start <= now else { return nil }
        return DateInterval(start: start, end: resetsAt)
    }
}
