import Foundation

/// WHAT A PART OF A DAY SPENT — its tokens by kind and what they cost. The
/// one thing a model's line and a project's line both hold, so adding two
/// up and reading one in a unit are written once (CANONICAL §5, `Spend`).
///
/// It encodes flat — its counts beside the line's own key — so a kept line
/// reads as it was written before it held a `Spend`.
public struct Spend: Sendable, Equatable, Codable {
    public let inputTokens: Int
    public let outputTokens: Int
    public let cacheCreationTokens: Int
    public let cacheReadTokens: Int
    /// The day's token meaning — input and output, or the log's own total
    /// when it keeps only that.
    public let totalTokens: Int
    public let cost: Decimal

    public init(inputTokens: Int = 0, outputTokens: Int = 0, cacheCreationTokens: Int = 0,
                cacheReadTokens: Int = 0, totalTokens: Int = 0, cost: Decimal = 0) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheCreationTokens = cacheCreationTokens
        self.cacheReadTokens = cacheReadTokens
        self.totalTokens = totalTokens
        self.cost = cost
    }

    /// Nothing spent — what a sum starts from.
    public static let none = Spend()

    /// Two spends as one: every count and the cost added, so a sum over
    /// days never drops a field a day holds.
    public static func + (lhs: Spend, rhs: Spend) -> Spend {
        Spend(inputTokens: lhs.inputTokens + rhs.inputTokens,
              outputTokens: lhs.outputTokens + rhs.outputTokens,
              cacheCreationTokens: lhs.cacheCreationTokens + rhs.cacheCreationTokens,
              cacheReadTokens: lhs.cacheReadTokens + rhs.cacheReadTokens,
              totalTokens: lhs.totalTokens + rhs.totalTokens,
              cost: lhs.cost + rhs.cost)
    }

    /// What remains of a whole once a part is taken: every count and the
    /// cost less the part's.
    public static func - (whole: Spend, part: Spend) -> Spend {
        Spend(inputTokens: whole.inputTokens - part.inputTokens,
              outputTokens: whole.outputTokens - part.outputTokens,
              cacheCreationTokens: whole.cacheCreationTokens - part.cacheCreationTokens,
              cacheReadTokens: whole.cacheReadTokens - part.cacheReadTokens,
              totalTokens: whole.totalTokens - part.totalTokens,
              cost: whole.cost - part.cost)
    }

    /// The tokens the log counted but didn't split into input and output —
    /// all of them for a log that keeps only a total.
    public var unsplitTokens: Int {
        max(0, totalTokens - inputTokens - outputTokens)
    }

    /// The input the model was asked to read: cache reads, cache writes
    /// and fresh input.
    public var askedInputTokens: Int { cacheReadTokens + cacheCreationTokens + inputTokens }

    /// How much of the input came from the cache: cache reads over all the
    /// input asked (cache reads, cache writes and fresh input), 0…1 — 0 when
    /// none was counted. A cache write is a miss: its prefix was computed
    /// fresh and billed above the input price (daily-usage design §8).
    public var cacheHitRate: Double {
        cacheHitRateIfAsked ?? 0
    }

    /// How much of the input came from the cache, 0…1 — nil when no cache
    /// read, cache write or fresh input was counted: nothing asked is no
    /// rate, never 0% (daily-usage design §8).
    public var cacheHitRateIfAsked: Double? {
        let asked = askedInputTokens
        return asked > 0 ? Double(cacheReadTokens) / Double(asked) : nil
    }

    /// The spend in `unit`: its cost, its tokens, or its cache tokens.
    public func value(in unit: Days.Unit) -> Double {
        switch unit {
        case .cost: NSDecimalNumber(decimal: cost).doubleValue
        case .tokens: Double(totalTokens)
        case .cache: Double(cacheCreationTokens + cacheReadTokens)
        }
    }

    /// One part of a spend in a unit — what a bar stacks.
    public struct Part: Sendable, Equatable {
        public enum Kind: Sendable, Hashable, CaseIterable {
            case cost
            case input
            case output
            /// Tokens the log counts only as a total, never as input and output.
            case tokens
            case cacheWrite
            case cacheRead
        }

        public let kind: Kind
        public let value: Double

        public init(kind: Kind, value: Double) {
            self.kind = kind
            self.value = value
        }
    }

    /// The spend's parts in `unit`, adding up to its value in it: the cost;
    /// input and output, and beside them the tokens the log counted only as
    /// a total — a total-only spend is that one part; cache writes and reads.
    public func parts(in unit: Days.Unit) -> [Part] {
        switch unit {
        case .cost:
            return [Part(kind: .cost, value: value(in: .cost))]
        case .tokens:
            let parts = [Part(kind: .input, value: Double(inputTokens)), Part(kind: .output, value: Double(outputTokens))]
            guard unsplitTokens > 0 else { return parts }
            let rest = Part(kind: .tokens, value: Double(unsplitTokens))
            return inputTokens + outputTokens > 0 ? parts + [rest] : [rest]
        case .cache:
            return [Part(kind: .cacheWrite, value: Double(cacheCreationTokens)),
                    Part(kind: .cacheRead, value: Double(cacheReadTokens))]
        }
    }

    /// The spend's parts in `unit` laid out on `kinds` — the kinds a whole
    /// range stacks — in their order: a kind this spend doesn't hold is 0,
    /// so every bar of a range stacks the same kinds. A range's kinds come
    /// from its sum, which holds every kind any of its spends holds.
    public func parts(in unit: Days.Unit, on kinds: [Part.Kind]) -> [Part] {
        let own = Dictionary(parts(in: unit).map { ($0.kind, $0.value) }, uniquingKeysWith: +)
        return kinds.map { Part(kind: $0, value: own[$0] ?? 0) }
    }
}
