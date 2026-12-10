import Foundation
import Quotas

/// A recap's figures in words: each one's title, its value, and which way of
/// its change is good. The figures and their changes are `Recap`'s; the
/// words and the colours they lead to are the App's (recap design §1a).
extension Recap.Figure {
    /// How a change of this figure reads: more spend is a warning, a higher
    /// cache hit rate is healthy, and how much was done is neither.
    enum Tone: Equatable {
        case spend, health, activity
    }

    /// The figures a card and a report show beside the total, in order.
    static let shown: [Recap.Figure] = [.sessions, .workingTime, .activeDays, .dailyAverage, .perSession,
                                        .cacheSavings, .cacheHitRate]

    var title: String {
        switch self {
        case .total: "Total"
        case .sessions: "Sessions"
        case .workingTime: "Time worked"
        case .activeDays: "Active days"
        case .dailyAverage: "Per active day"
        case .perSession: "Per session"
        case .cacheSavings: "Cache saved"
        case .cacheHitRate: "Cache hit rate"
        }
    }

    var tone: Tone {
        switch self {
        case .total, .dailyAverage, .perSession: .spend
        case .cacheHitRate: .health
        case .sessions, .workingTime, .activeDays, .cacheSavings: .activity
        }
    }

    /// The figure of `figures` in words, in the recap's unit — nil when the
    /// range doesn't have it. `days` is how many days the range runs, for
    /// *3 of 7*; without it the active days are a count alone, as the range
    /// before is written.
    func value(of figures: Recap.Figures, in unit: Days.Unit, days: Int?) -> String? {
        switch self {
        case .total: UsageFormat.value(figures.total, in: unit)
        case .sessions: figures.sessions.flatMap { $0 > 0 ? "\($0)" : nil }
        case .workingTime: figures.workingTime > 0 ? UsageFormat.duration(figures.workingTime) : nil
        case .activeDays: figures.activeDays > 0 ? days.map { "\(figures.activeDays) of \($0)" } ?? "\(figures.activeDays)" : nil
        case .dailyAverage: figures.dailyAverage.map { UsageFormat.value($0, in: unit) }
        case .perSession: figures.perSession.map { UsageFormat.value($0, in: unit) }
        case .cacheSavings: figures.cacheSavings > 0 ? UsageFormat.money(figures.cacheSavings) : nil
        // A known 0% is said; only a range that asked for no input has no rate.
        case .cacheHitRate: figures.cacheHitRate.map(UsageFormat.share)
        }
    }

    /// Whether `change` of this figure is one to warn about (true), a good
    /// one (false), or neither (nil) — always beside its signed text.
    func warns(_ change: Recap.Change) -> Bool? {
        let amount = switch change {
        case .relative(let value), .points(let value): value
        }
        // A change that writes as +0% or +0 pts says nothing either way.
        guard (abs(amount) * 100).rounded() > 0 else { return nil }
        switch tone {
        case .spend: return amount > 0
        case .health: return amount < 0
        case .activity: return nil
        }
    }
}

extension UsageFormat {
    /// "+12%", "−8%" for an amount; "+4 pts", "−2 pts" for a rate.
    static func change(_ change: Recap.Change) -> String {
        switch change {
        case .relative(let fraction): return UsageFormat.change(fraction)
        case .points(let delta):
            let points = Int((abs(delta) * 100).rounded())
            return (delta < 0 && points > 0 ? "\u{2212}" : "+") + "\(points) pts"
        }
    }
}
