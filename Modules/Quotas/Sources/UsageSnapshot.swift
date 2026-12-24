import Foundation

/// Represents a point-in-time snapshot of usage quotas for an AI provider.
/// This is an aggregate root that collects all quota information for a provider.
///
/// - Note: Interim — today's shape, moved unchanged into the kernel.
///   Final version (docs/architecture/CANONICAL_MODEL.md) — becomes `Usage`: quotas, a cost, a plan, the data source that answered,
///   and when (§1). `extensionMetrics` and `dailyUsageReport`
///   move to their own contexts (§8).
public struct UsageSnapshot: Sendable, Equatable {
    /// The provider ID this snapshot belongs to (e.g., "claude", "codex", "gemini")
    public let providerId: String

    /// All quotas captured in this snapshot (empty for API accounts)
    public let quotas: [UsageQuota]

    /// When this snapshot was captured
    public let capturedAt: Date

    /// Optional account information
    public let accountEmail: String?
    public let accountOrganization: String?
    public let loginMethod: String?

    /// The account tier (e.g., Claude Max, Pro, or custom tier from other providers)
    public let accountTier: AccountTier?

    /// Cost-based usage data (for Claude API accounts)
    public let costUsage: CostUsage?


    /// Daily usage report from local session JSONL analysis (e.g., Claude Code)
    public let dailyUsageReport: DailyUsageReport?

    /// Generic metrics from extensions
    public let extensionMetrics: [ExtensionMetric]?

    // MARK: - Initialization

    public init(
        providerId: String,
        quotas: [UsageQuota],
        capturedAt: Date,
        accountEmail: String? = nil,
        accountOrganization: String? = nil,
        loginMethod: String? = nil,
        accountTier: AccountTier? = nil,
        costUsage: CostUsage? = nil,
        dailyUsageReport: DailyUsageReport? = nil,
        extensionMetrics: [ExtensionMetric]? = nil
    ) {
        self.providerId = providerId
        self.quotas = quotas
        self.capturedAt = capturedAt
        self.accountEmail = accountEmail
        self.accountOrganization = accountOrganization
        self.loginMethod = loginMethod
        self.accountTier = accountTier
        self.costUsage = costUsage
        self.dailyUsageReport = dailyUsageReport
        self.extensionMetrics = extensionMetrics
    }

    // MARK: - Domain Queries

    /// Finds a specific quota type from this snapshot
    public func quota(for type: QuotaType) -> UsageQuota? {
        quotas.first { $0.quotaType == type }
    }

    /// Finds a quota by its persisted quota key.
    public func quota(forKey key: String) -> UsageQuota? {
        guard let quotaType = QuotaType(quotaKey: key) else { return nil }
        return quota(for: quotaType)
    }

    /// The session quota if available
    public var sessionQuota: UsageQuota? {
        quota(for: .session)
    }

    /// The weekly quota if available
    public var weeklyQuota: UsageQuota? {
        quota(for: .weekly)
    }

    /// All model-specific quotas
    public var modelSpecificQuotas: [UsageQuota] {
        quotas.filter { quota in
            if case .modelSpecific = quota.quotaType {
                return true
            }
            return false
        }
    }

    /// Whether any quota or metric carries group metadata (aggregating
    /// providers like Oh My Pi tag rows with their upstream account).
    public var hasQuotaGroups: Bool {
        quotas.contains { $0.group != nil }
            || (extensionMetrics ?? []).contains { $0.group != nil }
    }

    /// Quotas bucketed by their group, preserving first-appearance order.
    /// Ungrouped quotas form one leading unnamed group. Grouped extension
    /// metrics (accounts without usable quota data) become note-only
    /// sections after the quota sections, or attach to a matching section.
    public var quotaGroups: [QuotaGroup] {
        var order: [String] = []
        var buckets: [String: [UsageQuota]] = [:]
        for quota in quotas {
            let key = quota.group ?? ""
            if buckets[key] == nil { order.append(key) }
            buckets[key, default: []].append(quota)
        }

        var notes: [String: String] = [:]
        for metric in extensionMetrics ?? [] {
            guard let group = metric.group else { continue }
            if buckets[group] == nil, notes[group] == nil { order.append(group) }
            if let existing = notes[group] {
                notes[group] = "\(existing)\n\(metric.value)"
            } else {
                notes[group] = metric.value
            }
        }

        return order.map { key in
            QuotaGroup(
                title: key.isEmpty ? nil : key,
                quotas: buckets[key] ?? [],
                note: notes[key]
            )
        }
    }

    /// The same usage without the quotas a person hid (#140), keyed by
    /// `QuotaType.quotaKey` — so every reading of it (status, lowest quota,
    /// groups) leaves them out. Keys no longer reported match nothing. Hiding
    /// every quota hides none: there is always something to watch.
    public func hiding(_ keys: Set<String>) -> UsageSnapshot {
        guard !keys.isEmpty else { return self }
        let watched = quotas.filter { !keys.contains($0.quotaType.quotaKey) }
        guard !watched.isEmpty, watched.count < quotas.count else { return self }
        return UsageSnapshot(
            providerId: providerId, quotas: watched, capturedAt: capturedAt,
            accountEmail: accountEmail, accountOrganization: accountOrganization,
            loginMethod: loginMethod, accountTier: accountTier, costUsage: costUsage,
            dailyUsageReport: dailyUsageReport,
            extensionMetrics: extensionMetrics
        )
    }

    /// The same usage naming who is signed in, where the answer named no one
    /// — what *Signed in as …* says.
    public func signedIn(email: String?, organization: String?) -> UsageSnapshot {
        guard (accountEmail == nil && email != nil) || (accountOrganization == nil && organization != nil) else { return self }
        return UsageSnapshot(
            providerId: providerId, quotas: quotas, capturedAt: capturedAt,
            accountEmail: accountEmail ?? email, accountOrganization: accountOrganization ?? organization,
            loginMethod: loginMethod, accountTier: accountTier, costUsage: costUsage,
            dailyUsageReport: dailyUsageReport,
            extensionMetrics: extensionMetrics
        )
    }

    /// The overall status is the worst status among all quotas.
    /// This is a domain rule: overall health reflects the most critical issue.
    public var overallStatus: QuotaStatus {
        quotas.map(\.status).max() ?? .healthy
    }

    /// The quota with the lowest remaining percentage.
    /// Useful for determining which limit to highlight.
    public var lowestQuota: UsageQuota? {
        // A balance has no percentage to compare; it is the lowest only when
        // nothing else is.
        quotas.filter { $0.percentLeft != nil }.min(by: { $0.percentRemaining < $1.percentRemaining })
            ?? quotas.min(by: { $0.percentRemaining < $1.percentRemaining })
    }

    // MARK: - Freshness

    /// Whether the provider reported nothing to draw: no quota rows, no
    /// groups, no cost and no extension metric. Grok without a live usage
    /// percent answers like this, and its page says so instead of staying
    /// blank.
    public var hasNoQuotaData: Bool {
        !hasQuotaGroups && quotas.isEmpty && costUsage == nil && (extensionMetrics ?? []).isEmpty
    }

    /// How many seconds ago this snapshot was captured
    public var age: TimeInterval {
        Date().timeIntervalSince(capturedAt)
    }

    /// Whether a refresh that should have replaced this usage was missed: it
    /// is older than two background waits, and never before 5 minutes.
    /// `wait` is `nil` for a login the background doesn't refresh.
    public func isStale(refreshedEvery wait: Duration? = nil) -> Bool {
        let missedAfter = Double((wait ?? .zero).components.seconds) * 2
        return age > max(300, missedAfter)
    }

    /// Human-readable age description
    public var ageDescription: String {
        let seconds = Int(age)
        if seconds < 60 {
            return "Just now"
        } else if seconds < 3600 {
            return "\(seconds / 60)m ago"
        } else {
            return "\(seconds / 3600)h ago"
        }
    }

    // MARK: - Empty Snapshot

    /// Creates an empty snapshot for when no data is available
    public static func empty(for providerId: String) -> UsageSnapshot {
        UsageSnapshot(providerId: providerId, quotas: [], capturedAt: Date())
    }
}

/// One section of quotas belonging to a single upstream account, produced
/// by aggregating providers (e.g. Oh My Pi). `title` is nil for the
/// unnamed bucket of ungrouped quotas.
public struct QuotaGroup: Sendable, Equatable, Identifiable {
    public let title: String?
    public let quotas: [UsageQuota]

    /// Inline annotation for sections without usable quota data
    /// (e.g. "No usage reported"). See `notePlacement` for where it
    /// renders.
    public let note: String?

    public var id: String { title ?? "" }

    /// The quota with the least headroom — summarized while collapsed.
    public var lowestQuota: UsageQuota? {
        // A balance has no percentage to compare; it is the lowest only when
        // nothing else is.
        quotas.filter { $0.percentLeft != nil }.min(by: { $0.percentRemaining < $1.percentRemaining })
            ?? quotas.min(by: { $0.percentRemaining < $1.percentRemaining })
    }

    /// Where a group's note renders. Note-only sections have no cards
    /// to collapse, so the note doubles as the header summary; sections
    /// that also carry quotas show the note as its own row above the
    /// cards — it must never be silently dropped.
    public enum NotePlacement: Sendable, Equatable {
        case headerInline(String)
        case row(String)
    }

    /// The presentation decision for `note`, nil when there is none.
    public var notePlacement: NotePlacement? {
        guard let note else { return nil }
        return quotas.isEmpty ? .headerInline(note) : .row(note)
    }

    public init(title: String?, quotas: [UsageQuota], note: String? = nil) {
        self.title = title
        self.quotas = quotas
        self.note = note
    }
}
