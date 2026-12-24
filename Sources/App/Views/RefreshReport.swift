import DataSources
import Foundation
import Providers
import Quotas

/// What the popover prints about a provider's last refresh — which data source
/// answered (*via RPC*, so a fallback is never silent), and which step failed
/// (*Couldn't read your key · Couldn't connect · Couldn't find the numbers*),
/// because each sends the person somewhere different. USER_JOURNEYS F1, F2.
struct RefreshReport: Equatable {
    struct Failure: Equatable {
        /// The step's words; `nil` when the failure isn't a step's.
        let headline: String?
        /// Today's message — the hint that says what to do.
        let detail: String
    }

    /// "Updated 2m ago · via RPC", or "Last seen 3h ago · via API" while the
    /// last refresh failed. `nil` with no usage yet.
    let freshness: String?
    let failure: Failure?
    /// The usage on screen is from before a failed refresh — shown dimmed.
    let isLastSeen: Bool

    init(age: String?, source: String?, error: Error?, step: DataSourceError.Step?, hasUsage: Bool) {
        isLastSeen = hasUsage && error != nil
        if hasUsage, let age {
            let when = (error == nil ? "Updated " : "Last seen ") + age
            freshness = source.map { "\(when) · via \($0)" } ?? when
        } else {
            freshness = nil
        }
        failure = error.map { Self.failure($0, at: step) }
    }

    /// What a login's last refreshes say.
    @MainActor
    static func of(_ account: Account) -> RefreshReport {
        RefreshReport(
            age: account.snapshot?.ageDescription,
            source: account.answeredByLabel,
            error: account.lastError,
            step: account.lastFailedStep,
            hasUsage: account.snapshot != nil
        )
    }

    /// A failure as one line: "Couldn't connect · HTTP error: 500".
    static func sentence(for error: DataSourceError) -> String {
        let failure = failure(error.reason, at: error.step)
        return [failure.headline, failure.detail].compactMap { $0 }.joined(separator: " · ")
    }

    /// Usage still refreshing names no step: the source answered.
    private static func failure(_ error: Error, at step: DataSourceError.Step?) -> Failure {
        let failedStep = error as? UsageError == .unfinished ? nil : step
        return Failure(headline: failedStep.map(headline(for:)), detail: error.localizedDescription)
    }

    /// Why the card warns that its usage is old: its age, and whether the
    /// background should have refreshed it since.
    static func staleReason(age: String, refreshedEvery wait: Duration?) -> String {
        guard let wait else {
            return "Last updated \(age). It isn't refreshed in the background, so refresh to update it."
        }
        return "Last updated \(age). Refreshes every \(wait.components.seconds / 60) min, so an update may have been missed."
    }

    static func headline(for step: DataSourceError.Step) -> String {
        switch step {
        case .lookup: "Couldn't read your key"
        case .fetch: "Couldn't connect"
        case .mapping: "Couldn't find the numbers"
        }
    }
}
