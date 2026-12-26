import Foundation

/// Environment variables as the user's shell sees them. An app started from
/// Finder, the Dock or Login Items doesn't inherit what `~/.zshrc` exports, so
/// a variable missing from the app's own environment is read from the login
/// shell (#170). A value found there is kept for the session; a miss is asked
/// again, so a key exported later is found without a restart.
public final class ShellEnvironment: @unchecked Sendable {
    /// How long `ask` takes a missing variable as missing.
    private static let missedFor: TimeInterval = 120

    private let process: [String: String]
    private let shell: (@Sendable (String) async -> String?)?
    private let now: @Sendable () -> Date
    private let lock = NSLock()
    private var found: [String: String] = [:]
    private var missedAt: [String: Date] = [:]

    convenience init(process: [String: String] = ProcessInfo.processInfo.environment,
                     cliExecutor: any CLIExecutor = DataSources.systemExecutor()) {
        let shell = DataSources.makeLoginShellEnvironment(cliExecutor: cliExecutor)
        self.init(process: process, asking: shell?.value(ofEnvVar:))
    }

    /// The same over a shell handed in; `nil` where the platform has none.
    public init(process: [String: String], asking shell: (@Sendable (String) async -> String?)?,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.process = process
        self.shell = shell
        self.now = now
    }

    /// The variable, waiting for the shell when nothing else has it. It blocks
    /// its caller for up to the shell's timeout, so give it only to a
    /// credential lookup that reaches the environment last.
    func value(_ name: String) -> String? {
        if let value = known(name) { return value }
        guard let shell, let value = Self.wait({ await shell(name) }) else { return nil }
        lock.withLock { found[name] = value }
        return value
    }

    /// The variable as far as it is known: never waits for the shell.
    func known(_ name: String) -> String? {
        if let value = process[name], !value.isEmpty { return value }
        return lock.withLock { found[name] }
    }

    /// Learns the variables not known yet, without blocking a thread. One the
    /// shell just didn't have isn't asked for again for two minutes: it is
    /// unset for most people, and every refresh asks.
    func ask(_ names: [String]) async {
        guard let shell else { return }
        for name in names where known(name) == nil && !wasJustMissed(name) {
            let value = await shell(name)
            lock.withLock {
                // Another caller may have found it meanwhile; a miss never takes that away.
                if let value { found[name] = value } else { missedAt[name] = now() }
            }
        }
    }

    private func wasJustMissed(_ name: String) -> Bool {
        lock.withLock { missedAt[name] }.map { now().timeIntervalSince($0) < Self.missedFor } ?? false
    }

    /// The credential lookup is synchronous; the shell is not. The caller
    /// blocks until the shell answers, and it may itself hold one of the
    /// shared pool's few threads, so the lookup runs on a thread of its own:
    /// on a busy pool a pooled task could wait past the timeout and read a
    /// variable the shell does set as missing.
    private static func wait(_ work: @escaping @Sendable () async -> String?) -> String? {
        let done = DispatchSemaphore(value: 0)
        let result = Box()
        Task(executorPreference: lookupThread) {
            result.value = await work()
            done.signal()
        }
        // The shell has its own 10-second timeout; this only guards against a
        // lookup that never ends.
        guard done.wait(timeout: .now() + 15) == .success else { return nil }
        return result.value
    }

    private static let lookupThread = LookupThread()

    private final class Box: @unchecked Sendable { var value: String? }

    /// The login-shell lookups' own thread: lookups run on it one after
    /// another, never on the shared pool.
    private final class LookupThread: TaskExecutor, @unchecked Sendable {
        private let queue = DispatchQueue(label: "ClaudeBar.ShellEnvironment")

        func enqueue(_ job: consuming ExecutorJob) {
            let job = UnownedJob(job)
            queue.async { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
        }
    }
}
