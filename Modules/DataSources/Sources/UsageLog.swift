import Crypto
import Diagnostics
import Foundation
import Quotas

/// HOW TO EXTRACT A LOGIN'S USAGE HISTORY — the one part that differs per
/// provider. Built from a definition's `usageHistory` block, filled with the
/// login's values: where its tool's logs are, how a record reads, what a
/// token costs. `days(in:)` reads and prices them into one stat per day
/// (docs/features/usage-history/daily-usage/design.md).
///
/// Every reader yields the same record, so deduplication, days, sessions and
/// prices never learn which tool wrote the log.
public struct UsageLog: Sendable {
    let definition: Definition
    let reader: LogReader
    let prices: PriceList?
    let localEndpoint: LocalEndpoint?
    /// The person's zone, asked again for every read: the app runs for days
    /// and the Mac can change zone under it (daily-usage design §3).
    let zone: any TimeZoneSource
    /// The local calendar its days are counted in, in the zone the Mac is in now.
    public var calendar: Calendar {
        var calendar = Calendar.current
        calendar.timeZone = zone.current()
        return calendar
    }
    let now: @Sendable () -> Date
    /// Changes whenever how the logs read does — the definition, the price
    /// file, where the files are — so days kept under an older one are
    /// summed again.
    public let fingerprint: String

    /// The start of the day that holds now.
    public var today: Date { calendar.startOfDay(for: now()) }

    /// Now, as this log's clock tells it.
    public var currentTime: Date { now() }

    /// Whether these logs can say what a day cost: a price list, or a cost
    /// every shape of the log writes itself. Without either every cost reads zero.
    public var knowsCost: Bool { prices != nil || (!definition.records.shapes.isEmpty && definition.records.shapes.allSatisfy { $0.cost != nil }) }

    /// One stat per day of `range`, every date present; a day with nothing
    /// is an empty day. Unreadable files are skipped; a command that fails,
    /// or answers something its shapes cannot read, is an empty read. A log
    /// a vendor's API answers throws instead: a read that failed is not an
    /// empty day (daily-usage design §9).
    ///
    /// The reader is told from when to read and answers every record it has;
    /// `range` is cut here, never by the log.
    public func days(in range: DateRange) async throws -> [DailyUsageStat] {
        let raw = try await reader.records(since: range.first)
        if let scan = await reader.scan {
            AppLog.probes.info("Usage history: scanned the log's recent files (\(scan.reused) unchanged, \(scan.extended) appended, \(scan.reparsed) read in full)")
        }
        let records = LogRecord.deduplicated(raw)
        AppLog.probes.info("Usage history: \(raw.count) raw records, \(records.count) after dedup")
        let calendar = self.calendar

        // `freeWhen` describes the route now, so it prices only the day that
        // holds now: an earlier day keeps its estimate.
        let today = calendar.startOfDay(for: now())
        let freeDay = range.contains(today, calendar: calendar) && localEndpoint?.isLocal() == true ? today : nil
        if freeDay != nil {
            AppLog.probes.debug("Usage history: routed at a local endpoint — unpriced models cost nothing today")
        }
        return DayAggregator.days(records, in: range, calendar: calendar, sessionGap: definition.sessionGap,
                                  prices: prices, freeOn: freeDay, vendorZone: vendorZone)
    }

    /// The clock a vendor buckets its series in, read from the definition's
    /// `zone` — the value the login's settings filled. `nil` when this log is
    /// not a vendor's, or names no known clock: a day total then falls on the
    /// local day its instant is in.
    var vendorZone: TimeZone? {
        guard case .http(let call) = definition.records.source else { return nil }
        return call.zone.flatMap { TimeZone(identifier: $0) }
    }

    /// Whether this log counts an account — a series a vendor's API answers —
    /// instead of a tool's requests on this Mac (daily-usage design §9).
    /// Shown, never summed across logins: whoever adds days across logins
    /// reads this.
    public var countsAnAccount: Bool {
        if case .http = definition.records.source { return true }
        return false
    }

    /// The `count` days ending today.
    public func days(last count: Int) async throws -> [DailyUsageStat] {
        try await days(in: .last(count, endingOn: now(), calendar: calendar))
    }
}

extension UsageLog {
    /// A definition's `usageHistory` block: the JSON, no behaviour.
    public struct Definition: Sendable, Equatable, Codable {
        public let records: Records
        /// What a token costs, when the log doesn't say.
        public let prices: Prices?
        public let freeWhen: FreeWhen?
        /// A pause longer than this many seconds starts a working session;
        /// without one, each record is a session and no working time is known.
        public let sessionGap: Double?
        /// Other apps on this Mac that use the same plan and keep their own
        /// count — each read on its own, never added to these records. An
        /// added login's patch sets it to `null`: the apps belong to the Mac.
        public let otherApps: [OtherApp]?

        public init(records: Records, prices: Prices? = nil, freeWhen: FreeWhen? = nil, sessionGap: Double? = nil,
                    otherApps: [OtherApp]? = nil) {
            self.records = records
            self.prices = prices
            self.freeWhen = freeWhen
            self.sessionGap = sessionGap
            self.otherApps = otherApps
        }
    }

    /// Another app's usage — `{label, records, prices?}`, read like a login's
    /// own logs and shown under its own name. Without prices it has tokens
    /// and no cost.
    public struct OtherApp: Sendable, Equatable, Codable {
        public let label: String
        public let records: Records
        public let prices: Prices?

        public init(label: String, records: Records, prices: Prices? = nil) {
            self.label = label
            self.records = records
            self.prices = prices
        }

        /// How its days are read: its own records and prices, nothing of the login's.
        public var definition: Definition { Definition(records: records, prices: prices) }
    }

    /// The log: where its records are — files on this Mac, the answer of one
    /// fixed command or database query, or the series a vendor's API answers
    /// — and the shape a usage record is written in, or its `shapes`, when
    /// the log writes one more than one way. A vendor's log reads its answer
    /// with a `script` instead (daily-usage design §9). Paths are in the
    /// mapping's path language.
    public struct Records: Sendable, Equatable, Codable {
        /// Where the records are. The four cases are the whole of it, so a
        /// log that holds more than one, or none, cannot be written at all.
        public let source: Source
        /// The ways the log writes a record, in order: a line is read by the
        /// first whose `where` holds, and by it alone. One, unless the
        /// definition lists `shapes` — and none for a log whose script reads
        /// its answer.
        public let shapes: [Shape]
        /// The script a whole answer is read with — a vendor's series, whose
        /// answer is columns no path can line up (`UsageLog.HTTPCall`).
        public let script: String?

        /// What a log is read from. A `command`'s answer needs no `format`: it
        /// is one JSON array whatever it holds, and how it is laid out is the
        /// reader's business.
        public enum Source: Sendable, Equatable {
            /// A glob: `**` any depth, `*` within one name; `~` and `${VAR:-default}` expand.
            case files(glob: String, format: Format)
            /// One fixed, read-only command whose JSON answer holds the records —
            /// a tool whose logs are a database it can query itself.
            case command(CommandCall)
            /// One fixed, read-only call on an app's own database, each row
            /// of the answer a record — the app's records without its CLI in
            /// between, so a subcommand's coming and going changes nothing.
            case sqlite(SQLiteCall)
            /// The usage series a vendor's API answers, read with the key of
            /// the data source `with` names (daily-usage design §9).
            case http(HTTPCall)
        }

        /// A log that writes a record one way, its fields given inline.
        public init(files: String, format: Format = .jsonLines, where condition: Match? = nil, at: At,
                    id: [String] = [], model: String? = nil, project: String? = nil, tokens: Tokens = Tokens(), cost: String? = nil) {
            self.init(source: .files(glob: files, format: format),
                      shapes: [Shape(where: condition, at: at, id: id, model: model, project: project, tokens: tokens, cost: cost)])
        }

        /// A log that writes a record more than one way.
        public init(files: String, format: Format = .jsonLines, shapes: [Shape]) {
            self.init(source: .files(glob: files, format: format), shapes: shapes)
        }

        /// A log a fixed command answers: each element of its JSON array one
        /// record. Its `at` is a field of the row; a path names no file.
        public init(command: CommandCall, shapes: [Shape]) {
            self.init(source: .command(command), shapes: shapes)
        }

        /// A log an app's own database answers: each row one record. Its
        /// `at` is a field of the row.
        public init(sqlite: SQLiteCall, shapes: [Shape]) {
            self.init(source: .sqlite(sqlite), shapes: shapes)
        }

        /// A log a vendor's API answers, its whole answer read by `script`.
        public init(http: HTTPCall, script: String) {
            self.init(source: .http(http), shapes: [], script: script)
        }

        init(source: Source, shapes: [Shape], script: String? = nil) {
            self.source = source
            self.shapes = shapes
            self.script = script
        }

        /// A record's fields sit inline or in `shapes`, never both; in a list
        /// every shape has a `where`, so none silently takes another's lines;
        /// the log itself is files, a command, a database call or a vendor's
        /// series — one of them. A vendor's log reads its answer with a
        /// script and names no record fields; every other log with a script
        /// cannot be read yet.
        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let source = try Source(from: container)
            let script = try container.decodeIfPresent(String.self, forKey: .script)
            if case .http = source {
                guard let script else {
                    throw DecodingError.dataCorruptedError(forKey: .script, in: container,
                        debugDescription: "An http log reads its answer with a script — no vendor answers rows yet.")
                }
                guard !container.contains(.shapes),
                      ![CodingKeys.where, .at, .id, .model, .project, .tokens, .cost].contains(where: container.contains) else {
                    throw DecodingError.dataCorruptedError(forKey: .script, in: container,
                        debugDescription: "A log read from a script names no record fields.")
                }
                self.init(source: source, shapes: [], script: script)
                return
            }
            guard script == nil else {
                throw DecodingError.dataCorruptedError(forKey: .script, in: container,
                    debugDescription: "Only an http log reads its answer with a script.")
            }
            guard container.contains(.shapes) else {
                self.init(source: source, shapes: [try Shape(from: decoder)])
                return
            }
            if let inline = [CodingKeys.where, .at, .id, .model, .project, .tokens, .cost].first(where: container.contains) {
                throw DecodingError.dataCorruptedError(forKey: inline, in: container,
                    debugDescription: "A log gives its record's fields inline or in `shapes`, never both.")
            }
            let shapes = try container.decode([Shape].self, forKey: .shapes)
            guard !shapes.isEmpty, shapes.allSatisfy({ $0.where != nil }) else {
                throw DecodingError.dataCorruptedError(forKey: .shapes, in: container,
                    debugDescription: "`shapes` lists at least one shape, and every shape has a `where`.")
            }
            self.init(source: source, shapes: shapes)
        }

        /// A log read from files is written as before, so its fingerprint —
        /// and the days kept under it — stay put; a command's answer is named
        /// by its command, a database's by its call, a vendor's by its call
        /// and its script.
        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch source {
            case .command(let call): try container.encode(call, forKey: .command)
            case .sqlite(let call): try container.encode(call, forKey: .sqlite)
            case .http(let call): try container.encode(call, forKey: .http)
            case .files(let glob, let format):
                try container.encode(glob, forKey: .files)
                try container.encode(format, forKey: .format)
            }
            try container.encodeIfPresent(script, forKey: .script)
            if shapes.count == 1 {
                try shapes[0].encode(to: encoder)
            } else if shapes.count > 1 {
                try container.encode(shapes, forKey: .shapes)
            }
        }

        enum CodingKeys: String, CodingKey { case files, command, sqlite, http, script, format, shapes, `where`, at, id, model, project, tokens, cost }
    }

    /// One call a vendor's usage API answers (daily-usage design §9): the
    /// request — its url, headers and query, `{{token}}` and
    /// `{{baseURL#host}}` filled from the credential at fetch time,
    /// `{{since}}` and `{{until}}` by the reader — the clock its buckets are
    /// cut in, and how long a window it takes. The key is the data source
    /// `with` names, by its `kind`.
    public struct HTTPCall: Sendable, Equatable, Codable {
        /// The data source whose credential this reads with.
        public let with: String
        public let url: String
        public let headers: [String: String]
        public let query: [String: String]
        /// The vendor's clock — the zone its buckets are cut in, as the
        /// login's settings filled it. A platform without a probed clock has
        /// no remote log.
        public let zone: String?
        /// A window this long, in days, still answers hours.
        public let hours: Int?
        /// The longest window, in days, one request may ask.
        public let days: Int?

        public init(with: String, url: String, headers: [String: String] = [:], query: [String: String] = [:],
                    zone: String? = nil, hours: Int? = nil, days: Int? = nil) {
            self.with = with
            self.url = url
            self.headers = headers
            self.query = query
            self.zone = zone
            self.hours = hours
            self.days = days
        }

        private enum CodingKeys: String, CodingKey { case with, url, headers, query, zone, hours, days }
    }

    /// One way a log writes a usage record, read whole: its own filter and
    /// paths, never another shape's.
    public struct Shape: Sendable, Equatable, Codable {
        /// Only the records where this holds; its text is also a byte prefilter.
        public let `where`: Match?
        /// When — a field (ISO 8601 text or epoch seconds), or the file's path.
        public let at: At
        /// Together, a record's identity: written twice, it counts once — the last wins.
        public let id: [String]
        public let model: String?
        /// The field holding the working directory the record was spent in —
        /// the one word that attributes usage to a project. Read like the
        /// model; named at aggregation, never kept as a path.
        public let project: String?
        public let tokens: Tokens
        /// The log's own cost, which wins over any price.
        public let cost: String?

        public init(where condition: Match? = nil, at: At, id: [String] = [], model: String? = nil,
                    project: String? = nil, tokens: Tokens = Tokens(), cost: String? = nil) {
            self.where = condition
            self.at = at
            self.id = id
            self.model = model
            self.project = project
            self.tokens = tokens
            self.cost = cost
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.init(
                where: try container.decodeIfPresent(Match.self, forKey: .where),
                at: try container.decode(At.self, forKey: .at),
                id: try container.decodeIfPresent([String].self, forKey: .id) ?? [],
                model: try container.decodeIfPresent(String.self, forKey: .model),
                project: try container.decodeIfPresent(String.self, forKey: .project),
                tokens: try container.decodeIfPresent(Tokens.self, forKey: .tokens) ?? Tokens(),
                cost: try container.decodeIfPresent(String.self, forKey: .cost)
            )
        }

        private enum CodingKeys: String, CodingKey { case `where`, at, id, model, project, tokens, cost }
    }

    /// How a log is laid out — a closed list, one reader per case.
    public enum Format: String, Sendable, Equatable, Codable {
        /// One JSON object per line, appended to; read incrementally.
        case jsonLines
        /// One JSON document per file, one record.
        case json
    }

    /// When a record happened: a field of it, or — for a tool that names
    /// its files by time — the file's path.
    public enum At: Sendable, Equatable, Codable, ExpressibleByStringLiteral {
        /// A path to ISO 8601 text or epoch seconds.
        case field(String)
        case fromPath(FromPath)
        /// A field written in a format of its own, such as a bare day.
        case formatted(Formatted)

        /// A field's text read with `format` in `timeZone` — the user's own
        /// zone unless it says otherwise, so `2026-05-28` is that local day.
        /// Text the format doesn't give back exactly (`2026-02-30`) has no time.
        public struct Formatted: Sendable, Equatable, Codable {
            public let field: String
            public let format: String
            public let timeZone: String?

            public init(field: String, format: String, timeZone: String? = nil) {
                self.field = field
                self.format = format
                self.timeZone = timeZone
            }
        }

        /// The time in a file's path: the first capture of `pattern`, read
        /// with `format` in `timeZone` — never as local time unless it says so.
        public struct FromPath: Sendable, Equatable, Codable {
            public let pattern: String
            public let format: String
            public let timeZone: String?

            public init(pattern: String, format: String, timeZone: String? = nil) {
                self.pattern = pattern
                self.format = format
                self.timeZone = timeZone
            }

            private enum CodingKeys: String, CodingKey {
                case pattern = "fromPath", format, timeZone
            }
        }

        public init(stringLiteral path: String) {
            self = .field(path)
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let path = try? container.decode(String.self) {
                self = .field(path)
            } else if let rule = try? container.decode(Formatted.self) {
                self = .formatted(rule)
            } else {
                self = .fromPath(try container.decode(FromPath.self))
            }
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .field(let path): try container.encode(path)
            case .fromPath(let rule): try container.encode(rule)
            case .formatted(let rule): try container.encode(rule)
            }
        }
    }

    /// Token counts by kind; a missing one counts 0. `total` stands in when
    /// a log keeps only the sum.
    public struct Tokens: Sendable, Equatable, Codable {
        public let input: String?
        public let output: String?
        public let cacheWrite: String?
        /// The part of `cacheWrite` kept an hour, which costs more than a
        /// five-minute write.
        public let cacheWrite1h: String?
        public let cacheRead: String?
        public let total: String?
        /// The log's input count already holds its cache reads, so they are
        /// taken out of it: input then means what it means everywhere else.
        public let inputIncludesCacheRead: Bool?
        /// The tokens the model reasoned with, which this log counts apart
        /// from its output (OpenCode's `reasoning`, Codex's
        /// `reasoning_output_tokens`): the model generated both, so they are
        /// added into `output`.
        public let reasoningOutput: String?

        public init(input: String? = nil, output: String? = nil, cacheWrite: String? = nil, cacheWrite1h: String? = nil,
                    cacheRead: String? = nil, total: String? = nil, inputIncludesCacheRead: Bool? = nil,
                    reasoningOutput: String? = nil) {
            self.input = input
            self.output = output
            self.cacheWrite = cacheWrite
            self.cacheWrite1h = cacheWrite1h
            self.cacheRead = cacheRead
            self.total = total
            self.inputIncludesCacheRead = inputIncludesCacheRead
            self.reasoningOutput = reasoningOutput
        }
    }

    /// A price file shipped beside the definition.
    public struct Prices: Sendable, Equatable, Codable {
        public let file: String

        public init(file: String) {
            self.file = file
        }
    }

    public struct FreeWhen: Sendable, Equatable, Codable {
        public let localEndpoint: LocalEndpointRule?

        public init(localEndpoint: LocalEndpointRule?) {
            self.localEndpoint = localEndpoint
        }
    }

    /// An unpriced model costs nothing when a base URL in `file` is on this Mac.
    public struct LocalEndpointRule: Sendable, Equatable, Codable {
        /// The tool's settings file — a list where the tool keeps it in
        /// another place for the default account.
        public let file: PathPattern
        /// The first entry that answers decides; a list of paths is one entry,
        /// and `[*]` walks every element of a list.
        public let url: [[String]]

        public init(file: PathPattern, url: [[String]]) {
            self.file = file
            self.url = url
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            file = try container.decode(PathPattern.self, forKey: .file)
            var entries = try container.nestedUnkeyedContainer(forKey: .url)
            var url: [[String]] = []
            while !entries.isAtEnd {
                if let path = try? entries.decode(String.self) {
                    url.append([path])
                } else {
                    url.append(try entries.decode([String].self))
                }
            }
            self.url = url
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(file, forKey: .file)
            var entries = container.nestedUnkeyedContainer(forKey: .url)
            for entry in url {
                if entry.count == 1 { try entries.encode(entry[0]) } else { try entries.encode(entry) }
            }
        }

        private enum CodingKeys: String, CodingKey { case file, url }
    }
}

extension UsageLog.Records.Source {
    /// The JSON stays flat — `files` with `format`, `command`, `sqlite`, or
    /// `http` — so a definition written before the sum was one keeps its
    /// fingerprint and its kept days.
    init(from container: KeyedDecodingContainer<UsageLog.Records.CodingKeys>) throws {
        let command = try container.decodeIfPresent(CommandCall.self, forKey: .command)
        let sqlite = try container.decodeIfPresent(SQLiteCall.self, forKey: .sqlite)
        let files = try container.decodeIfPresent(String.self, forKey: .files)
        let http = try container.decodeIfPresent(UsageLog.HTTPCall.self, forKey: .http)
        switch (command, sqlite, files, http) {
        case (.some(let call), .none, .none, .none):
            self = .command(call)
        case (.none, .some(let call), .none, .none):
            self = .sqlite(call)
        case (.none, .none, .some(let glob), .none):
            self = .files(glob: glob, format: try container.decodeIfPresent(UsageLog.Format.self, forKey: .format) ?? .jsonLines)
        case (.none, .none, .none, .some(let call)):
            self = .http(call)
        default:
            throw DecodingError.dataCorruptedError(forKey: .files, in: container,
                debugDescription: "A log is read from files, a command's answer, a database call or a vendor's series — one of them, never more and never none.")
        }
    }
}

extension DataSources {
    /// A login's usage log, reading this platform's files, running this
    /// platform's commands, or asking a vendor's API with the login's own
    /// key. `scripts` finds the price file and the log script shipped beside
    /// the definition. Its days are the person's, in their OS's zone (#565).
    /// With `scans`, a log read from `jsonLines` files keeps what it read in
    /// that folder, so the next process reads only what was appended since.
    /// A vendor's log (`records.source == .http`) reads with `credential` —
    /// the lookup of the data source its call names, resolved as this login
    /// resolves it for its quota — `secrets` scoped to the login, and the
    /// real network unless one is handed in.
    public static func makeUsageLog(
        _ definition: UsageLog.Definition,
        providerId: String = "",
        scripts: @escaping ScriptSource = { _ in nil },
        credential: CredentialLookup? = nil,
        secrets: (any SecretStore)? = nil,
        loginShell: (@Sendable (String) -> String?)? = nil,
        network: (any NetworkClient)? = nil,
        environment: @escaping @Sendable (String) -> String? = { ProcessInfo.processInfo.environment[$0] },
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        scans: URL? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> UsageLog {
        makeUsageLog(definition, platform: .current, providerId: providerId, scripts: scripts, credential: credential,
                     secrets: secrets, loginShell: loginShell, network: network, environment: environment,
                     homeDirectory: homeDirectory, scans: scans, now: now)
    }

    static func makeUsageLog(
        _ definition: UsageLog.Definition,
        platform: Platform,
        providerId: String = "",
        scripts: @escaping ScriptSource = { _ in nil },
        credential: CredentialLookup? = nil,
        secrets: (any SecretStore)? = nil,
        loginShell: (@Sendable (String) -> String?)? = nil,
        network: (any NetworkClient)? = nil,
        environment: @escaping @Sendable (String) -> String? = { ProcessInfo.processInfo.environment[$0] },
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        scans: URL? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> UsageLog {
        let pathsEnvironment = pathEnvironment(platform: platform, homeDirectory: homeDirectory, environment: environment)
        let expand = { (path: String) in Paths.expand(path, homeDirectory: homeDirectory, environment: pathsEnvironment) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var hash = SHA256()
        // Other apps are read on their own, so they never change how these days were summed.
        // A command's answer is named by its command; a log's records by their path, a database's by its call,
        // a vendor's series by its call — its zone is filled before it comes here, so a platform
        // changed reads as another log.
        let source: UsageLog.Records.Source
        switch definition.records.source {
        case .command(let call):
            source = .command(call)
        case .files(let glob, let format):
            source = .files(glob: Paths.fingerprintPath(glob, homeDirectory: homeDirectory, environment: pathsEnvironment),
                            format: format)
        case .sqlite(let call):
            source = .sqlite(SQLiteCall(path: PathPattern(Paths.fingerprintPath(call.path.description, homeDirectory: homeDirectory, environment: pathsEnvironment)),
                                        queries: call.queries))
        case .http(let call):
            source = .http(call)
        }
        let records = UsageLog.Records(source: source, shapes: definition.records.shapes, script: definition.records.script)
        let own = UsageLog.Definition(records: records, prices: definition.prices,
                                      freeWhen: definition.freeWhen, sessionGap: definition.sessionGap)
        hash.update(data: (try? encoder.encode(own)) ?? Data())
        if case .files(let files, _) = definition.records.source {
            hash.update(data: Data(expand(files).utf8))
        }
        hash.update(data: Data((definition.prices.flatMap { scripts($0.file) } ?? "").utf8))
        // The log script is the reading, as a price file is the pricing.
        hash.update(data: Data((definition.records.script.flatMap { scripts($0) } ?? "").utf8))
        hash.update(data: Data("\(DayAggregator.summingVersion)\n".utf8))
        let fingerprint = hash.finalize().map { String(format: "%02x", $0) }.joined()
        // What a scan keeps is records, already timed in the person's zone: kept apart per zone.
        let scanName = SHA256.hash(data: Data("\(fingerprint)\n\(platform.calendar.timeZone.identifier)".utf8))
            .map { String(format: "%02x", $0) }.joined()
        let credentials = credential.map {
            DataSources.makeCredential($0, providerId: providerId, platform: platform, secrets: secrets,
                                       loginShell: loginShell, environment: environment, homeDirectory: homeDirectory)
        }
        return UsageLog(
            definition: definition,
            reader: LogReader(definition.records, expand: expand, platform: platform,
                              homeDirectory: homeDirectory, environment: pathsEnvironment,
                              scripts: scripts, network: network ?? SameOriginRedirectClient.shared,
                              credentials: credentials, now: now,
                              kept: scans?.appendingPathComponent(scanName + ".json")),
            prices: definition.prices.flatMap { PriceList.load($0.file, from: scripts) },
            localEndpoint: definition.freeWhen?.localEndpoint.map { LocalEndpoint(file: Paths.resolve($0.file, homeDirectory: homeDirectory, environment: pathsEnvironment), url: $0.url) },
            zone: platform.timeZone,
            now: now,
            fingerprint: fingerprint
        )
    }
}
