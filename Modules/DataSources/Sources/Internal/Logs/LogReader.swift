import Foundation

/// The reader for a log's source — one per case of the closed list. Each one
/// is told what to read and never asked what it holds: a file reader finds
/// its own files, the command reader runs its command, the database reader
/// asks the one SQLite, and nothing above branches on which kind of
/// log it has.
enum LogReader: Sendable {
    case jsonLines(JSONLinesReader)
    case json(JSONLogReader)
    case command(CommandLogReader)
    case sqlite(SQLiteLogReader)
    case http(HTTPLogReader)

    /// - Parameter expand: the caller's path language — `~` and
    ///   `${VAR:-default}` — resolved the way the platform's paths are.
    /// - Parameter kept: where a `jsonLines` reader keeps what it read
    ///   between processes; `nil` keeps it in memory only.
    /// - Parameter credentials: the key lookup an `http` log reads with — the
    ///   data source its call names, resolved as the login resolves it for
    ///   its quota. `nil` for a log that reads this Mac's files.
    init(_ records: UsageLog.Records, expand: (String) -> String, platform: Platform, homeDirectory: URL,
         environment: @escaping @Sendable (String) -> String?,
         scripts: @escaping DataSources.ScriptSource = { _ in nil }, network: any NetworkClient = SameOriginRedirectClient.shared,
         credentials: (any CredentialFinding)? = nil, now: @escaping @Sendable () -> Date = { Date() }, kept: URL? = nil) {
        let shapes = records.shapes.map { RecordShape($0, zone: platform.timeZone) }
        switch records.source {
        case .files(let glob, let format):
            switch format {
            case .jsonLines: self = .jsonLines(JSONLinesReader(glob: expand(glob), shapes: shapes, kept: kept))
            case .json: self = .json(JSONLogReader(glob: expand(glob), shapes: shapes))
            }
        case .command(let call):
            self = .command(CommandLogReader(fetcher: platform.processes.map { processes in
                CommandFetcher(call: call, processes: processes,
                               directory: { call.workingDirectory.map { _ in
                                   DataSources.cliWorkingDirectory(platform: platform, homeDirectory: homeDirectory,
                                                                  environment: environment)
                               } })
            }, shapes: shapes))
        case .sqlite(let call):
            self = .sqlite(SQLiteLogReader(call: call, shapes: shapes,
                                           homeDirectory: homeDirectory, environment: environment))
        case .http(let call):
            self = .http(HTTPLogReader(
                call: call,
                script: LogScript(file: records.script ?? "", source: records.script.flatMap { scripts($0) }, engine: QuickJSEngine()),
                credentials: credentials, network: network, systemZone: platform.timeZone,
                calendar: platform.calendar, vendorZone: call.zone.flatMap { TimeZone(identifier: $0) }, now: now))
        }
    }

    /// Every record this log holds from `since` on, oldest source order
    /// first. A vendor's log throws where it fails — a read that failed is
    /// not an empty day; a file that isn't there, a command that fails or a
    /// database that answers nothing is an empty read, as before.
    func records(since: Date) async throws -> [LogRecord] {
        switch self {
        case .jsonLines(let reader): await reader.records(since: since)
        case .json(let reader): reader.records(since: since)
        case .command(let reader): await reader.records(since: since)
        case .sqlite(let reader): reader.records(since: since)
        case .http(let reader): try await reader.records(since: since)
        }
    }

    /// What the last scan did — only a reader that keeps files between scans
    /// can say, and the others say nothing rather than an empty scan.
    var scan: JSONLinesReader.ScanSummary? {
        get async {
            switch self {
            case .jsonLines(let reader): await reader.lastScan
            case .json, .command, .sqlite, .http: nil
            }
        }
    }
}

/// `json` — one JSON document per file, one record each: a session's
/// summary, written whole. Small files, so each scan reads them again. A file
/// is read by the first shape whose `where` holds, as a line is.
struct JSONLogReader: Sendable {
    private let glob: String
    private let shapes: [RecordShape]

    init(glob: String, shapes: [RecordShape]) {
        self.glob = glob
        self.shapes = shapes
    }

    func records(since: Date) -> [LogRecord] {
        LogFileFinder.files(matching: glob, changedSince: since).compactMap { url in
            guard let data = FileManager.default.contents(atPath: url.path),
                  let json = try? JSONSerialization.jsonObject(with: data) else { return nil }
            return shapes.record(from: json, path: url.path)
        }
    }
}
