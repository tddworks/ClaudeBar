import DataSources
import Quotas
import Foundation
import Synchronization

/// The module's factory: definition → `Provider`, its data sources made live
/// by `DataSources.make`. The App composes with this and never names a worker.
public enum ProviderFactory {
    /// The lines In use writes into the person's shell files, for the
    /// commands the declaring definitions name.
    public static func makeShellLines(commands: [TerminalCommand]) -> any ShellLines {
        ShellSetup(commands: commands)
    }

    /// A built-in definition, shipped in this module's `Resources/Providers/`.
    public static func builtIn(_ id: String) throws -> ProviderDefinition {
        try ProviderDefinition.parse(try builtInData(id))
    }

    /// The built-in definition's JSON, as shipped.
    public static func builtInData(_ id: String) throws -> Data {
        guard let url = Bundle.module.url(forResource: id, withExtension: "json") else {
            throw DefinitionError.missingFile(id)
        }
        return try Data(contentsOf: url)
    }

    /// Every built-in definition, by id — read once from `Resources/Providers/`.
    public static let builtInDefinitions: [String: ProviderDefinition] = {
        // `as URL`: Windows' Foundation still answers this with `NSURL`s.
        let urls = (Bundle.module.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []).map { $0 as URL }
        var definitions: [String: ProviderDefinition] = [:]
        for url in urls {
            guard let data = try? Data(contentsOf: url), let definition = try? ProviderDefinition.parse(data) else { continue }
            definitions[definition.id] = definition
        }
        return definitions
    }()

    /// The built-in definition a lineup id belongs to — `codex.<account>`
    /// belongs to `codex`. What screens that only hold an id use for a face.
    public static func builtInDefinition(forLineupId id: String) -> ProviderDefinition? {
        builtInDefinitions[id] ?? id.split(separator: ".", maxSplits: 1).first.flatMap { builtInDefinitions[String($0)] }
    }

    /// The custom definitions in use — what `definition(forLineupId:)` finds
    /// after the built-ins. Set when the app loads them, and on *Save* / *Delete*.
    private static let customDefinitions = Mutex<[String: ProviderDefinition]>([:])

    public static func register(custom definition: ProviderDefinition) {
        customDefinitions.withLock { $0[definition.id] = definition }
    }

    public static func unregister(custom id: String) {
        customDefinitions.withLock { $0[id] = nil }
    }

    /// The definition — built in, then custom — a lineup id belongs to.
    public static func definition(forLineupId id: String) -> ProviderDefinition? {
        if let builtIn = builtInDefinition(forLineupId: id) { return builtIn }
        let base = id.split(separator: ".", maxSplits: 1).first.map(String.init) ?? id
        return customDefinitions.withLock { $0[id] ?? $0[base] }
    }

    /// A mapping script shipped beside the built-in definitions.
    public static let builtInScripts: DataSources.ScriptSource = { file in
        let name = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        guard let url = Bundle.module.url(forResource: name, withExtension: ext.isEmpty ? "js" : ext) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    /// A provider on the real network, CLI, Keychain and file system, with
    /// its default login and every login in `accounts`.
    @MainActor
    public static func make(
        _ definition: ProviderDefinition,
        settings: any MultiAccountSettingsRepository,
        accounts: [ProviderAccountConfig] = [],
        secrets: (any SecretVault)? = nil,
        guestPasses: GuestPasses? = nil,
        usageHistory: UsageHistory? = nil,
        environment: @escaping @Sendable (String) -> String? = { ProcessInfo.processInfo.environment[$0] },
        loginShell: (@Sendable (String) -> String?)? = nil,
        cloudWatch: (any CloudWatchClient)? = nil,
        priceCatalog: (any PriceCatalog)? = nil,
        loginsInUse: (any LoginsInUse)? = nil
    ) -> Provider {
        Provider(
            definition: definition,
            settings: settings,
            accounts: accounts,
            makeDataSource: { source, login in
                DataSources.make(source, providerId: definition.id, scripts: builtInScripts, secrets: secrets?.scoped(to: login),
                                 environment: environment, loginShell: loginShell, cloudWatch: cloudWatch, priceCatalog: priceCatalog)
            },
            guestPasses: guestPasses,
            // A history handed in stands; otherwise Accounts makes each
            // login's own, as its definition and settings say (§9).
            usageHistory: usageHistory,
            makeUsageHistory: { history($0, login: $1, credential: $2, providerId: definition.id,
                                        environment: environment, secrets: secrets) },
            loginsInUse: loginsInUse,
            vault: secrets
        )
    }

    /// A login's usage history on this Mac, its closed days kept under its lineup id,
    /// and what its logs' scans read kept beside them, so a new process reads
    /// only what was appended since the last one. A vendor's log reads with
    /// the login's own key — the credential of the data source its call
    /// names — and the same network a quota fetch uses.
    @MainActor
    private static func history(_ definition: UsageLog.Definition, login: String, credential: CredentialLookup?,
                                providerId: String, environment: @escaping @Sendable (String) -> String?,
                                secrets: (any SecretVault)?) -> UsageHistory {
        UsageHistory(definition, login: login,
                     log: { DataSources.makeUsageLog($0, providerId: providerId, scripts: builtInScripts, credential: credential,
                                                     secrets: secrets?.scoped(to: login), environment: environment,
                                                     scans: scansDirectory) },
                     ledger: { DayLedger(store: FileLedgerStore(), key: $0) })
    }

    /// `~/.claudebar/usage-history/scans/`: what each log's scans read, one file a log.
    static let scansDirectory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".claudebar/usage-history/scans", isDirectory: true)

    /// A built-in provider by id — `ProviderFactory.make("codex", settings:)`.
    @MainActor
    public static func make(
        _ id: String,
        settings: any MultiAccountSettingsRepository,
        accounts: [ProviderAccountConfig] = [],
        secrets: (any SecretVault)? = nil,
        guestPasses: GuestPasses? = nil,
        usageHistory: UsageHistory? = nil,
        environment: @escaping @Sendable (String) -> String? = { ProcessInfo.processInfo.environment[$0] },
        cloudWatch: (any CloudWatchClient)? = nil,
        priceCatalog: (any PriceCatalog)? = nil,
        loginsInUse: (any LoginsInUse)? = nil
    ) throws -> Provider {
        make(try builtIn(id), settings: settings, accounts: accounts, secrets: secrets, guestPasses: guestPasses,
             usageHistory: usageHistory, environment: environment,
             cloudWatch: cloudWatch, priceCatalog: priceCatalog, loginsInUse: loginsInUse)
    }
}
