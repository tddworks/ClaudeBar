import Diagnostics
import Quotas
import Foundation
import Synchronization
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Fills `{{name}}` from a credential. `nil` when a placeholder has no value,
/// so a header like `ChatGPT-Account-Id: {{account}}` is simply left out.
/// `{{token#jwt.sub}}` is a claim of the value, a JWT — read, not verified;
/// `{{baseURL#host}}` is the host of a URL value.
enum Template {
    /// `system.` names come from `system`; without one they stay unfilled.
    static func fill(_ text: String, with credential: Credential?, system: SystemValues? = nil) -> String? {
        var result = ""
        var rest = Substring(text)
        while let open = rest.range(of: "{{") {
            result += rest[..<open.lowerBound]
            guard let close = rest[open.upperBound...].range(of: "}}") else { return nil }
            let name = rest[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces)
            guard let value = value(of: name, in: credential, system: system) else { return nil }
            result += value
            rest = rest[close.upperBound...]
        }
        return result + rest
    }

    private static func value(of name: String, in credential: Credential?, system: SystemValues?) -> String? {
        if name.hasPrefix("system.") { return system?.value(String(name.dropFirst(7))) }
        if name.hasSuffix("#host") {
            return credential?[String(name.dropLast(5))].flatMap { URL(string: $0)?.host }
        }
        let parts = name.components(separatedBy: "#jwt.")
        guard let value = credential?[parts[0]] else { return nil }
        return parts.count == 2 ? CredentialDocument.claim(parts[1], in: value) : value
    }
}

extension Credential {
    /// The values as they go into a URL: `team & org` becomes `team%20%26%20org`,
    /// so a value can never add a query item or end the URL.
    var percentEncodedForURL: Credential {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+?#")
        return Credential(values.mapValues { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0 })
    }
}

/// `http` — one HTTP request. 2xx answers with the response; anything else
/// becomes the `UsageError` a provider reports, keeping its status so a
/// refresh-and-retry can be tried.
struct HTTPFetcher: Fetching {
    let request: HTTPRequest
    let network: any NetworkClient
    /// The person's zone, for `{{system.timeZone}}`.
    let zone: any TimeZoneSource
    let now: @Sendable () -> Date

    static let defaultRetryAfter: TimeInterval = 5 * 60

    func isReady() -> Bool { true }

    func fetch(with credential: Credential?) async throws -> Response {
        let system = SystemValues(now: now(), timeZone: zone.current())
        guard let urlText = Template.fill(request.url, with: credential?.percentEncodedForURL, system: system), let url = URL(string: urlText) else {
            throw UsageError.executionFailed("Invalid URL")
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method
        urlRequest.timeoutInterval = request.timeout
        for (name, value) in request.headers {
            if let filled = Template.fill(value, with: credential, system: system) {
                urlRequest.setValue(filled, forHTTPHeaderField: name)
            }
        }
        if let body = request.body, let filled = Template.fill(body, with: credential, system: system) {
            urlRequest.httpBody = Data(filled.utf8)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await network.request(urlRequest)
        } catch {
            AppLog.probes.error("HTTP fetch failed: \(error.localizedDescription)")
            throw UsageError.executionFailed("Network error: \(error.localizedDescription)")
        }
        guard let http = response as? HTTPURLResponse else {
            throw UsageError.executionFailed("Invalid response")
        }

        var headers: [String: String] = [:]
        for (name, value) in http.allHeaderFields {
            if let name = name as? String, let value = value as? String {
                headers[name] = value
            }
        }

        // A 429 is always a rate limit, whatever a request accepts.
        if http.statusCode != 429, request.accepts(http.statusCode) {
            return Response(status: http.statusCode, headers: headers, body: data)
        }
        // The status is the fact; the definition's `errors` may word it.
        switch http.statusCode {
        case 401, 403:
            throw HTTPStatusError(status: http.statusCode, reason: .authenticationRequired)
        case 429:
            let wait = Self.retryAfter(http.value(forHTTPHeaderField: "Retry-After"), now: now()) ?? Self.defaultRetryAfter
            throw HTTPStatusError(status: 429, reason: .rateLimited(retryAt: now().addingTimeInterval(wait)))
        default:
            AppLog.probes.error("HTTP fetch: status \(http.statusCode)")
            throw HTTPStatusError(status: http.statusCode, reason: .executionFailed("HTTP error: \(http.statusCode)"))
        }
    }

    /// `Retry-After` as seconds, or as an HTTP date.
    static func retryAfter(_ value: String?, now: Date) -> TimeInterval? {
        guard let value = value?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
        // `0` or a negative wait is no answer: retrying at once would hammer the endpoint.
        if let seconds = TimeInterval(value) { return seconds > 0 ? seconds : nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        formatter.timeZone = TimeZone(identifier: "GMT")
        guard let date = formatter.date(from: value), date > now else { return nil }
        return date.timeIntervalSince(now)
    }
}

/// A fact told once while it holds: news when it holds now and didn't when
/// last asked.
final class ChangeNote: Sendable {
    private let held = Mutex(false)

    /// Whether `holds` is news, remembering it for the next ask.
    func isNews(_ holds: Bool) -> Bool {
        held.withLock { held in
            defer { held = holds }
            return holds && !held
        }
    }
}

/// `jsonRpc` — starts the CLI, sends the handshake, then the call, and
/// answers with the call's whole message as the response body.
struct JSONRPCFetcher: Fetching {
    let call: JSONRPCCall
    let processes: Processes
    let directory: @Sendable () -> URL?
    var log = AppLog.probes
    /// Whether the CLI was missing when last asked.
    let missing = ChangeNote()

    /// Whether the CLI is installed. Asked at every refresh, and a CLI that
    /// isn't installed is no failure: the login is skipped or another data
    /// source answers. Said once, and again only after the CLI was found and
    /// went missing (#693).
    func isReady() -> Bool {
        let found = processes.program(named: call.cli) != nil
        if missing.isNews(!found) { log.info("'\(call.cli)' not found in PATH") }
        return found
    }

    func fetch(with credential: Credential?) async throws -> Response {
        guard let program = processes.program(named: call.cli) else { throw UsageError.cliNotFound(call.cli) }
        let transport = try program.talk(call.args, environment: call.environment, in: directory())
        defer { transport.close() }

        // A CLI can stall without answering or exiting (#517). A read from
        // its pipe ignores cancellation, so at the deadline, or when the
        // refresh is cancelled, the transport is closed: that stops the CLI
        // and ends the read. The deadline counts from when the CLI is first
        // asked: until the exchange runs, the app's threads may be busy with
        // other work, and the time they take isn't the CLI's (#698).
        let allowance = FetchContext.startAllowance
        let deadline = RPCDeadline(timeout: call.timeout, startAllowance: allowance)
        do {
            return try await withTaskCancellationHandler {
                try await withThrowingTaskGroup(of: Response?.self) { group in
                    group.addTask { try await exchange(over: transport, deadline: deadline) }
                    group.addTask {
                        try await deadline.wait()
                        transport.close()
                        return nil
                    }
                    while let answered = try await group.next() {
                        if let response = answered {
                            group.cancelAll()
                            return response
                        }
                    }
                    throw UsageError.timeout
                }
            } onCancel: {
                transport.close()
            }
        } catch where deadline.hasPassed {
            let start = allowance > 0 ? ", \(Int(allowance))s more to start" : ""
            log.error("\(call.cli) \(call.call) did not answer within \(Int(call.timeout))s\(start)")
            throw UsageError.timeout
        }
    }

    private func exchange(over transport: any RPCTransport, deadline: RPCDeadline) async throws -> Response {
        let session = RPCSession(transport: transport, errors: call.errors)
        deadline.asked()
        for step in call.handshake {
            if let method = step.request {
                _ = try await session.request(method, params: step.params)
                deadline.answered()
            } else if let method = step.notify {
                try session.notify(method, params: step.params)
            }
        }
        var message = try await session.request(call.call, params: call.params)
        deadline.answered()
        for followUp in call.then {
            message[followUp.as] = try await session.request(followUp.request, params: followUp.params)
        }
        log.debug("\(call.cli) \(call.call) answered")
        return Response(body: try JSONSerialization.data(withJSONObject: message))
    }
}

/// When a JSON-RPC exchange runs out of time, and whether it has: `timeout`
/// after the CLI first answers a request, or, while it hasn't, `timeout`
/// plus the time it may take to start (`FetchContext.startAllowance`, #685),
/// from when it was first asked (#698). The exchange says when it asked and
/// when the CLI answered; its timer waits for the end.
final class RPCDeadline: Sendable {
    private let timeout: Duration
    private let allowance: Duration
    private let firstAsked = Mutex<ContinuousClock.Instant?>(nil)
    private let firstAnswer = Mutex<ContinuousClock.Instant?>(nil)
    private let passed = Mutex(false)

    /// A deadline `timeout` seconds long, with `startAllowance` more while the
    /// CLI hasn't answered; a negative allowance is none.
    init(timeout: TimeInterval, startAllowance: TimeInterval) {
        self.timeout = .seconds(timeout)
        allowance = .seconds(max(0, startAllowance))
    }

    /// The CLI is asked a request; the time counts from the first time it was.
    func asked(at instant: ContinuousClock.Instant = .now) {
        firstAsked.withLock { $0 = $0 ?? instant }
    }

    /// The CLI answered a request; the timeout counts from the first time it did.
    func answered(at instant: ContinuousClock.Instant = .now) {
        firstAnswer.withLock { $0 = $0 ?? instant }
    }

    /// When the exchange runs out of time, as things stand; none before the
    /// CLI is asked anything.
    var end: ContinuousClock.Instant? {
        guard let asked = firstAsked.withLock({ $0 }) else { return nil }
        let latest = asked + timeout + allowance
        return firstAnswer.withLock { $0 }.map { min(latest, $0 + timeout) } ?? latest
    }

    /// Returns when the deadline passes.
    func wait() async throws {
        while true {
            let now = ContinuousClock.now
            let end = self.end
            if let end, now >= end { break }
            // Being asked sets the end and a first answer brings it closer,
            // so look again at least every 100 ms.
            let look = now + .milliseconds(100)
            try await Task.sleep(until: end.map { min($0, look) } ?? look, clock: .continuous)
        }
        passed.withLock { $0 = true }
    }

    /// Whether `wait()` found the deadline passed.
    var hasPassed: Bool { passed.withLock { $0 } }
}

/// Newline-delimited JSON-RPC over a transport: numbered requests, answers
/// matched by id, notifications skipped.
final class RPCSession: @unchecked Sendable {
    private let transport: any RPCTransport
    private let errors: [TextMapping.ErrorRule]
    private var nextID = 1

    init(transport: any RPCTransport, errors: [TextMapping.ErrorRule] = []) {
        self.transport = transport
        self.errors = errors
    }

    func request(_ method: String, params: JSONValue?) async throws -> [String: Any] {
        let id = nextID
        nextID += 1
        try send(["id": id, "method": method, "params": params?.foundationObject ?? [String: Any]()])
        while true {
            let data = try await transport.receive()
            guard let message = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let messageID = message["id"] as? Int, messageID == id else {
                continue
            }
            if let error = message["error"] as? [String: Any], let text = error["message"] as? String {
                if let rule = errors.first(where: { $0.matches(text) }) { throw rule.error.usageError }
                throw UsageError.executionFailed("RPC error: \(text)")
            }
            return message
        }
    }

    func notify(_ method: String, params: JSONValue?) throws {
        try send(["method": method, "params": params?.foundationObject ?? [String: Any]()])
    }

    private func send(_ payload: [String: Any]) throws {
        try transport.send(try JSONSerialization.data(withJSONObject: payload))
    }
}

/// `command` — runs a command over pipes and answers with what it printed. A
/// missing CLI, a non-zero exit and a failed launch are reported as facts the
/// definition's `errors` may word.
struct CommandFetcher: Fetching {
    let call: CommandCall
    let processes: Processes
    let directory: @Sendable () -> URL?

    func isReady() -> Bool {
        processes.program(named: call.cli) != nil
    }

    func fetch(with credential: Credential?) async throws -> Response {
        let environment = try call.environment.filled(with: credential)
        guard let program = processes.program(named: call.cli) else { throw CLIMissingError(cli: call.cli) }
        return Response(text: try await program.run(call.args, input: call.input, environment: environment,
                                                    timeout: call.timeout, in: directory()))
    }
}

/// `script` — the person's own script, started the way this OS starts one,
/// from its folder, its environment the definition's values and the secrets
/// it names, read from the login's vault. Answers with what it printed; a
/// non-zero exit is a fact, as for `command`.
struct ScriptFetcher: Fetching {
    let call: ScriptCall
    let providerId: String
    let secrets: (any SecretStore)?
    let processes: Processes
    let directory: URL

    private var path: String {
        URL(fileURLWithPath: call.run, relativeTo: directory).path
    }

    func isReady() -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    func fetch(with credential: Credential?) async throws -> Response {
        // A setting the person never set and that has no default still reads
        // `{{setting.x}}`: it isn't passed, as extensions never passed one.
        var set = call.environment.filter { !$0.value.contains("{{setting.") }
        for (variable, setting) in call.secrets {
            if let value = secrets?.secret(setting, provider: providerId) { set[variable] = value }
        }
        guard let script = processes.script(at: path) else {
            throw CLIMissingError(cli: (call.run as NSString).lastPathComponent)
        }
        return Response(text: try await script.run(environment: ProcessEnvironment(set: set), timeout: call.timeout,
                                                   in: directory))
    }
}

/// `cli` — drives a CLI in a terminal and answers with what the screen
/// showed, drawn by the platform's screen renderer first when the session
/// asks for it.
struct CLIFetcher: Fetching {
    private static let foundTTL: TimeInterval = 600
    private static let notFoundTTL: TimeInterval = 120

    /// The executor for one session: its environment changes and ready markers.
    typealias MakeExecutor = @Sendable (CLICall) -> any CLIExecutor

    let call: CLICall
    let makeExecutor: MakeExecutor
    let directory: @Sendable () -> URL?
    /// The screen a run's output shows: the output as it is for a `raw`
    /// screen, the platform's renderer for a `rendered` one.
    var screen: @Sendable (String) -> String = { $0 }
    var environment: @Sendable (String) -> String? = { _ in nil }
    var loginShell: (@Sendable (String) -> String?)? = nil
    /// The session this worker runs in — one per worker, and the provider
    /// makes a worker per login, so each login keeps its own (#132).
    private let session = SessionMemory()
    private let shellCache = SingleFlightCache<String?>()

    func isReady() -> Bool {
        makeExecutor(call).locate(call.cli) != nil
    }

    func fetch(with credential: Credential?) async throws -> Response {
        let directory = self.directory()
        let resolvedCall = resolveLoginShell(call)
        let result: CLIResult
        do {
            if let plan = resolvedCall.session {
                result = try await CLISessionRunner(
                    call: resolvedCall,
                    session: plan,
                    directory: directory,
                    makeExecutor: makeExecutor,
                    memory: session
                ).run()
            } else {
                result = try await makeExecutor(resolvedCall).execute(
                    binary: resolvedCall.cli,
                    args: resolvedCall.args,
                    input: resolvedCall.input,
                    timeout: resolvedCall.timeout,
                    workingDirectory: directory,
                    autoResponses: resolvedCall.autoResponses
                )
            }
        } catch UsageError.cliNotFound {
            // A fact, so the definition's `errors["cli.missing"]` words it.
            throw CLIMissingError(cli: resolvedCall.cli)
        } catch let error as UsageError {
            throw error
        } catch {
            throw UsageError.executionFailed(error.localizedDescription)
        }
        AppLog.probes.debug("\(resolvedCall.cli) screen captured (\(result.output.count) chars)")
        return Response(text: screen(result.output))
    }

    /// Fills any `fromLoginShell` variables missing from `call.environment.set`
    /// and the app's own environment, so a GUI app launched without shell
    /// profiles still passes shell-exported config directories (#784).
    private func resolveLoginShell(_ call: CLICall) -> CLICall {
        guard !call.environment.fromLoginShell.isEmpty, let loginShell else { return call }
        var additions = call.environment.set
        var changed = false
        for name in call.environment.fromLoginShell where additions[name] == nil && !call.environment.unset.contains(name) {
            if let current = environment(name).map(Credential.trimmed), !current.isEmpty { continue }
            if let value = shellCache.value(
                for: name,
                ttl: { $0 == nil ? Self.notFoundTTL : Self.foundTTL },
                compute: { loginShell(name).map(Credential.trimmed).flatMap { $0.isEmpty ? nil : $0 } }
            ) {
                additions[name] = value
                changed = true
            }
        }
        guard changed else { return call }
        let updated = ProcessEnvironment(unset: call.environment.unset, defaults: call.environment.defaults,
                                         set: additions, fromLoginShell: call.environment.fromLoginShell)
        return CLICall(cli: call.cli, args: call.args, input: call.input, timeout: call.timeout,
                       workingDirectory: call.workingDirectory, autoResponses: call.autoResponses,
                       environment: updated, readyWhen: call.readyWhen, unfinishedWhile: call.unfinishedWhile,
                       screen: call.screen, session: call.session, inputDelay: call.inputDelay)
    }
}

/// A command whose CLI isn't on this Mac — `errors["cli.missing"]`.
struct CLIMissingError: ReportedFailure {
    let cli: String
    var fact: ErrorFact? { .cliMissing }
    var reason: UsageError { .cliNotFound(cli) }
}

/// A command that exited non-zero — `errors["cli.nonzero"]`.
struct CLIExitError: ReportedFailure {
    let cli: String
    let exitCode: Int32
    var fact: ErrorFact? { .cliNonzero }
    var reason: UsageError { .executionFailed("`\(cli)` exited with code \(exitCode)") }
}

/// A command that could not be started — `errors["cli.failed"]`.
struct CLILaunchError: ReportedFailure {
    let cli: String
    var fact: ErrorFact? { .cliFailed }
    var reason: UsageError { .executionFailed("`\(cli)` could not be started") }
}

extension ProcessEnvironment {
    /// The environment with `{{token}}` and `{{setting.x}}` filled in. A value
    /// that names something unknown means the key is missing.
    func filled(with credential: Credential?) throws -> ProcessEnvironment {
        var values: [String: String] = [:]
        for (name, template) in set {
            guard let value = Template.fill(template, with: credential) else { throw UsageError.authenticationRequired }
            values[name] = value
        }
        return ProcessEnvironment(unset: unset, set: values, fromLoginShell: fromLoginShell)
    }
}


/// `file` — reads a file some tool keeps up to date. Ready while it exists.
/// `directory` — the matching names in a folder, sorted.
struct DirectoryFetcher: Fetching {
    let call: DirectoryCall
    let homeDirectory: URL
    let environment: @Sendable (String) -> String?

    private var path: String {
        Paths.resolve(call.path, homeDirectory: homeDirectory, environment: environment)
    }

    func isReady() -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
    }

    func fetch(with credential: Credential?) async throws -> Response {
        guard isReady(), let names = try? FileManager.default.contentsOfDirectory(atPath: path) else {
            throw UsageError.executionFailed("No folder at \(call.path)")
        }
        let entries = names.filter { name in
            !name.hasPrefix(".") && (call.match.map { name.range(of: $0, options: .regularExpression) != nil } ?? true)
        }.sorted()
        return Response(body: try JSONSerialization.data(withJSONObject: ["entries": entries]))
    }
}

struct FileFetcher: Fetching {
    let call: FileCall
    let homeDirectory: URL
    let environment: @Sendable (String) -> String?

    private var path: String {
        Paths.resolve(call.path, homeDirectory: homeDirectory, environment: environment)
    }

    func isReady() -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    func fetch(with credential: Credential?) async throws -> Response {
        guard let data = FileManager.default.contents(atPath: path) else {
            throw UsageError.executionFailed("No file at \(call.path)")
        }
        return Response(body: data)
    }
}
